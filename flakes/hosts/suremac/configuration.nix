{
  config,
  pkgs,
  inputs,
  lib,
  overlays,
  sshKeys,
  ...
}: let
  ctxPackage = inputs.ctx.packages.${pkgs.stdenv.hostPlatform.system}.ctx;
  rdnyPackage = inputs.rdny.packages.${pkgs.stdenv.hostPlatform.system}.rdny;
  surePeoplePackage = pkgs.writeShellApplication {
    name = "sure-people";
    runtimeInputs = [pkgs.notion-cli];
    text = ''
      exec ${pkgs.python3Minimal}/bin/python3 ${./sure-people.py} "$@"
    '';
  };
  slackMcpVersion = "1.3.0";
  slackMcpRelease = pkgs.fetchurl {
    url = "https://github.com/korotovsky/slack-mcp-server/releases/download/v${slackMcpVersion}/slack-mcp-server-darwin-arm64";
    hash = "sha256-6DmqXC4oJTQ47XBN2GKqSvt1cR1ogIDORHo7EWeFUxI=";
  };
  slackMcpServer = pkgs.runCommand "slack-mcp-server-${slackMcpVersion}" {} ''
    install -Dm755 ${slackMcpRelease} "$out/bin/slack-mcp-server"
  '';
  opencodeSlackMcp = pkgs.writeShellApplication {
    name = "opencode-slack-mcp";
    text = ''
      set +x
      # Use the login Keychain and confine the token to this server's environment.
      unset "''${!SLACK_MCP_@}"
      if ! keychain=$(/usr/bin/security login-keychain); then
        echo "Could not locate the macOS login Keychain." >&2
        exit 1
      fi
      keychain=''${keychain#*\"}
      keychain=''${keychain%\"}
      if ! token=$(/usr/bin/security find-generic-password -a "$(/usr/bin/id -un)" \
        -s org.dotfiles.opencode.slack-mcp -w "$keychain" 2>/dev/null); then
        echo "Add the Stela Slack user token to the login Keychain as org.dotfiles.opencode.slack-mcp." >&2
        exit 1
      fi
      if [[ ! "$token" =~ ^(xoxe\.)?xoxp-[A-Za-z0-9-]+$ ]]; then
        echo "The Keychain item must contain a Slack user access token." >&2
        exit 1
      fi
      export SLACK_MCP_XOXP_TOKEN="$token"
      export SLACK_MCP_LOG_LEVEL=error
      # A name lookup can force a refresh even with --no-cache.
      export SLACK_MCP_CHANNELS_CACHE=${slackMcpServer}/channels.json
      export SLACK_MCP_USERS_CACHE=${slackMcpServer}/users.json
      cd ${slackMcpServer}
      exec ${slackMcpServer}/bin/slack-mcp-server --transport stdio --no-cache \
        --enabled-tools conversations_search_messages,conversations_history,conversations_replies
    '';
  };
  explabsBaseUrl = "https://api.experientiallabs.ai/v1";
  explabsSubagentModels = {
    deepseek-flash = "deepseek-v4.1-flash-uncensored";
    glm = "glm-5.3-uncensored";
    glm-flash = "glm-5.3-flash-uncensored";
  };
  explabsVariants = map (effort: {
    id = effort;
    body.reasoning_effort = effort;
  });
  opencodeCliPreferences = {
    "$schema" = "https://opencode.ai/v2/cli.json";
    theme.name = "rosepine";
    diffs.wrap = "word";
    session = {
      sidebar = "auto";
      scrollbar = false;
      thinking = "hide";
    };
    animations = true;
    attention = {
      enabled = true;
      notifications = true;
      sound = false;
    };
  };
  opencodeReferences = {
    sure-workspace = {
      path = "~/sureapp";
      description = "Index of canonical Sure company repositories; inspect the relevant direct child and ignore the ws task-workspace directory";
    };
    personal-projects = {
      path = "~/projects";
      description = "Index of canonical personal and OSS project checkouts; inspect the relevant direct child and ignore the ws task-workspace directory";
    };
    oss-contrib = {
      path = "~/contrib";
      description = "Index of canonical third-party OSS checkouts used for upstream inspection and contributions";
    };
    surecraft-core = {
      path = "~/sureapp/surecraft-core";
      description = "Use for the core Surecraft domain and platform implementation";
    };
    product-configuration = {
      path = "~/sureapp/product-configuration";
      description = "Use for product definitions, configuration schemas, and product behavior";
    };
    rating-calculator = {
      path = "~/sureapp/rating-calculator";
      description = "Use for rating calculation behavior and its service implementation";
    };
    orchestrasure = {
      path = "~/sureapp/orchestrasure";
      description = "Use for workflow orchestration and cross-service execution behavior";
    };
    surecraft-apps = {
      path = "~/sureapp/surecraft-apps";
      description = "Use for Surecraft application and frontend implementations";
    };
    surecraft-api-docs = {
      path = "~/sureapp/surecraft-api-docs";
      description = "Use for published Surecraft API contracts and integration documentation";
    };
    surecraft-e2e-tests = {
      path = "~/sureapp/surecraft-e2e-tests";
      description = "Use for cross-system end-to-end scenarios and expected product behavior";
    };
  };
  expectedOpencodeReferenceAliases = [
    "orchestrasure"
    "oss-contrib"
    "personal-projects"
    "product-configuration"
    "rating-calculator"
    "sure-workspace"
    "surecraft-api-docs"
    "surecraft-apps"
    "surecraft-core"
    "surecraft-e2e-tests"
  ];
  rdnyHeliumPackage = pkgs.writeShellApplication {
    name = "rdny-helium";
    runtimeInputs = [pkgs.coreutils pkgs.curl rdnyPackage];
    text = ''
      set -euo pipefail

      state_dir="''${XDG_STATE_HOME:-$HOME/.local/state}/rdny/visible-helium"
      profile_dir="''${XDG_DATA_HOME:-$HOME/.local/share}/rdny/visible-helium-profile"
      endpoint="http://127.0.0.1:9333/json/version"

      mkdir -p "$state_dir" "$profile_dir"

      if ! rdny --state-dir "$state_dir" status >/dev/null 2>&1; then
        if ! curl --fail --silent --show-error "$endpoint" >/dev/null 2>&1; then
          /usr/bin/open -na Helium --args \
            --remote-debugging-address=127.0.0.1 \
            --remote-debugging-port=9333 \
            --user-data-dir="$profile_dir"

          for _ in $(seq 1 100); do
            if curl --fail --silent "$endpoint" >/dev/null 2>&1; then
              break
            fi
            sleep 0.1
          done
        fi

        if ! curl --fail --silent --show-error "$endpoint" >/dev/null; then
          printf 'Helium did not expose its DevTools endpoint at 127.0.0.1:9333\n' >&2
          exit 1
        fi

        rdny --state-dir "$state_dir" connect helium
      fi

      if [[ $# -eq 0 ]]; then
        exec rdny --state-dir "$state_dir" status
      fi
      exec rdny --state-dir "$state_dir" "$@"
    '';
  };
  # The nixpkgs Darwin WezTerm build embeds the absolute clang-wrapper path in
  # OpenSSL compiler metadata inside the app binaries. That single non-runtime
  # string keeps the full clang/LLVM/Apple SDK closure alive in the user profile,
  # so copy the cached package and scrub only that build-time reference.
  weztermPackage =
    pkgs.runCommand "${pkgs.wezterm.name}-without-compiler-references" {
      inherit (pkgs.wezterm) meta passthru;
      nativeBuildInputs = [pkgs.removeReferencesTo];
    } ''
      mkdir -p "$out"
      cp -R --no-preserve=ownership ${pkgs.wezterm}/. "$out"
      chmod -R u+w "$out"

      for bin in \
        "$out/Applications/WezTerm.app/Contents/MacOS/wezterm" \
        "$out/Applications/WezTerm.app/Contents/MacOS/wezterm-gui" \
        "$out/Applications/WezTerm.app/Contents/MacOS/wezterm-mux-server"; do
        remove-references-to -t ${pkgs.stdenv.cc} "$bin"
      done
    '';
  appTrampolinePackage = pkgs.writeShellApplication {
    name = "dotfiles-mac-app-trampolines";
    runtimeInputs = [pkgs.coreutils];
    text = ''
      set -euo pipefail

      usage() {
        printf 'usage: %s sync-trampolines SOURCE_DIR TARGET_DIR\n' "$0" >&2
      }

      if [[ "''${1:-}" != sync-trampolines || $# -ne 3 ]]; then
        usage
        exit 2
      fi

      source_dir="$2"
      target_dir="$3"
      mkdir -p "$target_dir"

      shopt -s nullglob
      for source_app in "$source_dir"/*.app; do
        app_name="$(basename "$source_app")"
        bundle_name="''${app_name%.app}"
        target_app="$target_dir/$app_name"
        executable="$target_app/Contents/MacOS/open-source-app"

        rm -rf "$target_app"
        mkdir -p "$target_app/Contents/MacOS"

        cat >"$target_app/Contents/Info.plist" <<PLIST
      <?xml version="1.0" encoding="UTF-8"?>
      <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
      <plist version="1.0">
      <dict>
        <key>CFBundleExecutable</key>
        <string>open-source-app</string>
        <key>CFBundleIdentifier</key>
        <string>com.thesogu.dotfiles.trampoline.$bundle_name</string>
        <key>CFBundleName</key>
        <string>$bundle_name</string>
        <key>CFBundlePackageType</key>
        <string>APPL</string>
      </dict>
      </plist>
      PLIST

        cat >"$executable" <<SCRIPT
      #!/bin/sh
      exec /usr/bin/open "$source_app" --args "\$@"
      SCRIPT
        chmod +x "$executable"
      done
    '';
  };
in {
  imports = [
    inputs.darwin-modules.darwinModules.colemak-dh
    inputs.darwin-modules.darwinModules.custom-sshd
    ./self-update.nix
    ./maintenance-attestor.nix
  ];

  assertions = [
    {
      assertion = builtins.attrNames opencodeReferences == expectedOpencodeReferenceAliases;
      message = "suremac's curated OpenCode reference set should contain three indexes and seven focused Surecraft repositories";
    }
    {
      assertion = lib.all (reference: reference.description != "") (builtins.attrValues opencodeReferences);
      message = "suremac OpenCode references must advertise when they are relevant";
    }
    {
      assertion = lib.all (reference: !(lib.hasSuffix "/ws" reference.path)) (builtins.attrValues opencodeReferences);
      message = "suremac OpenCode references must point at canonical checkouts, not managed task workspaces";
    }
  ];

  age.identityPaths = ["/Users/chris/.ssh/id_ed25519" "/Users/chris/.ssh/id_rsa"];

  dotfiles.colemakDh.enable = true;
  dotfiles.customSshd.enable = true;

  age.secrets = {
    openrouter-api-key = {
      file = ../../../secrets/openrouter-api-key-work.age;
      owner = "chris";
      mode = "0400";
    };

    gpg-private-key = {
      file = ../../../secrets/gpg-private-key.age;
      owner = "chris";
      mode = "0400";
    };

    gpg-key-id = {
      file = ../../../secrets/gpg-key-id.age;
      owner = "chris";
      mode = "0400";
    };

    granola-token = {
      file = ../../../secrets/granola-token.age;
      owner = "chris";
      mode = "0400";
    };

    explabs-admin-api-key = {
      file = ../../../secrets/explabs-admin-api-key.age;
      owner = "root";
      mode = "0400";
    };

    explabs-inference-api-key = {
      file = ../../../secrets/explabs-inference-api-key.age;
      owner = "chris";
      mode = "0400";
    };

    opencode-sure-stack-context = {
      file = ../../../secrets/opencode-sure-stack-context.age;
      owner = "chris";
      mode = "0400";
    };

    # kubectl reads this decrypted path directly via KUBECONFIG (see aws.nix).
    suremac-kubeconfig-eks = {
      file = ../../../secrets/suremac-kubeconfig-eks.age;
      owner = "chris";
      mode = "0400";
    };
  };

  nixpkgs.config.allowUnfree = true;
  launchd.user.envVariables.T3CODE_DISABLE_AUTO_UPDATE = "1";

  environment.systemPackages = with pkgs; [
    gitMinimal
    nh
    neovim
    nix-output-monitor
    notion-cli
    which
  ];

  nixpkgs.config.allowUnsupportedSystem = true;
  nixpkgs.overlays = lib.attrValues overlays;
  system.activationScripts.postActivation.text = lib.mkAfter ''
    ${appTrampolinePackage}/bin/dotfiles-mac-app-trampolines sync-trampolines "/Applications/Nix Apps" "/Applications/Nix Trampolines"
  '';
  nix = {
    enable = false; # must be false with determinate nix trying that out :shrug:
    package = pkgs.nixVersions.stable;
    /*
    With Determinate Nix on macOS, nix-daemon ignores these client-provided
    settings. Configure substituters/keys via Determinate Nix instead using:
      nixpkgs/scripts/setup-darwin-determinate-nix.sh

    If not using Determinate Nix, uncomment the following and set nix.enable = true
    so nix-darwin manages /etc/nix/nix.conf.

    settings.substituters = [
      "https://cache.nixos.org/"
      "https://nix-community.cachix.org"
      "https://averagechris-dotfiles.cachix.org"
      "https://devenv.cachix.org"
    ];
    settings.trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "averagechris-dotfiles.cachix.org-1:VwJkl5dG1+xGDY5x884mH/kVwwpgwBAdBKIF3BZiia4="
      "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
    ];
    settings.trusted-users = ["@wheel" "chris"];
    */
    extraOptions = ''experimental-features = nix-command flakes'';
    gc.automatic = false;
    settings.require-sigs = true;
    settings.extra-nix-path = "nixpkgs=flake:nixpkgs";
  };

  networking = let
    n = "suremac";
  in {
    computerName = n;
    hostName = n;
    localHostName = n;
    applicationFirewall = {
      enable = true;
      allowSigned = true;
      allowSignedApp = true;
      enableStealthMode = true;
    };
  };

  programs = {
    nix-index.enable = true;
    zsh.enable = true;
  };

  system = {
    defaults.NSGlobalDomain = {
      AppleEnableSwipeNavigateWithScrolls = true;
      AppleFontSmoothing = 2;
      AppleInterfaceStyle = null; # could be "Dark" for all the time dark mode
      AppleInterfaceStyleSwitchesAutomatically = true;
      AppleKeyboardUIMode = 3;
      AppleMeasurementUnits = "Inches";
      AppleMetricUnits = 0;
      ApplePressAndHoldEnabled = true;
      AppleShowAllExtensions = true;
      AppleShowAllFiles = false;
      AppleShowScrollBars = "Automatic";
      AppleTemperatureUnit = "Fahrenheit";
      InitialKeyRepeat = 10;
      KeyRepeat = 3;
      NSAutomaticCapitalizationEnabled = false;
      NSAutomaticDashSubstitutionEnabled = false;
      NSAutomaticPeriodSubstitutionEnabled = false;
      NSAutomaticQuoteSubstitutionEnabled = false;
      NSAutomaticSpellingCorrectionEnabled = false;
      NSAutomaticWindowAnimationsEnabled = true;
      NSDisableAutomaticTermination = false;
      NSDocumentSaveNewDocumentsToCloud = false;
      NSNavPanelExpandedStateForSaveMode = true;
      NSNavPanelExpandedStateForSaveMode2 = true;
      NSScrollAnimationEnabled = true;
      NSTextShowsControlCharacters = false;
      NSUseAnimatedFocusRing = true;
      NSWindowResizeTime = 0.05;
      _HIHideMenuBar = false;
      "com.apple.keyboard.fnState" = false;
      "com.apple.mouse.tapBehavior" = 1; # tap to click
      "com.apple.sound.beep.feedback" = 0;
      "com.apple.sound.beep.volume" = 0.472367; # 25%
      "com.apple.swipescrolldirection" = true; # natural scroll direction
      "com.apple.trackpad.enableSecondaryClick" = true;
      "com.apple.trackpad.scaling" = 1.0;
      "com.apple.trackpad.trackpadCornerClickBehavior" = null;
    };
    defaults.SoftwareUpdate.AutomaticallyInstallMacOSUpdates = false;
    defaults.dock = {
      enable-spring-load-actions-on-all-items = false;
      autohide = true;
      autohide-delay = 0.15;
      autohide-time-modifier = 0.5;
      dashboard-in-overlay = false;
      expose-animation-duration = 0.75;
      expose-group-apps = true;
      launchanim = false;
      mineffect = "genie";
      minimize-to-application = true;
      mouse-over-hilite-stack = true;
      mru-spaces = false;
      orientation = "left";
      show-process-indicators = true;
      show-recents = false;
      showhidden = false;
      static-only = false;
      tilesize = 48;
      wvous-bl-corner = 1; # disable hot corners
      wvous-br-corner = 1; # disable hot corners
      wvous-tl-corner = 1; # disable hot corners
      wvous-tr-corner = 1; # disable hot corners
    };
    defaults.finder = {
      AppleShowAllExtensions = true;
      AppleShowAllFiles = false;
      CreateDesktop = false;
      QuitMenuItem = true;
      ShowPathbar = true;
      ShowStatusBar = true;
      _FXShowPosixPathInTitle = true;
    };
    defaults.loginwindow = {
      DisableConsoleAccess = true;
      GuestEnabled = false;
      PowerOffDisabledWhileLoggedIn = false;
      RestartDisabled = false;
      RestartDisabledWhileLoggedIn = false;
      SHOWFULLNAME = false;
      ShutDownDisabled = false;
      ShutDownDisabledWhileLoggedIn = false;
      SleepDisabled = false;
      autoLoginUser = null;
    };
    defaults.screencapture = {
      disable-shadow = true;
      location = "~/screenshots/";
      type = "jpg";
    };
    defaults.spaces = {
      spans-displays = false;
    };
    defaults.CustomSystemPreferences."/Library/Preferences/com.apple.timezone.auto" = {
      Active = true;
    };
    defaults.CustomUserPreferences."com.apple.symbolichotkeys" = {
      AppleSymbolicHotKeys = {
        # Mission Control: move left/right a Space. Keep these enabled so
        # keyboard-synthesizing tools like Logi Options can use stable arrow
        # shortcuts instead of layout-sensitive letter shortcuts.
        "79" = {
          enabled = true;
          value = {
            type = "standard";
            parameters = [65535 123 262144]; # Control + Left Arrow
          };
        };
        "81" = {
          enabled = true;
          value = {
            type = "standard";
            parameters = [65535 124 262144]; # Control + Right Arrow
          };
        };
      };
    };
    defaults.trackpad = {
      ActuationStrength = 1;
      Clicking = true;
      Dragging = false;
      FirstClickThreshold = 1;
      SecondClickThreshold = 1;
      TrackpadRightClick = true;
      TrackpadThreeFingerDrag = true;
    };
    keyboard = {
      enableKeyMapping = true;
      remapCapsLockToControl = false;
      remapCapsLockToEscape = true;
      swapLeftCommandAndLeftAlt = false;
    };
    primaryUser = "chris";
    stateVersion = 4;
  };

  users.groups.wheel.members = ["chris"];
  users.users.chris = {
    name = "chris";
    home = "/Users/chris";
    openssh.authorizedKeys.keys = [
      sshKeys.chris.thelio
      sshKeys.system.tater
    ];
  };

  services.openssh.enable = true;

  programs.ssh.extraConfig = ''
    Host taro-lan taro.local
      HostName taro.local
      User chris
      Port 2222
      IdentityFile ~/.ssh/id_ed25519
      IdentitiesOnly yes
      IgnoreUnknown UseKeychain
      UseKeychain yes
      AddKeysToAgent yes
  '';

  home-manager.users.chris = hmArgs @ {pkgs, ...}: let
    tools = builtins.sort (a: b: a.name < b.name) (
      builtins.filter (tool: !(builtins.elem tool.name ["gander" "ctx" "showboat"]))
      hmArgs.config.dotfiles.opencode.agentTools
    );
    toolNote = tool:
      "- `${tool.name}`" + lib.optionalString (tool.description != null) ": ${tool.description}";
    cliInstructions = ''
      ## Installed CLI tools on suremac

      ${lib.concatMapStringsSep "\n" toolNote tools}

      Project dev shells may provide additional tools.
    '';
  in {
    home.stateVersion = "26.05";
    home.packages = with pkgs; [
      kubernetes-helm
      rdnyHeliumPackage
    ];
    imports = [
      inputs.hm-modules.homeManagerModules.default
      inputs.hm-modules.homeManagerModules.t3code
      ./aws.nix
    ];

    dotfiles.t3code.openrouterApiKeyFile = config.age.secrets.openrouter-api-key.path;
    programs.t3code.userSettings = {
      # The mutable settings merge preserves omitted fields. Clear the
      # external URL so T3 launches the wrapped OpenCode binary, while keeping
      # the server password in T3's separate secret store for rollback.
      providerInstances.opencode.config = {
        serverUrl = "";
      };
      providerInstances.claudeAgent = {
        driver = "claudeAgent";
        enabled = true;
        config = {
          enabled = true;
          binaryPath = lib.getExe hmArgs.config.programs.claude-code.finalPackage;
        };
      };
      defaultThreadEnvMode = "worktree";
      idleCompaction = "beforeCacheExpires";
      compactIdleThreads = true;
    };
    targets.darwin.copyApps.enableChecks = false;
    home.activation.trampolineApps = inputs.home-manager.lib.hm.dag.entryAfter ["writeBoundary"] ''
      fromDir="$HOME/Applications/Home Manager Apps"
      toDir="$HOME/Applications/Home Manager Trampolines"
      ${appTrampolinePackage}/bin/dotfiles-mac-app-trampolines sync-trampolines "$fromDir" "$toDir"
    '';
    dotfiles.shell = {
      enable = true;
      shell_scripts.enable = false;
      pipx.enable = false;
      gpg.enable = true;
    };
    dotfiles.gui.enable = true;
    dotfiles.wezterm.enable = true;
    programs.wezterm.package = weztermPackage;
    dotfiles.macosHotkeys.enable = false;
    dotfiles.gander.enable = true;
    dotfiles.devCache = {
      enable = true;
      sccache.cacheSize = "100G";
      cleanup = {
        # This laptop churns through Nix/Cargo/Docker artifacts quickly while
        # agents work in parallel. Cleanup is due every six hours, but a cheap
        # five-minute gate waits for CPU headroom and no conflicting dev tools.
        intervalSeconds = 21600;
        retryIntervalSeconds = 300;
        lowDisk = {
          enable = true;
          checkIntervalSeconds = 900;
          minFreeGiB = 10;
          dockerBuilderMaxUsedSpace = "10GB";
        };
      };
      nixGc.olderThanDays = 3;
      baySweep = {
        enable = true;
        idle = "14d";
        pressureIdle = "3d";
      };
      # --recursive picks up nested checkouts too, including managed jj
      # workspaces under ~/projects/ws/<repo>/* and ~/sureapp/ws/<repo>/*.
      cargoSweep = {
        staleDays = 3;
        roots = [
          "/Users/chris/projects"
          "/Users/chris/sureapp"
        ];
      };
      docker = {
        retention = "336h";
        builderMaxUsedSpace = "30GB";
        pruneVolumes = true;
      };
    };
    dotfiles.gui.terminal = {
      package = lib.mkDefault weztermPackage;
      args = lib.mkDefault [];
      binPath = lib.mkDefault "${weztermPackage}/bin/wezterm";
    };
    programs.git.settings = {
      user.name = "Chris Cummings";
      user.email = "chris.cummings@sureapp.com";
    };
    programs.git.signing.signByDefault = true;
    dotfiles.jujutsu.workspaces.projectGroups = [
      {
        path = "~/projects";
        githubOwners = ["averagechris"];
      }
      {
        path = "~/sureapp";
        githubOwners = ["sureapp"];
      }
      {
        path = "~/contrib";
        githubOwners = ["*"];
      }
    ];
    dotfiles.jujutsu.prWorkflow.enable = true;
    programs.jujutsu.settings.scope = [
      {
        paths = ["~/sureapp/**"];
        user = {
          name = "Chris Cummings";
          email = "chris.cummings@sureapp.com";
        };
      }
    ];
    dotfiles.codex = {
      enable = true;
      extraInstructions = cliInstructions;
      settings = {
        model = "gpt-6.2-sol";
        model_reasoning_effort = "medium";
        mcp_servers.sentry = {
          url = "https://mcp.sentry.dev/mcp";
          enabled = true;
        };
        mcp_servers.whimsical = {
          url = "https://mcp.whimsical.com/mcp";
          enabled = true;
        };
      };
    };
    programs.claude-code = {
      enable = true;
      mutableSettings = true;
      settings = {
        model = "claude-opus-5-5";
        modelSettings.claude-opus-5-5.effortLevel = "high";
      };
      context = lib.concatStringsSep "\n" [
        (builtins.readFile "${inputs.hm-modules}/modules/agent-guidance.md")
        ''
          ## Model selection

          Use Opus 5.5 at high effort by default. Honor explicit model and effort requests. State when a requested model is unavailable and which model ran instead.
        ''
        (builtins.readFile "${inputs.hm-modules}/modules/agent-environment.md")
        cliInstructions
      ];
    };
    # Reference only. Adoption requires a separate request after review and merge.
    xdg.configFile."grem/PREFERENCES.md".source = ./grem/PREFERENCES.md;
    programs.opencode.enable = true;
    dotfiles.opencode.explabsSubagentModels = explabsSubagentModels;
    programs.opencode.settings.references = opencodeReferences;
    programs.opencode.settings.mcp.servers.slack = {
      type = "local";
      command = [(lib.getExe opencodeSlackMcp)];
    };
    # Use Experiential Labs mainly for ablated models. Select it explicitly.
    # Use Codex directly or OpenRouter for routine work.
    programs.opencode.settings.providers.explabs = {
      name = "Experiential Labs";
      package = "@opencode/ai/providers/openai-compatible";
      settings.baseURL = explabsBaseUrl;
      models = {
        "deepseek-v4.1-flash-uncensored" = {
          name = "deepseek-v4.1-flash-uncensored";
          capabilities.input = ["text"];
          variants = explabsVariants ["none" "low" "high" "max"];
          limit = {
            context = 1048576;
            input = 655360;
            output = 393216;
          };
          cost = {
            input = 0.225;
            output = 0.9;
          };
        };
        "glm-5.3-flash-uncensored" = {
          name = "glm-5.3-flash-uncensored";
          capabilities.input = ["text"];
          variants = explabsVariants ["low" "high" "max"];
          limit = {
            context = 1048576;
            input = 917504;
            output = 131072;
          };
          cost = {
            input = 0.15;
            output = 0.5;
          };
        };
        "glm-5.3-uncensored" = {
          name = "glm-5.3-uncensored";
          capabilities.input = ["text"];
          variants = explabsVariants ["low" "high"];
          limit = {
            context = 1048576;
            input = 917504;
            output = 131072;
          };
          cost = {
            input = 1.4;
            output = 4.4;
          };
        };
        # Standard models for manual selection.
        "deepseek-v4.1-flash" = {
          name = "deepseek-v4.1-flash";
          limit = {
            context = 1048576;
            input = 655360;
            output = 393216;
          };
          cost = {
            input = 0.3;
            output = 1.2;
          };
        };
        "qwen3.8-27b" = {
          name = "qwen3.8-27b";
          limit = {
            context = 1000000;
            input = 868928;
            output = 131072;
          };
          cost = {
            input = 0.32;
            output = 2.4;
          };
        };
      };
    };
    # Inject the token at request time so it stays out of OpenCode's config API.
    xdg.configFile."opencode/plugins/explabs-auth.js".text = ''
      import { readFile } from "node:fs/promises"

      export default {
        id: "explabs-auth",
        async setup(ctx) {
          await ctx.session.hook("http.request", async ({ request }) => {
            if (request.url !== ${builtins.toJSON "${explabsBaseUrl}/chat/completions"}) {
              throw new Error("Unexpected Experiential Labs inference URL")
            }
            const key = (await readFile(${builtins.toJSON config.age.secrets.explabs-inference-api-key.path}, "utf8")).trim()
            if (!key) throw new Error("The Experiential Labs inference key is empty")
            request.headers.set("authorization", "Bearer " + key)
          }, { providerID: "explabs" })
        },
      }
    '';
    # The pinned Home Manager module only manages the obsolete V1 tui.json.
    # cli.json remains client-owned so settings changed in the TUI survive;
    # activation only enforces this host's selected keys via a recursive merge.
    home.activation.merge-opencode-cli-preferences = inputs.home-manager.lib.hm.dag.entryAfter ["writeBoundary"] ''
      config_dir="${hmArgs.config.xdg.configHome}/opencode"
      cli_config="$config_dir/cli.json"
      ${pkgs.coreutils}/bin/mkdir -p "$config_dir"
      existing='{}'
      if [[ -e "$cli_config" ]]; then
        existing="$(${pkgs.coreutils}/bin/cat "$cli_config")"
      fi
      tmp="$(${pkgs.coreutils}/bin/mktemp "$config_dir/.cli.json.XXXXXX")"
      if ! ${pkgs.jq}/bin/jq -n -S \
        --argjson existing "$existing" \
        --argjson managed '${builtins.toJSON opencodeCliPreferences}' \
        '$existing * $managed' > "$tmp"; then
        ${pkgs.coreutils}/bin/rm -f "$tmp"
        exit 1
      fi
      ${pkgs.coreutils}/bin/chmod 0600 "$tmp"
      ${pkgs.coreutils}/bin/mv -f "$tmp" "$cli_config"
    '';
    dotfiles.opencode.sessionCleanup.enable = true;
    programs.opencode.skills.granola-meeting-context = builtins.readFile ../../hm-modules/modules/opencode/skills/granola-meeting-context/SKILL.md;
    programs.opencode.skills.live-meeting-feedback = builtins.readFile ../../hm-modules/modules/opencode/skills/live-meeting-feedback/SKILL.md;
    programs.opencode.skills.pup-cli = builtins.readFile ../../hm-modules/modules/opencode/skills/pup-cli/SKILL.md;
    programs.opencode.skills.sentry-cli = builtins.readFile ../../hm-modules/modules/opencode/skills/sentry-cli/SKILL.md;
    programs.opencode.skills.suremac-jj-pr = builtins.readFile ../../hm-modules/modules/opencode/skills/suremac-jj-pr/SKILL.md;
    home.activation.cleanup-opencode-pup-stack-hints = inputs.home-manager.lib.hm.dag.entryBefore ["checkFilesChanged"] ''
      skill="$HOME/.config/opencode/skills/pup-cli/SKILL.md"
      backup="$skill.hm.bak"

      # Older generations appended the private stack appendix directly to the
      # Home Manager-managed pup-cli skill. Remove that generated local copy and
      # its stale backup before checkFilesChanged so Home Manager can relink the
      # now-public-only pup-cli skill without backup collisions.
      if [[ -f "$skill" ]] && ${pkgs.gnugrep}/bin/grep -q '^## Sure stack hints$' "$skill"; then
        ${pkgs.coreutils}/bin/rm -f "$skill"
      fi
      ${pkgs.coreutils}/bin/rm -f "$backup"
    '';
    home.activation.install-opencode-sure-stack-context = inputs.home-manager.lib.hm.dag.entryAfter ["linkGeneration"] ''
      skill="$HOME/.config/opencode/skills/sure-stack-context/SKILL.md"
      publicSkill="${../../hm-modules/modules/opencode/skills/sure-stack-context/SKILL.md}"
      secret="${config.age.secrets.opencode-sure-stack-context.path}"

      if [[ -r "$publicSkill" && -r "$secret" ]]; then
        tmp="$(${pkgs.coreutils}/bin/mktemp)"
        ${pkgs.coreutils}/bin/cp "$publicSkill" "$tmp"
        ${pkgs.coreutils}/bin/chmod u+w "$tmp"
        ${pkgs.coreutils}/bin/printf '\n' >> "$tmp"
        ${pkgs.coreutils}/bin/cat "$secret" >> "$tmp"
        ${pkgs.coreutils}/bin/mkdir -p "$(${pkgs.coreutils}/bin/dirname "$skill")"
        ${pkgs.coreutils}/bin/rm -f "$skill"
        ${pkgs.coreutils}/bin/install -m 0600 "$tmp" "$skill"
        ${pkgs.coreutils}/bin/rm -f "$tmp"
      fi
    '';
    programs.pi = {
      enable = true;
      openrouterApiKeyFile = config.age.secrets.openrouter-api-key.path;
    };
    dotfiles.ctx = {
      enable = true;
      package = ctxPackage;
      index.enable = true;
    };
    dotfiles.granola = {
      enable = true;
      tokenFile = config.age.secrets.granola-token.path;
      sync.enable = true;
    };
    dotfiles.sideshow = {
      enable = true;
      tools = {
        ffmpeg.enable = true;
        aws = {
          enable = true;
          package = pkgs.awscli2;
        };
      };
    };
    dotfiles.rdny = {
      enable = true;
      package = rdnyPackage;
      binaries = {
        chrome = {
          enable = true;
          path = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
        };
        ffmpeg.enable = true;
      };
      connect.targets.helium = "127.0.0.1:9333";
    };
    dotfiles.agentSkills.rdny-browser.extraText = ''
      ## suremac browser choice

      Use ordinary `rdny` commands for browser automation unless the user
      explicitly asks to see the browser, control a graphical browser, or use
      visible Helium. `rdny start` uses a task-owned, isolated Google Chrome
      profile and is headless unless `--show` is passed; do not pass `--show`
      for normal automation.

      For an explicit visible-browser request, use `rdny-helium` in place of
      `rdny` for every command, for example:

      ```bash
      rdny-helium pages
      rdny-helium open https://example.com
      rdny-helium click 'button'
      ```

      `rdny-helium` reconnects to the dedicated graphical Helium session when
      it is already available. Otherwise it starts visible Helium with a
      loopback CDP endpoint and a persistent profile separate from the user's
      ordinary Helium profile, then connects. Do not terminate or replace an
      ordinary Helium process to make it controllable.
    '';
    dotfiles.opencode.agentSupportPackages = [];
    dotfiles.agentSkills.memo.source = inputs.memo + "/skills/memo";
    dotfiles.opencode.agentTools = with pkgs; [
      {
        package = kubernetes-helm;
        name = "helm";
        description = "inspect and manage Kubernetes chart releases";
      }
      {
        package = docker;
        name = "docker";
        description = "inspect containers, images, logs, and local builds";
      }
      {
        package = nh;
        name = "nh";
        description = "build and activate NixOS, Darwin, and Home Manager configurations";
      }
      {
        package = nix-output-monitor;
        name = "nom";
        description = "monitor Nix build progress and logs";
      }
      {
        package = inputs.memo.packages.${pkgs.stdenv.hostPlatform.system}.memo;
        name = "memo";
        description = "store and retrieve lasting decisions and workflow context";
      }
      {
        package = awscli2;
        name = "aws";
        description = "query and manage AWS services and infrastructure";
      }
      {
        package = ctxPackage;
        name = "ctx";
        description = "agent history search CLI";
      }
      {
        package = kubectl;
        name = "kubectl";
        description = "inspect clusters, workloads, events, and logs";
      }
      {
        package = pkgs.pup;
        name = "pup";
        description = "search Datadog logs, traces, metrics, and monitors";
      }
      {
        package = pkgs.sentry;
        name = "sentry";
        description = "investigate Sentry issues, events, and traces";
      }
      {
        package = notion-cli;
        name = "ntn";
        description = "work with Notion pages, files, APIs, and workers";
      }
      {
        package = surePeoplePackage;
        name = "sure-people";
        description = ''Resolve Sure teammates named in prose with `sure-people "<name>"` for GitHub mentions and PR reviewers. Use `sure-people --slack "<name>"` for a Slack mention or `--slack-handle` for the stored @handle. Use `${hmArgs.config.home.profileDirectory}/bin/sure-people` if off PATH. On ambiguity, check the active PR or conversation for evidence that identifies one candidate, then rerun with their full name. Ask if it remains unclear. Refresh manually with `sure-people --refresh`.'';
      }
      {
        package = gh;
        name = "gh";
        description = "inspect and manage GitHub issues, pull requests, and CI";
      }
      {
        package = pkgs.showboat;
        name = "showboat";
        description = "work documentation CLI";
      }
      {
        package = inputs.linear-cli.packages.${pkgs.stdenv.hostPlatform.system}.linear;
        name = "linear";
        description = "search and manage Linear issues, projects, and cycles";
      }
      {
        package = inputs.granola-cli.packages.${pkgs.stdenv.hostPlatform.system}.default;
        name = "granola";
        description = "search and read Granola meeting notes";
      }
    ];

    programs.firefox.enable = false;
    programs.nitter-link = {
      enable = true;
      chromiumBrowsers.helium = {
        enable = true;
        extensionPackage = inputs.nitter-link.packages.${pkgs.stdenv.hostPlatform.system}.chrome-extension;
        stablePath = "/Users/chris/.config/net.imput.helium/nitter-link";
      };
    };
    programs.kitty.enable = false;
    programs.zoom.enable = false;
    programs.darktable.enable = false;
    programs.signal.enable = false;
    programs.waybar.enable = false;

    dotfiles.linearCli = {
      enable = true;
      package = inputs.linear-cli.packages.${pkgs.stdenv.hostPlatform.system}.linear;
      cacheRefresh.enable = true;
      hygieneAutomation.enable = true;
    };
    dotfiles.agentSkills.linear-admin.enable = false;
    dotfiles.agentSkills.databricks-cli.enable = false;
  };

  fonts.packages = [pkgs.nerd-fonts.droid-sans-mono];
  programs.gnupg.agent.enable = true;

  # NOTE: nix-darwin only runs its fixed set of activation fragments
  # (preActivation, extraActivation, postActivation, ...); arbitrary names are
  # silently ignored, so this must extend one of them.
  system.activationScripts.extraActivation.text = lib.mkAfter ''
    echo "configuring location-aware time..." >&2
    systemsetup -setusingnetworktime on >/dev/null 2>&1 || true

    # Keep local work running on AC while allowing the display to sleep.
    # nix-darwin power.sleep.computer does not distinguish AC from battery.
    /usr/bin/pmset -c sleep 0
  '';

  homebrew = {
    enable = false;
    casks = [];
    taps = [];
  };

  # Let macOS set the timezone from the current network-derived location instead
  # of pinning this laptop to one coast in the declarative config.
  time.timeZone = null;
}
