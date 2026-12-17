FROM node:22-alpine

RUN addgroup -S appgroup && adduser -S appuser -G appgroup

WORKDIR /app
COPY package*.json .

RUN npm ci --omit=dev
COPY --chown=appuser:appuser . .

USER appuser

EXPOSE 3000
ENTRYPOINT ["node", "server.js"]
