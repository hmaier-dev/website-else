# Hugo in genau der Version wie im Dockerfile und in shell.nix (offizielles Release).
# Warum nicht pkgs.hugo? Ab Hugo 0.161 lehnt Hugo das tailwindcss aus nixpkgs ab
# (dort ein Wrapper-Skript: "binary tailwindcss is not a Node.js script").
#
# Beim Versionswechsel: Version hier, im Dockerfile und in shell.nix ändern und die
# Hashes neu holen:  nix-prefetch-url https://github.com/gohugoio/hugo/releases/download/v<VERSION>/hugo_<VERSION>_linux-amd64.tar.gz
{ lib, stdenvNoCC, fetchurl }:

let
  version = "0.160.1";
  sources = {
    x86_64-linux = {
      arch = "amd64";
      hash = "sha256-L3L++mzpRJB/dMNsNavKowbN0i5kZHqe5bMo/Av7Z74=";
    };
    aarch64-linux = {
      arch = "arm64";
      hash = "sha256-L6SM8Whpxt5OjoPrIdvxr04Qvo4iCqMnxunbiQahKDo=";
    };
  };
  src = sources.${stdenvNoCC.hostPlatform.system}
    or (throw "hugo ${version}: kein Release für ${stdenvNoCC.hostPlatform.system}");
in
stdenvNoCC.mkDerivation {
  pname = "hugo-bin";
  inherit version;

  src = fetchurl {
    url = "https://github.com/gohugoio/hugo/releases/download/v${version}/hugo_${version}_linux-${src.arch}.tar.gz";
    inherit (src) hash;
  };
  sourceRoot = ".";

  # Statisch gebautes Go-Programm, läuft ohne Anpassung
  dontConfigure = true;
  dontBuild = true;
  installPhase = ''
    install -Dm755 hugo $out/bin/hugo
  '';

  meta = {
    description = "Hugo ${version} (offizielles Release)";
    homepage = "https://gohugo.io/";
    license = lib.licenses.asl20;
    mainProgram = "hugo";
    platforms = lib.attrNames sources;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
