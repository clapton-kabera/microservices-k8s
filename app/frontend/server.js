/**
 * ShopNow Frontend (Node.js / Express)
 *
 * - Serves the single-page UI from ./public
 * - Proxies /api/* to the backend at BACKEND_URL (server-side, so the browser
 *   never needs to know where the backend lives - that is the orchestrator's job)
 * - /status combines frontend + backend identity (used by the UI and probe script)
 */
const express = require("express");
const http = require("http");
const os = require("os");
const path = require("path");

const PORT = parseInt(process.env.PORT || "3000", 10);
const BACKEND_URL = (process.env.BACKEND_URL || "http://localhost:5000").replace(/\/$/, "");
const APP_ENV = process.env.APP_ENV || "local";
const HOSTNAME = os.hostname();
const TIMEOUT_MS = parseInt(process.env.BACKEND_TIMEOUT_MS || "3000", 10);

const app = express();
app.use(express.json());

const log = (...args) => console.log(new Date().toISOString(), ...args);

// Liveness for the orchestrator / load balancer. Does not call the backend.
app.get("/health", (_req, res) => {
  res.json({ status: "ok", service: "frontend", hostname: HOSTNAME });
});

// A new connection (and DNS lookup) per request, on purpose: with keep-alive the
// frontend would stick to one backend replica, hiding load balancing and service
// discovery changes during the demo. Fine for a lab; you'd pool in production.
const noKeepAlive = new http.Agent({ keepAlive: false });

function callBackend(method, urlPath, body) {
  return new Promise((resolve, reject) => {
    const payload = body && method !== "GET" ? JSON.stringify(body) : null;
    const req = http.request(
      `${BACKEND_URL}${urlPath}`,
      {
        method,
        agent: noKeepAlive,
        timeout: TIMEOUT_MS,
        headers: {
          "content-type": "application/json",
          ...(payload ? { "content-length": Buffer.byteLength(payload) } : {}),
        },
      },
      (resp) => {
        let text = "";
        resp.setEncoding("utf8");
        resp.on("data", (chunk) => (text += chunk));
        resp.on("end", () => {
          let data;
          try {
            data = JSON.parse(text);
          } catch {
            data = { raw: text };
          }
          resolve({ status: resp.statusCode, data });
        });
      }
    );
    req.on("timeout", () => req.destroy(new Error(`timeout after ${TIMEOUT_MS}ms`)));
    req.on("error", reject);
    if (payload) req.write(payload);
    req.end();
  });
}

// Combined status: which frontend served you, and what it sees of the backend.
app.get("/status", async (_req, res) => {
  const frontend = { hostname: HOSTNAME, app_env: APP_ENV, backend_url: BACKEND_URL };
  try {
    const { status, data } = await callBackend("GET", "/api/info");
    res.status(status === 200 ? 200 : 502).json({ frontend, backend: data });
  } catch (err) {
    log("backend unreachable:", err.message);
    res.status(502).json({ frontend, backend: null, error: `backend unreachable: ${err.message}` });
  }
});

// Generic proxy for everything under /api
app.all("/api/*", async (req, res) => {
  try {
    const { status, data } = await callBackend(req.method, req.originalUrl, req.body);
    res.status(status).json(data);
  } catch (err) {
    log(`proxy ${req.method} ${req.originalUrl} failed:`, err.message);
    res.status(502).json({ error: `backend unreachable: ${err.message}`, frontend: HOSTNAME });
  }
});

app.use(express.static(path.join(__dirname, "public")));

const server = app.listen(PORT, "0.0.0.0", () => {
  log(`ShopNow frontend on :${PORT} (env=${APP_ENV}, backend=${BACKEND_URL}, host=${HOSTNAME})`);
});

// Graceful shutdown so orchestrators can stop the container cleanly.
for (const sig of ["SIGTERM", "SIGINT"]) {
  process.on(sig, () => {
    log(`${sig} received, shutting down`);
    server.close(() => process.exit(0));
    setTimeout(() => process.exit(0), 5000).unref();
  });
}
