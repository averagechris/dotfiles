{
  lib,
  options,
  pkgs,
  ...
}: {
  # The PostgreSQL major version owns the data directory, so the host must
  # choose it; the NixOS default follows stateVersion and would start an empty
  # cluster. See docs/tom.md.
  assertions = [
    {
      assertion = options.services.postgresql.package.highestPrio < (lib.mkDefault null).priority;
      message = "homeAssistant: set services.postgresql.package to the major version that owns the existing Home Assistant database.";
    }
  ];

  services.home-assistant = let
    package =
      (pkgs.home-assistant.override {
        extraPackages = pythonPackages:
          with pythonPackages; [
            aiounifi # ubiquity router
            aiowebostv # lg webOS tv
            psycopg2 # postgres
            pyatv # apple tv
            pyicloud # apple icloud
            python-miio # roborock
            securetar # backup
          ];
      })
      .overrideAttrs (oldAttrs: {
        doInstallCheck = false;
      });
  in {
    inherit package;
    enable = true;
    extraComponents = [
      "met"
      "radio_browser"
    ];
    config = {
      # Includes dependencies for a basic setup
      # https://www.home-assistant.io/integrations/default_config/
      default_config = {};
      recorder.db_url = "postgresql://@/hass";
    };
  };

  services.postgresql = {
    enable = true;
    ensureDatabases = ["hass"];
    ensureUsers = [
      {
        name = "hass";
        ensureDBOwnership = true;
      }
    ];
  };
}
