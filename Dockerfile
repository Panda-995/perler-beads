FROM node:22-bookworm-slim AS builder

WORKDIR /app

ENV NEXT_TELEMETRY_DISABLED=1

COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund

COPY . .
RUN npm run build

FROM nginx:stable-alpine AS runner

LABEL org.opencontainers.image.source="https://github.com/Zippland/perler-beads" \
      org.opencontainers.image.licenses="AGPL-3.0" \
      org.opencontainers.image.description="Perler Beads Generator"

COPY nginx.conf /etc/nginx/nginx.conf
COPY --from=builder --chown=nginx:nginx /app/out /usr/share/nginx/html

USER nginx

EXPOSE 3000

STOPSIGNAL SIGQUIT

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD ["wget", "-q", "-T", "5", "-O", "/dev/null", "http://127.0.0.1:3000/healthz"]

ENTRYPOINT ["nginx", "-g", "daemon off;"]
