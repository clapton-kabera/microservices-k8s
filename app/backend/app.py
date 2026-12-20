"""
ShopNow Backend API (Flask)

Talks to Postgres (source of truth) and Redis (cache + visit counter).
All configuration comes from environment variables - see README.md.
"""
import json
import logging
import os
import socket
import threading
import time
from contextlib import contextmanager

import psycopg2
import psycopg2.errors
import psycopg2.extras
import redis
from flask import Flask, jsonify, request
from redis.backoff import NoBackoff
from redis.retry import Retry

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger("shopnow-backend")

app = Flask(__name__)

HOSTNAME = socket.gethostname()
STARTED_AT = time.time()
VERSION = os.getenv("APP_VERSION", "1.0.0")

DB_CONFIG = {
    "host": os.getenv("DB_HOST", "localhost"),
    "port": int(os.getenv("DB_PORT", "5432")),
    "dbname": os.getenv("POSTGRES_NAME", "shopnow"),
    "user": os.getenv("POSTGRES_USER", "shopnow"),
    "password": os.getenv("POSTGRES_PASSWORD", "shopnow"),
    "connect_timeout": 3,
}
REDIS_HOST = os.getenv("REDIS_HOST", "localhost")
REDIS_PORT = int(os.getenv("REDIS_PORT", "6379"))
CACHE_TTL = int(os.getenv("CACHE_TTL_SECONDS", "30"))
PRODUCTS_CACHE_KEY = "shopnow:products"

SEED_PRODUCTS = [
    ("Mechanical Keyboard", 8999, 25),
    ("Wireless Mouse", 2999, 60),
    ("27-inch Monitor", 24999, 12),
    ("USB-C Hub", 3999, 40),
    ("Noise-Cancelling Headphones", 17999, 18),
    ("Laptop Stand", 4599, 30),
]

cache = redis.Redis(
    host=REDIS_HOST,
    port=REDIS_PORT,
    socket_connect_timeout=1,
    socket_timeout=1,
    decode_responses=True,
    # Fail fast when Redis is down instead of retrying with backoff, so a dead
    # cache never makes the whole API slow.
    retry=Retry(NoBackoff(), 0),
)

# ---------------------------------------------------------------------------
# Database helpers
# ---------------------------------------------------------------------------
_schema_ready = False
_schema_lock = threading.Lock()


@contextmanager
def db_cursor():
    conn = psycopg2.connect(**DB_CONFIG)
    try:
        with conn:  # commits on success, rolls back on exception
            with conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
                yield cur
    finally:
        conn.close()


def ensure_schema():
    """Create tables and seed products once per process (idempotent)."""
    global _schema_ready
    if _schema_ready:
        return
    with _schema_lock:
        if _schema_ready:
            return
        with db_cursor() as cur:
            cur.execute(
                """
                CREATE TABLE IF NOT EXISTS products (
                    id          SERIAL PRIMARY KEY,
                    name        TEXT UNIQUE NOT NULL,
                    price_cents INTEGER NOT NULL,
                    stock       INTEGER NOT NULL
                );
                CREATE TABLE IF NOT EXISTS orders (
                    id          SERIAL PRIMARY KEY,
                    product_id  INTEGER NOT NULL REFERENCES products(id),
                    quantity    INTEGER NOT NULL,
                    served_by   TEXT NOT NULL,
                    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
                );
                """
            )
            for name, price, stock in SEED_PRODUCTS:
                cur.execute(
                    "INSERT INTO products (name, price_cents, stock) VALUES (%s, %s, %s) "
                    "ON CONFLICT (name) DO NOTHING",
                    (name, price, stock),
                )
        _schema_ready = True
        log.info("Database schema ready (host=%s)", DB_CONFIG["host"])


def with_db(fn):
    """Run fn(cursor) with the schema in place.

    If Postgres was restarted with empty storage, the tables disappear while this
    process still believes they exist. In that case, rebuild them and retry once.
    """
    global _schema_ready
    for attempt in (1, 2):
        ensure_schema()
        try:
            with db_cursor() as cur:
                return fn(cur)
        except psycopg2.errors.UndefinedTable:
            if attempt == 2:
                raise
            log.warning("Tables missing (database was probably reset) - recreating")
            _schema_ready = False
            safe_cache_delete(PRODUCTS_CACHE_KEY)


# ---------------------------------------------------------------------------
# Redis helpers (Redis is optional: the app degrades gracefully without it)
# ---------------------------------------------------------------------------
def safe_cache_get(key):
    try:
        return cache.get(key), "ok"
    except redis.RedisError:
        return None, "unavailable"


def safe_cache_set(key, value, ttl):
    try:
        cache.set(key, value, ex=ttl)
    except redis.RedisError:
        pass


def safe_cache_delete(key):
    try:
        cache.delete(key)
    except redis.RedisError:
        pass


def check_db():
    try:
        with db_cursor() as cur:
            cur.execute("SELECT 1")
        return "up"
    except Exception as exc:  # noqa: BLE001
        log.warning("DB check failed: %s", exc)
        return "down"


def check_redis():
    try:
        cache.ping()
        return "up"
    except redis.RedisError:
        return "down"


def db_unavailable(exc):
    log.error("Database error: %s", exc)
    return jsonify({"error": "database unavailable", "served_by": HOSTNAME}), 503


# ---------------------------------------------------------------------------
# Health endpoints (for orchestrator probes)
# ---------------------------------------------------------------------------
@app.get("/health")
def health():
    """Liveness: the process is up. Never touches dependencies."""
    return jsonify({"status": "ok", "hostname": HOSTNAME})


@app.get("/ready")
def ready():
    """Readiness: can we serve real traffic? Postgres is required, Redis is not."""
    db, rd = check_db(), check_redis()
    status = 200 if db == "up" else 503
    return jsonify({"database": db, "redis": rd, "hostname": HOSTNAME}), status


# ---------------------------------------------------------------------------
# API
# ---------------------------------------------------------------------------
@app.get("/api/info")
def info():
    visits = None
    try:
        visits = cache.incr("shopnow:visits")
    except redis.RedisError:
        pass
    return jsonify(
        {
            "service": "backend",
            "hostname": HOSTNAME,
            "version": VERSION,
            "uptime_seconds": int(time.time() - STARTED_AT),
            "database": check_db(),
            "redis": check_redis(),
            "visits": visits,
        }
    )


@app.get("/api/products")
def list_products():


    cached, redis_state = safe_cache_get(PRODUCTS_CACHE_KEY)
    if cached:
        return jsonify({"products": json.loads(cached), "cache": "hit", "served_by": HOSTNAME})

    def query(cur):
        cur.execute("SELECT id, name, price_cents, stock FROM products ORDER BY id")
        return cur.fetchall()

    try:
        products = with_db(query)
    except psycopg2.Error as exc:
        return db_unavailable(exc)

    products = [dict(p) for p in products]
    if redis_state == "ok":
        safe_cache_set(PRODUCTS_CACHE_KEY, json.dumps(products), CACHE_TTL)
        cache_state = "miss"
    else:
        cache_state = "unavailable"
    return jsonify({"products": products, "cache": cache_state, "served_by": HOSTNAME})


@app.get("/api/orders")
def list_orders():
    def query(cur):
        cur.execute(
            """
            SELECT o.id, p.name AS product, o.quantity, o.served_by,
                   to_char(o.created_at, 'YYYY-MM-DD HH24:MI:SS') AS created_at
            FROM orders o JOIN products p ON p.id = o.product_id
            ORDER BY o.id DESC LIMIT 10
            """
        )
        return cur.fetchall()

    try:
        orders = with_db(query)
    except psycopg2.Error as exc:
        return db_unavailable(exc)
    return jsonify({"orders": [dict(o) for o in orders], "served_by": HOSTNAME})


@app.post("/api/orders")
def create_order():
    body = request.get_json(silent=True) or {}
    try:
        product_id = int(body.get("product_id"))
        quantity = int(body.get("quantity", 1))
    except (TypeError, ValueError):
        return jsonify({"error": "product_id and quantity must be integers"}), 400
    if quantity < 1:
        return jsonify({"error": "quantity must be at least 1"}), 400

    def txn(cur):
        cur.execute(
            "UPDATE products SET stock = stock - %s WHERE id = %s AND stock >= %s RETURNING name, stock",
            (quantity, product_id, quantity),
        )
        row = cur.fetchone()
        if row is None:
            return None
        cur.execute(
            "INSERT INTO orders (product_id, quantity, served_by) VALUES (%s, %s, %s) RETURNING id",
            (product_id, quantity, HOSTNAME),
        )
        return {"order_id": cur.fetchone()["id"], "product": row["name"], "remaining_stock": row["stock"]}

    try:
        result = with_db(txn)
    except psycopg2.Error as exc:
        return db_unavailable(exc)

    if result is None:
        return jsonify({"error": "unknown product or not enough stock"}), 409

    safe_cache_delete(PRODUCTS_CACHE_KEY)  # stock changed, invalidate cache
    log.info("Order %s created for %s x%s", result["order_id"], result["product"], quantity)
    return jsonify({**result, "served_by": HOSTNAME}), 201


if __name__ == "__main__":
    # Local development only. In containers, run with gunicorn (see README).
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "5000")))
