# syntax=docker/dockerfile:1
#
# Ein Dockerfile für beide Images. Welches gebaut wird, bestimmt --target:
#
#   docker build --target website -t hmaierdev/website-else:latest .
#   docker build --target backend -t hmaierdev/website-else-backend:latest .
#
# Für lokale Tests mit compose.example.yml die Website für localhost bauen:
#
#   docker build --target website --build-arg BASE_URL=http://localhost/ -t hmaierdev/website-else:local .
#
# Die Versionen von Hugo, Tailwind und Go stehen nur hier.
# shell.nix (lokale Entwicklung) bitte auf den gleichen Versionen halten.

ARG HUGO_VERSION=0.160.1
ARG TAILWIND_VERSION=4.3.5
ARG GO_VERSION=1.25.1

# ---------------------------------------------------------------------------
# Werkzeug: Hugo + Tailwind (auch für hugo_server.sh)
# ---------------------------------------------------------------------------
FROM debian:bookworm-slim AS hugo
ARG HUGO_VERSION
ARG TAILWIND_VERSION
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl \
 && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL "https://github.com/gohugoio/hugo/releases/download/v${HUGO_VERSION}/hugo_${HUGO_VERSION}_linux-amd64.tar.gz" \
      | tar -xz -C /usr/local/bin hugo \
 && curl -fsSL -o /usr/local/bin/tailwindcss \
      "https://github.com/tailwindlabs/tailwindcss/releases/download/v${TAILWIND_VERSION}/tailwindcss-linux-x64" \
 && chmod +x /usr/local/bin/tailwindcss \
 && hugo version
WORKDIR /src

# ---------------------------------------------------------------------------
# Website bauen
# ---------------------------------------------------------------------------
FROM hugo AS site-build
# Adresse der Website. Für lokale Tests: --build-arg BASE_URL=http://localhost/
ARG BASE_URL=https://elisa-adam.com/
# Letzter Commit für den Footer (layouts/_partials/version.html), optional:
#   --build-arg HUGO_COMMIT=$(git rev-parse HEAD) --build-arg HUGO_COMMIT_TIME=$(git log -1 --format=%ct)
ARG HUGO_COMMIT=""
ARG HUGO_COMMIT_TIME=""
# Zusätzliche Hugo-Schalter, z. B. --buildDrafts für den Barrierefreiheitstest
ARG HUGO_FLAGS=""
# Was hier hineinkommt, regelt .dockerignore. backend/ wird mitgebraucht,
# weil Tailwind auch die Templates des Backends nach CSS-Klassen durchsucht.
COPY . .
RUN HUGO_COMMIT="$HUGO_COMMIT" HUGO_COMMIT_TIME="$HUGO_COMMIT_TIME" \
    hugo --gc --baseURL "$BASE_URL" $HUGO_FLAGS

# Nur die fertigen Dateien – zum Herausholen in der CI:
#   docker buildx build --target site --output type=local,dest=public .
FROM scratch AS site
COPY --from=site-build /src/public /

# ---------------------------------------------------------------------------
# Image: Website (nginx)
# ---------------------------------------------------------------------------
FROM nginx:stable-alpine3.24 AS website
LABEL org.opencontainers.image.source="https://github.com/hmaier-dev/website-else"
COPY --from=site-build /src/public /usr/share/nginx/html
EXPOSE 80

# ---------------------------------------------------------------------------
# Backend bauen
# Bewusst Bookworm wie das Laufzeit-Image: sqlite braucht cgo, und ein auf
# einem neueren Debian gebautes Programm startet auf Bookworm nicht (glibc).
# ---------------------------------------------------------------------------
FROM golang:${GO_VERSION}-bookworm AS go-build
WORKDIR /src
COPY backend/go.mod backend/go.sum ./
RUN --mount=type=cache,target=/go/pkg/mod go mod download
COPY backend/ ./
RUN --mount=type=cache,target=/go/pkg/mod \
    --mount=type=cache,target=/root/.cache/go-build \
    CGO_ENABLED=1 GOOS=linux go build -trimpath -ldflags="-s -w" -o /out/backend .

# ---------------------------------------------------------------------------
# Image: Backend
# ---------------------------------------------------------------------------
FROM debian:bookworm-slim AS backend
LABEL org.opencontainers.image.source="https://github.com/hmaier-dev/website-else"
# ca-certificates: für HTTPS zu PayPal und TLS zum Mailserver
# tzdata: Zeitzonen (Termine, Bestellzeiten)
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates tzdata \
 && rm -rf /var/lib/apt/lists/*
# Die Datenbank liegt als ./sqlite.db im Arbeitsverzeichnis (siehe compose.example.yml)
WORKDIR /root
COPY --from=go-build /out/backend ./backend
EXPOSE 3000
ENTRYPOINT ["./backend"]
