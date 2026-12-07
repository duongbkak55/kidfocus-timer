# Build context = repo root (see oci-server/README.md).
FROM node:22-alpine
WORKDIR /app
COPY oci-server/package.json package.json
RUN npm install --omit=dev
COPY oci-server/server.js server.js
COPY functions/ functions/
EXPOSE 8080
CMD ["node", "server.js"]
