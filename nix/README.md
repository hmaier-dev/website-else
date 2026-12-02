# Mit Nix bauen und auf NixOS betreiben

Das Flake im Hauptverzeichnis liefert:

| Ausgabe | Was |
|---|---|
| `packages.<system>.website` (= `default`) | die fertige Website (statische Dateien, wie das Docker-Image `website`) |
| `packages.<system>.backend` | das Go-Backend als Programm `website-else-backend` |
| `packages.<system>.hugo` | das offizielle Hugo 0.160.1 (gleiche Version wie im `Dockerfile`) |
| `nixosModules.default` | NixOS-Modul: Backend als systemd-Dienst + nginx-Host |
| `checks.<system>.module` | VM-Test des Moduls |

Systeme: `x86_64-linux` und `aarch64-linux`.

## Bauen

```bash
nix build .#website      # → ./result/index.html …
nix build .#backend      # → ./result/bin/website-else-backend
```

Andere Adresse oder Entwürfe mitbauen (z. B. für eine Testinstanz):

```nix
website-else.packages.x86_64-linux.website.override {
  baseURL = "https://test.elisa-adam.com/";
  buildDrafts = true;
}
```

Die Commit-Anzeige im Footer kommt automatisch aus dem Flake (`self.rev`).

## Auf einem NixOS-Server

`flake.nix` des Servers:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    website-else.url = "github:hmaier-dev/website-else";
    website-else.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { nixpkgs, website-else, ... }: {
    nixosConfigurations.server = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        website-else.nixosModules.default
        ./configuration.nix
      ];
    };
  };
}
```

`configuration.nix`:

```nix
{
  services.website-else = {
    enable = true;
    domain = "elisa-adam.com";
    serverAliases = [ "www.elisa-adam.com" ];
    nginx.openFirewall = true;

    # Ungeheime Einstellungen (landen im Nix-Store)
    backend.environment = {
      PAYPAL_MODE = "live";
      SMTP_HOST = "smtp.example.org";
      SMTP_PORT = "587";
    };
    # Geheimes: eine Zeile pro Wert (NAME=wert), z. B. mit sops-nix oder agenix
    backend.environmentFile = "/run/secrets/website-else.env";

    # Optional: Verwaltung per Authentik schützen
    authentik.outpostUrl = "http://127.0.0.1:9000";
  };

  # HTTPS
  security.acme = { acceptTerms = true; defaults.email = "…"; };
  services.nginx.virtualHosts."elisa-adam.com" = {
    enableACME = true;
    forceSSL = true;
  };
}
```

Welche Einstellungen das Backend kennt, steht in `backend/README.md`.

Neue Version ausrollen:

```bash
nix flake update website-else && nixos-rebuild switch --flake .#server
```

### Was das Modul einrichtet

- **Dienst `website-else-backend`**: lauscht nur auf `127.0.0.1:3000` (`backend.port`),
  läuft als eigener, wechselnder Benutzer (`DynamicUser`) mit strenger systemd-Absicherung.
  Die Datenbank liegt in `/var/lib/private/website-else/sqlite.db`.
- **Shop-Preise**: Das Backend liest den Katalog direkt aus der gebauten Website
  (`file://…/shop/index.json`) – Website und Backend haben damit immer denselben Stand.
- **nginx**: liefert die Website aus und leitet `/events/load`, `/mailbox/`, `/shop/api/`
  und `/manage/api/` ans Backend weiter. Ein vom Browser mitgeschickter Header
  `X-authentik-username` wird dabei immer verworfen.
- **Mit Authentik** (`authentik.outpostUrl`): `/manage/`, `/events/manage/` und `/manage/api/`
  nur nach Login; `/outpost.goauthentik.io` wird zum Outpost weitergeleitet.
  **Ohne Authentik** bleibt die Verwaltung gesperrt (HTTP 401), nicht offen.

### Umzug von Docker

Bestehende Datenbank übernehmen (einmalig, vor dem ersten Start oder bei gestopptem Dienst):

```bash
systemctl stop website-else-backend
install -d -m 700 /var/lib/private/website-else
cp sqlite.db /var/lib/private/website-else/sqlite.db
systemctl start website-else-backend   # systemd passt die Besitzrechte selbst an
```

## Wartung

- **Go-Abhängigkeiten geändert** (`backend/go.mod`/`go.sum`): in `nix/backend.nix`
  `vendorHash = lib.fakeHash;` setzen, `nix build .#backend` ausführen und den
  angezeigten Hash eintragen.
- **Hugo-Version**: in `nix/hugo.nix` (mit beiden Hashes); bitte gleich halten mit
  `Dockerfile` und `shell.nix`. Hugo ab 0.161 lehnt das Tailwind-Programm aus nixpkgs ab,
  deshalb hier das offizielle Hugo-Binary.
- **Tailwind** kommt aus nixpkgs (`tailwindcss_4`), im `Dockerfile` ist die Version fest
  eingetragen. Kleine Unterschiede im CSS sind möglich.
- **Test**: `nix flake check` bzw. `nix build .#checks.x86_64-linux.module -L`
  (startet eine VM; braucht KVM, sonst sehr langsam).
