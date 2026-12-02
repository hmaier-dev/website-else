{
  description = "Website von Einfach Else (Hugo) und Go-Backend – Pakete und NixOS-Modul";

  # Gleiche nixpkgs-Version wie shell.nix
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

  outputs = { self, nixpkgs }:
    let
      lib = nixpkgs.lib;
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAllSystems = f: lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      # Für die Commit-Anzeige im Footer (bei ungespeicherten Änderungen ohne Link-Ziel auf GitHub)
      commit = self.rev or (lib.removeSuffix "-dirty" (self.dirtyRev or ""));
      commitTime = toString (self.lastModified or "");
      version = "0-unstable-${builtins.substring 0 8 (self.lastModifiedDate or "19700101")}";
    in
    {
      packages = forAllSystems (pkgs: rec {
        hugo = pkgs.callPackage ./nix/hugo.nix { };
        website = pkgs.callPackage ./nix/website.nix { inherit version commit commitTime hugo; };
        backend = pkgs.callPackage ./nix/backend.nix { inherit version; };
        default = website;
      });

      nixosModules.default = import ./nix/module.nix self;
      nixosModules.website-else = self.nixosModules.default;

      checks = forAllSystems (pkgs: {
        inherit (self.packages.${pkgs.stdenv.hostPlatform.system}) website backend;
        module = import ./nix/test.nix self { inherit pkgs; };
      });

      formatter = forAllSystems (pkgs: pkgs.nixfmt);
    };
}
