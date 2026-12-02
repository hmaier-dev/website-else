# Statische Website (Hugo + Tailwind)
#   nix build .#website   →   result/ ist der Ordner, den der Webserver ausliefert
#
# Anpassen per override, z. B. für lokale Tests:
#   website.override { baseURL = "http://localhost:8080/"; buildDrafts = true; }
{
  lib,
  stdenvNoCC,
  tailwindcss_4,
  # Kommt aus nix/hugo.nix (siehe flake.nix), nicht aus nixpkgs
  hugo,
  version ? "unstable",
  baseURL ? "https://elisa-adam.com/",
  buildDrafts ? false,
  # Für die Anzeige im Footer ("Version abc1234 vom …"), siehe layouts/_partials/version.html
  commit ? "",
  commitTime ? "",
}:

stdenvNoCC.mkDerivation {
  pname = "website-else";
  inherit version;

  # Nur was Hugo braucht – Änderungen an README, Backend-Code usw. bauen die Website nicht neu.
  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../hugo.toml
      ../.gitignore
      ../content
      ../layouts
      ../assets
      ../static
      ../data
      # Tailwind sucht auch in den HTML-Vorlagen des Backends nach CSS-Klassen
      (lib.fileset.fileFilter (file: file.hasExt "html") ../backend/internal)
    ];
  };

  nativeBuildInputs = [ hugo tailwindcss_4 ];

  env = {
    HUGO_COMMIT = commit;
    HUGO_COMMIT_TIME = commitTime;
  };

  buildPhase = ''
    runHook preBuild
    export HOME="$TMPDIR"
    hugo --gc \
      --cacheDir "$TMPDIR/hugo-cache" \
      --baseURL ${lib.escapeShellArg baseURL} \
      ${lib.optionalString buildDrafts "--buildDrafts"}
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    cp -r public "$out"
    runHook postInstall
  '';

  meta = {
    description = "Website von Einfach Else (elisa-adam.com)";
    homepage = "https://elisa-adam.com/";
    license = lib.licenses.gpl3Only;
    platforms = [ "x86_64-linux" "aarch64-linux" ];
  };
}
