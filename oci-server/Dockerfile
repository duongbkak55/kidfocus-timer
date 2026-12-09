# Build context = repo root (see oci-server/README.md).
FROM node:22-alpine
WORKDIR /app
RUN apk add --no-cache python3 py3-pip \
    && python3 -m venv /opt/tts \
    && /opt/tts/bin/pip install --no-cache-dir edge-tts==7.4.2
ENV TTS_PYTHON=/opt/tts/bin/python
COPY oci-server/package.json package.json
RUN npm install --omit=dev
COPY oci-server/server.js oci-server/interview-tts.js oci-server/interview-tts.py ./
COPY shared/learning/www/interview-questions.json ./interview-questions.json
COPY functions/ functions/
EXPOSE 8080
CMD ["node", "server.js"]
