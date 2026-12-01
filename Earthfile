VERSION 0.8

build:
  # Basis-Image (Hugo + Tailwind) wird direkt aus ./Dockerfile gebaut,
  # damit Hugo- und Tailwind-Version im Repo versioniert sind.
  FROM DOCKERFILE .

  # Hugo cannot work in root (/)
  WORKDIR tmp
  COPY --dir content static assets layouts backend ./
  COPY hugo.toml hugo.toml
  COPY tailwind.config.js tailwind.config.js
  RUN find ./content
  RUN find ./layouts
  # Letzter Commit für den Footer (layouts/_partials/version.html).
  # Eingebaute Earthly-Variablen, müssen mit ARG angemeldet werden.
  ARG EARTHLY_GIT_HASH
  ARG EARTHLY_GIT_COMMIT_TIMESTAMP
  RUN HUGO_COMMIT=$EARTHLY_GIT_HASH HUGO_COMMIT_TIME=$EARTHLY_GIT_COMMIT_TIMESTAMP hugo
  RUN ls -la public
  RUN find ./public
  # SAVE ARTIFACT ./public AS LOCAL ./public
  SAVE ARTIFACT ./public

run:
  FROM nginx:stable-alpine3.24
  ARG tag
  LABEL org.opencontainers.image.source='https://codeberg.org/schnelles_geraet/website-else'
  COPY +build/public /usr/share/nginx/html
  EXPOSE 8080
  SAVE IMAGE --push hmaierdev/website-else:$tag

# setup-ssh:
#   FROM debian:bullseye
#   RUN apt-get update && apt-get install -y openssh-client rsync
#   RUN mkdir -p ~/.ssh
#   RUN --secret key echo "$key" > /root/.ssh/id_ed25519
#   RUN chmod 600 /root/.ssh/id_ed25519
#   RUN --secret known_hosts echo "$known_hosts" > /root/.ssh/known_hosts

# deploy:
#   BUILD +run
#   FROM +setup-ssh
#   RUN --no-cache --secret username --secret host --secret dir ssh $username@$host "docker pull hmaierdev/website-else:latest"
#   RUN --no-cache --secret username --secret host --secret dir ssh $username@$host "cd $dir; docker compose down website; docker compose up -d website"
