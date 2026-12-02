#!/usr/bin/env bash
# Hugo-Entwicklungsserver im Container (gleiche Hugo-/Tailwind-Version wie im Build).
# Danach: http://localhost:1313
set -euo pipefail
cd "$(dirname "$0")"
docker build --target hugo --tag hugo_server .
docker run --rm -it --name hugo_server \
    --volume "$(pwd)":/src \
    --publish 1313:1313 \
    hugo_server \
    hugo server --bind 0.0.0.0 --baseURL http://localhost:1313/
