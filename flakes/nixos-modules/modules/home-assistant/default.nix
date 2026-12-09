{pkgs, ...}: {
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
    # The host sets `package` to the major version that owns its existing data
    # directory; see docs/tom.md.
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
