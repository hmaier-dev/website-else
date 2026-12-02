# NixOS-Modul: Website + Backend auf einem Server
#
#   services.website-else = {
#     enable = true;
#     domain = "elisa-adam.com";
#     backend.environmentFile = "/run/secrets/website-else.env";  # PayPal, SMTP …
#   };
#
# Ausführliche Anleitung: nix/README.md
self:
{ config, lib, pkgs, ... }:

let
  cfg = config.services.website-else;
  inherit (lib) mkOption mkEnableOption mkIf types literalExpression;

  system = pkgs.stdenv.hostPlatform.system;
  backendAddr = "127.0.0.1:${toString cfg.backend.port}";
  backendUrl = "http://${backendAddr}";

  # Diesen Header wertet das Backend als "angemeldet" (MANAGE_AUTH_HEADER, Standard von Authentik).
  authHeader = cfg.backend.environment.MANAGE_AUTH_HEADER or "X-authentik-username";
  withAuthentik = cfg.authentik.outpostUrl != null;

  # Anfragen ans Backend. Den Anmelde-Header vom Browser immer verwerfen –
  # sonst könnte sich jemand selbst als angemeldet ausgeben.
  toBackend = {
    proxyPass = backendUrl;
    extraConfig = ''
      proxy_set_header ${authHeader} "";
    '';
  };

  # Authentik (Forward Auth) vor einem Ort: nicht angemeldet → Login bei Authentik
  authentikGuard = ''
    auth_request /outpost.goauthentik.io/auth/nginx;
    error_page 401 = @goauthentik_proxy_signin;
    auth_request_set $auth_cookie $upstream_http_set_cookie;
    add_header Set-Cookie $auth_cookie;
    auth_request_set $authentik_username $upstream_http_x_authentik_username;
  '';
in
{
  options.services.website-else = {
    enable = mkEnableOption "die Website von Einfach Else mit Backend";

    domain = mkOption {
      type = types.str;
      example = "elisa-adam.com";
      description = "Domain der Website. Daraus wird auch die baseURL der Website gebaut.";
    };

    serverAliases = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [ "www.elisa-adam.com" ];
      description = "Weitere Domains für denselben nginx-Host.";
    };

    website.package = mkOption {
      type = types.package;
      default = self.packages.${system}.website.override { baseURL = "https://${cfg.domain}/"; };
      defaultText = literalExpression ''website.override { baseURL = "https://''${domain}/"; }'';
      description = "Die gebaute Website (statische Dateien).";
    };

    backend = {
      package = mkOption {
        type = types.package;
        default = self.packages.${system}.backend;
        defaultText = literalExpression "self.packages.\${system}.backend";
        description = "Das Backend-Programm.";
      };

      port = mkOption {
        type = types.port;
        default = 3000;
        description = "Port des Backends. Es lauscht nur auf 127.0.0.1, nginx leitet weiter.";
      };

      environment = mkOption {
        type = types.attrsOf types.str;
        default = { };
        example = {
          PAYPAL_MODE = "live";
          SMTP_HOST = "smtp.protonmail.ch";
          SMTP_PORT = "587";
          SMTP_USERNAME = "website@elisa-adam.com";
          NOTIFY_EMAIL = "else@example.org";
        };
        description = ''
          Einstellungen fürs Backend (siehe backend/README.md). Nur Ungeheimes –
          diese Werte landen lesbar im Nix-Store. Passwörter und Schlüssel gehören
          in {option}`services.website-else.backend.environmentFile`.
        '';
      };

      environmentFile = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = "/run/secrets/website-else.env";
        description = ''
          Datei mit geheimen Einstellungen, eine pro Zeile (NAME=wert), z. B.
          PAYPAL_CLIENT_ID, PAYPAL_CLIENT_SECRET, SMTP_PASSWORD, API_USERNAME, API_PASSWORD.
          Wird von systemd gelesen und landet nicht im Nix-Store
          (z. B. mit sops-nix oder agenix bereitstellen).
        '';
      };
    };

    nginx = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = ''
          nginx-Host für die Website einrichten: liefert die Dateien aus und leitet
          /events/load, /mailbox, /shop/api und /manage/api ans Backend weiter.
          HTTPS wie gewohnt ergänzen, z. B.
          `services.nginx.virtualHosts."elisa-adam.com" = { enableACME = true; forceSSL = true; };`
        '';
      };

      openFirewall = mkOption {
        type = types.bool;
        default = false;
        description = "Ports 80 und 443 in der Firewall öffnen.";
      };
    };

    authentik.outpostUrl = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "http://127.0.0.1:9000";
      description = ''
        Adresse des Authentik-Outposts. Ist sie gesetzt, schützt nginx die
        Verwaltung (/manage und /manage/api) per Forward Auth.
        Ohne Authentik lehnt das Backend die Verwaltungs-API ab (HTTP 401) –
        die Verwaltung ist dann nicht nutzbar, aber auch nicht offen.
      '';
    };
  };

  config = mkIf cfg.enable {
    systemd.services.website-else-backend = {
      description = "Einfach Else – Backend (Termine, Kontakt, Shop)";
      wantedBy = [ "multi-user.target" ];
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];

      environment = {
        LISTEN_ADDR = backendAddr;
        # Preise direkt aus der gebauten Website lesen (gleiche Version, kein Netzwerk nötig)
        SHOP_CATALOG_URL = "file://${cfg.website.package}/shop/index.json";
      } // cfg.backend.environment;

      serviceConfig = {
        ExecStart = lib.getExe cfg.backend.package;
        Restart = "on-failure";

        # Die Datenbank liegt als sqlite.db im Arbeitsverzeichnis
        # (bei DynamicUser tatsächlich unter /var/lib/private/website-else).
        DynamicUser = true;
        StateDirectory = "website-else";
        StateDirectoryMode = "0700";
        WorkingDirectory = "/var/lib/website-else";
        EnvironmentFile = lib.optional (cfg.backend.environmentFile != null) cfg.backend.environmentFile;

        # Absicherung
        NoNewPrivileges = true;
        CapabilityBoundingSet = "";
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        PrivateDevices = true;
        ProtectClock = true;
        ProtectHostname = true;
        ProtectKernelLogs = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        ProtectControlGroups = true;
        ProtectProc = "invisible";
        RestrictAddressFamilies = [ "AF_INET" "AF_INET6" "AF_UNIX" ];
        RestrictNamespaces = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        SystemCallArchitectures = "native";
        SystemCallFilter = [ "@system-service" "~@privileged" "~@resources" ];
        UMask = "0077";
      };
    };

    services.nginx = mkIf cfg.nginx.enable {
      enable = true;
      recommendedProxySettings = lib.mkDefault true;
      recommendedGzipSettings = lib.mkDefault true;

      virtualHosts.${cfg.domain} = {
        inherit (cfg) serverAliases;
        root = cfg.website.package;

        extraConfig = lib.optionalString withAuthentik ''
          # Authentik schickt große Header (Cookies)
          proxy_buffers 8 16k;
          proxy_buffer_size 32k;
        '';

        locations = {
          "/events/load" = toBackend;
          "/mailbox/" = toBackend;
          "/shop/api/" = toBackend;

          # Verwaltung
          "/manage/api/" =
            if withAuthentik then {
              proxyPass = backendUrl;
              extraConfig = authentikGuard + ''
                proxy_set_header ${authHeader} $authentik_username;
              '';
            } else toBackend;
        } // lib.optionalAttrs withAuthentik {
          # Die Verwaltungsseite selbst (statisch) ebenfalls nur nach Login
          "/manage/".extraConfig = authentikGuard;
          "/events/manage/".extraConfig = authentikGuard;

          # Authentik-Endpunkte (Login, Rückleitung) – ohne Anmeldung erreichbar
          "/outpost.goauthentik.io" = {
            proxyPass = "${cfg.authentik.outpostUrl}/outpost.goauthentik.io";
            recommendedProxySettings = false;
            extraConfig = ''
              proxy_set_header Host $host;
              proxy_set_header X-Original-URL $scheme://$http_host$request_uri;
              add_header Set-Cookie $auth_cookie;
              auth_request_set $auth_cookie $upstream_http_set_cookie;
              proxy_pass_request_body off;
              proxy_set_header Content-Length "";
            '';
          };
          "@goauthentik_proxy_signin".extraConfig = ''
            internal;
            add_header Set-Cookie $auth_cookie;
            return 302 /outpost.goauthentik.io/start?rd=$scheme://$http_host$request_uri;
          '';
        };
      };
    };

    networking.firewall.allowedTCPPorts = mkIf (cfg.nginx.enable && cfg.nginx.openFirewall) [ 80 443 ];
  };
}
