FROM node:22-alpine

ENV NODE_ENV=production

WORKDIR /app

# Dependencies first: this layer is reused until package*.json changes.
COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

# Root owns the code; the app only needs to read it.
COPY server.js ./
COPY public ./public

# The official image ships a "node" user with UID 1000. Numeric so Kubernetes
# can verify runAsNonRoot.
USER 1000

EXPOSE 3000

HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
  CMD ["wget", "-qO-", "http://127.0.0.1:3000/health"]

# Exec form: node is PID 1 and receives SIGTERM directly.
CMD ["node", "server.js"]
