# Beside this have `release` and `agents`, and `releases/` with what `release build` has made. No token and no key goes in here.
FROM node:22-slim
RUN apt-get update && apt-get install -y --no-install-recommends git ripgrep procps ca-certificates && rm -rf /var/lib/apt/lists/* && npm install -g @anthropic-ai/claude-code
COPY release agents k8s/start.sh /usr/local/bin/
COPY releases/ /app/
RUN chmod +x /usr/local/bin/*
USER 1000
WORKDIR /node
