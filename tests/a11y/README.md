# Barrierefreiheitstest

Prüft die ganze Website mit [axe-core](https://github.com/dequelabs/axe-core) nach
**WCAG 2.2 AA** (plus Best Practices). Läuft automatisch als GitHub Action
„Barrierefreiheit“ bei jedem Push auf `main` und bei jedem Pull Request.

Geprüft wird:

- jede gebaute Seite auf Desktop (1280 px) und Handy (390 px), Entwürfe inklusive
- jede Seite bei 320 px Breite auf seitliches Scrollen (WCAG 1.4.10)
- Zustände nach Bedienung: Verwaltung (alle Bereiche, Termin bearbeiten),
  gefüllter Warenkorb, abgeschicktes Kontaktformular
- Tastatur: Sprunglink als erster Tab-Halt, Escape schließt das Menü,
  Laufschrift lässt sich anhalten

Das Ergebnis steht in der Action unter „Summary“. Ein einziger Fehler lässt den Test scheitern.

Wichtig: Ein automatischer Test findet erfahrungsgemäß nur einen Teil der Probleme.
Ob z. B. eine Bildbeschreibung wirklich passt, muss ein Mensch beurteilen.

## Lokal ausführen

```bash
# 1. Website (mit Entwürfen) und Backend bauen
docker buildx build --target site --build-arg BASE_URL=http://localhost:8099/ \
  --build-arg HUGO_FLAGS=--buildDrafts --output type=local,dest=public .
docker build --target backend -t website-else-backend:test .
docker run -d --rm --name a11y-backend -p 3000:3000 website-else-backend:test

# 2. Testserver (Website + Backend wie auf dem Server) und Test
cd tests/a11y
npm ci
npx playwright install chromium
SITE_DIR=../../public node server.mjs &
SITE_DIR=../../public npm test

# 3. Aufräumen
kill %1; docker stop a11y-backend
```

Der Test legt im Backend Beispieltermine und eine Kontaktnachricht an. Deshalb immer
ein frisches Backend ohne echte Datenbank verwenden.
