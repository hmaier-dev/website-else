# Go-Backend (Termine, Kontaktformular, Shop, Verwaltung)
#   nix build .#backend   →   result/bin/website-else-backend
{ lib, buildGo125Module, version ? "unstable" }:

buildGo125Module {
  pname = "website-else-backend";
  inherit version;

  src = lib.fileset.toSource {
    root = ../backend;
    fileset = lib.fileset.unions [
      ../backend/go.mod
      ../backend/go.sum
      ../backend/main.go
      ../backend/schema.sql
      ../backend/internal
      ../backend/cmd
    ];
  };

  # Ändert sich, wenn sich backend/go.sum ändert. Dann baut Nix einmal mit
  # Fehler und nennt den neuen Wert ("got: sha256-…") – den hier eintragen.
  vendorHash = "sha256-IPcfCfMWtEPfg7Lu52xZtss8i2Ger/TAAUG9/uOv7RQ=";

  # sqlite (mattn/go-sqlite3) braucht cgo
  env.CGO_ENABLED = 1;
  ldflags = [ "-s" "-w" ];

  # Die Tests laufen beim Bauen mit (go test ./...).
  doCheck = true;

  postInstall = ''
    mv $out/bin/backend $out/bin/website-else-backend
    # Hilfsprogramm nur für Tests (Fake-PayPal), nicht ausliefern
    rm -f $out/bin/fakepaypal
  '';

  meta = {
    description = "Backend der Website von Einfach Else";
    homepage = "https://github.com/hmaier-dev/website-else";
    license = lib.licenses.gpl3Only;
    mainProgram = "website-else-backend";
    platforms = lib.platforms.linux;
  };
}
