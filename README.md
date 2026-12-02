## Develop locally
Benötigt **Hugo ≥ 0.158** (getestet mit 0.158, 0.160 und 0.170; das Docker-Image nutzt 0.160.1).
Alles zum Entwickeln findet man in der `shell.nix`. Damit begibt man sich in eine passende Entwicklungsumgebung.

### Frontend Only
If you want to develop the website further, do it locally. You can start a server with hugo:
```bash
hugo server --bind 0.0.0.0 --baseURL http://$(ip addr | grep -w "inet 192.168" | awk '{print $2}' | cut -d/ -f1):1313/
```
Hugo generate a website which reloads itself on changes.
### Backend Only
To run the HTTP-Endpoints for the backend, just build the binary and execute it.
```bash
cd ./backend
go build -x -v -p 4 -o ./bin/backend main.go && ./bin/backend -db=sqlite.db
```
### Run both together locally
If you want try out both parts together, you can run a traefik-instance which mimics the server-setup:
```bash
docker compose -f compose.example.yml up
docker compose -f compose.example.yml down
```
Make sure you build current images (one `Dockerfile` for both, chosen with `--target`):
```bash
docker build --target website --build-arg BASE_URL=http://localhost/ -t hmaierdev/website-else:local .
docker build --target backend -t hmaierdev/website-else-backend:local .
```

## Publish new images
Beide Images kommen aus dem einen `Dockerfile` im Hauptverzeichnis. Die Adresse der Website
(`baseURL`) wird beim Bauen übergeben – `hugo.toml` muss dafür **nicht** mehr geändert werden.

**Über GitHub Actions (empfohlen):** Unter *Actions → Release (Docker Hub) → Run workflow*.
Baut beide Images, setzt die Commit-Anzeige im Footer und pusht `latest` sowie `sha-<commit>`.
Einmalig einrichten: siehe Kopf von `.github/workflows/release.yml`.

**Von Hand:**
```bash
docker login
docker build --target website \
  --build-arg HUGO_COMMIT=$(git rev-parse HEAD) --build-arg HUGO_COMMIT_TIME=$(git log -1 --format=%ct) \
  -t hmaierdev/website-else:latest .
docker build --target backend -t hmaierdev/website-else-backend:latest .
docker push hmaierdev/website-else:latest
docker push hmaierdev/website-else-backend:latest
```
Versionen von Hugo, Tailwind und Go stehen oben im `Dockerfile` (bitte `shell.nix` gleich halten).

## GitHub Actions
| Workflow | Läuft | Was |
|---|---|---|
| **Go** (`go.yml`) | bei Änderungen in `backend/` | gofmt, go vet, Tests (mit `-race`), Build |
| **Barrierefreiheit** (`accessibility.yml`) | bei jedem Push auf `main` und jedem PR | baut Website + Backend mit dem `Dockerfile` und prüft alle Seiten mit axe-core nach WCAG 2.2 AA (siehe `tests/a11y/README.md`) |
| **Release** (`release.yml`) | ⚠️ nur von Hand | Images bauen und zu Docker Hub pushen |
| **Deploy** (`deploy.yml`) | ⚠️ deaktiviert | Server per SSH aktualisieren; Einrichtung im Kopf der Datei |

## Nix / NixOS
Website und Backend lassen sich auch mit Nix bauen und per NixOS-Modul betreiben:
```bash
nix build .#website
nix build .#backend
```
Anleitung fürs Modul (nginx, systemd, Authentik, Umzug der Datenbank): `nix/README.md`.

## Bilder: Fotograf:innen und Beschreibungen
Alle Angaben zu Fotos stehen zentral in `data/bilder.yaml`. Pro Foto gibt es einen Eintrag:
```yaml
- datei: media/kreis4.webp          # Pfad unter assets/, wie im Inhalt
  fotograf: "Name"                  # klein in der Bildecke + im Impressum unter "Bildnachweise"
  link: "https://…"                 # optional
  beschreibung: "Was zu sehen ist"  # Alternativtext; bei Angeboten/Über mich auch als Bildunterschrift
```
Das gilt automatisch überall, wo das Foto vorkommt. Fehlt bei einem genutzten Foto der Fotograf, weist `hugo` beim Bauen darauf hin.
Einzelne Stellen lassen sich überschreiben: in Shortcodes mit `fotograf="…" fotolink="…" beschreibung="…"`,
im Shop pro Produkt mit `fotograf:` und `bildbeschreibung:`.
