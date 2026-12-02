# NixOS-VM-Test: startet einen Server mit dem Modul und prüft Website,
# Backend-Weiterleitung und den Schutz der Verwaltung.
#   nix build .#checks.x86_64-linux.module -L
self:
{ pkgs, ... }:

pkgs.testers.runNixOSTest {
  name = "website-else";

  nodes.server = { ... }: {
    imports = [ self.nixosModules.default ];
    services.website-else = {
      enable = true;
      domain = "website.test";
      # Entwürfe mitbauen, damit auch der Shop-Katalog (shop/index.json) entsteht
      website.package = self.packages.${pkgs.stdenv.hostPlatform.system}.website.override {
        baseURL = "http://website.test/";
        buildDrafts = true;
      };
    };
    networking.hosts."127.0.0.1" = [ "website.test" ];
  };

  testScript = ''
    server.wait_for_unit("website-else-backend.service")
    server.wait_for_unit("nginx.service")
    server.wait_for_open_port(80)

    with subtest("Website wird ausgeliefert"):
        html = server.succeed("curl -fsS http://website.test/")
        assert "Einfach" in html, html[:500]
        server.succeed("curl -fsS http://website.test/kontakt/ | grep -q 'Lass uns was'")
        server.succeed("curl -fsS -o /dev/null http://website.test/shop/index.json")

    with subtest("Backend nur lokal erreichbar"):
        server.succeed("ss -ltnH | grep -q '127.0.0.1:3000'")
        server.fail("ss -ltnH | grep -q '0.0.0.0:3000'")

    with subtest("Weiterleitung ans Backend"):
        server.succeed("curl -fsS 'http://website.test/events/load?out=json&sort=next'")
        server.succeed(
            "curl -fsS -X POST http://website.test/mailbox/contact "
            "--data-urlencode name=Test --data-urlencode email=test@example.org "
            "--data-urlencode message=Hallo --data-urlencode approval=on"
        )
        server.succeed("curl -fsS http://website.test/shop/api/config | grep -q enabled")

    with subtest("Datenbank im State-Verzeichnis"):
        server.succeed("test -s /var/lib/private/website-else/sqlite.db")

    with subtest("Verwaltung ohne Anmeldung gesperrt"):
        code = server.succeed("curl -s -o /dev/null -w '%{http_code}' http://website.test/manage/api/events")
        assert code == "401", f"erwartet 401, bekommen {code}"

    with subtest("Gefälschter Anmelde-Header wird verworfen"):
        code = server.succeed(
            "curl -s -o /dev/null -w '%{http_code}' -H 'X-authentik-username: eindringling' "
            "http://website.test/manage/api/events"
        )
        assert code == "401", f"erwartet 401, bekommen {code}"
  '';
}
