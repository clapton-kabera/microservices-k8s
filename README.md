# ShopNow — application code

This repo contains the **application only**. Everything that packages, ships and runs it
(Dockerfiles, docker-compose, Terraform, ECS task definitions, Kubernetes manifests) is
**your** DevOps work for the lab and does not exist yet.

```
shopnow/
├── app/
│   ├── frontend/        Node.js 18+ / Express  — UI + proxy to backend
│   └── backend/         Python 3.12 / Flask    — REST API on Postgres + Redis
├── scripts/
│   └── probe.sh         Prints one status line per second; used to measure recovery
└── README.md            ← you are here (the "app contract")
```

Suggested places for your work (create as you go): `docker-compose.yml` at the root,
`app/*/Dockerfile`, `infra/` (Terraform), `k8s/` (manifests), `docs/` (write-ups, screenshots).

---

## Architecture

```
 Browser ──HTTP──▶ frontend :3000 ──HTTP (BACKEND_URL)──▶ backend :5000 ──▶ postgres :5432
                                                                     └──▶ redis    :6379
```

The browser only ever talks to the **frontend**. The frontend calls the backend
**server-side** using `BACKEND_URL`. Because of that, the value of `BACKEND_URL` is
where your service discovery shows up:

| Environment | `BACKEND_URL` would look like |
|---|---|
| docker-compose | `http://backend:5000` (compose service name) |
| ECS + Cloud Map | `http://backend.<namespace>:5000` |
| EKS | `http://backend:5000` (Kubernetes Service name) |

---

## Frontend (`app/frontend`)

| | |
|---|---|
| Runtime | Node.js 18+ (use Node 22) |
| Install | `npm ci --omit=dev` (a `package-lock.json` is included) |
| Start | `node server.js` |
| Port | `3000` (override with `PORT`) |
| Liveness / LB health check | `GET /health` → 200, never calls the backend |
| Shutdown | Handles `SIGTERM` gracefully |

**Environment variables**

| Variable | Default | Purpose |
|---|---|---|
| `BACKEND_URL` | `http://localhost:5000` | Where the backend lives. **Required** in any real deployment. |
| `APP_ENV` | `local` | Label shown in the UI header badge. Set to `docker`, `ecs`, `eks`. |
| `PORT` | `3000` | Listen port |
| `BACKEND_TIMEOUT_MS` | `3000` | Timeout for calls to the backend |

**Routes**

| Route | What it does |
|---|---|
| `GET /` | The UI |
| `GET /status` | Frontend hostname + backend `/api/info` in one JSON object |
| `ANY /api/*` | Proxied as-is to `BACKEND_URL` |

---

## Backend (`app/backend`)

| | |
|---|---|
| Runtime | Python 3.12+ |
| Install | `pip install -r requirements.txt` |
| Start (containers) | `gunicorn -b 0.0.0.0:5000 -w 2 app:app` |
| Port | `5000` |
| Liveness | `GET /health` → 200 always (no dependency checks) |
| Readiness | `GET /ready` → 200 if Postgres reachable, 503 otherwise |

**Environment variables**

| Variable | Default | Purpose |
|---|---|---|
| `DB_HOST` | `localhost` | Postgres host |
| `DB_PORT` | `5432` | |
| `DB_NAME` | `shopnow` | |
| `DB_USER` | `shopnow` | |
| `DB_PASSWORD` | `shopnow` | Treat as a secret |
| `REDIS_HOST` | `localhost` | Redis host |
| `REDIS_PORT` | `6379` | |
| `CACHE_TTL_SECONDS` | `30` | Product list cache TTL |
| `APP_VERSION` | `1.0.0` | Shown in `/api/info`, handy to prove a new image rolled out |

**API**

| Route | Notes |
|---|---|
| `GET /api/info` | hostname, uptime, version, db/redis status, visit counter |
| `GET /api/products` | Cached in Redis; response says `cache: hit / miss / unavailable` |
| `GET /api/orders` | Last 10 orders, each with the backend hostname that handled it |
| `POST /api/orders` | Body `{"product_id": 1, "quantity": 1}` → 201, or 409 if out of stock |

**Behaviour you can rely on (and demo)**

- **Schema is automatic.** On first DB use the backend creates its tables and seeds 6
  products. No migration step needed.
- **Survives a database reset.** If Postgres restarts with empty storage, the backend
  notices the missing tables, recreates and reseeds them, and carries on.
- **Redis is optional.** If Redis is down, the API still works; only the cache and the
  visit counter stop. `/ready` stays 200.
- **Postgres is required.** If it's down, data endpoints return 503 and `/ready` returns
  503. `/health` stays 200 so the orchestrator does not restart a healthy backend
  just because the DB is having a bad moment.

---

## Postgres & Redis

Use the official images. The backend needs a database and user matching `DB_NAME`,
`DB_USER`, `DB_PASSWORD`; the official Postgres image creates them from
`POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD`. Redis needs no configuration.

---

## Run without containers (optional sanity check)

```bash
# with a local postgres + redis running
cd app/backend  && pip install -r requirements.txt && python app.py      # :5000
cd app/frontend && npm ci && BACKEND_URL=http://localhost:5000 node server.js  # :3000
```

## Measuring recovery

```bash
./scripts/probe.sh http://localhost:3000          # local
./scripts/probe.sh http://<alb-dns-name> 0.5 | tee docs/ecs-resiliency.log
```

Each line shows which frontend and backend container answered, so with 2+ replicas you
can also *see* load balancing happen. On errors it prints `❌`, and when service comes
back it prints `✅ RECOVERED after Ns`.
