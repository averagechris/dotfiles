{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  cfg = config.dotfiles.t3code;
  telemetryEnvironment = {
    T3CODE_TELEMETRY_ENABLED = "false";
    T3CODE_OTEL_SDK_DISABLED = "true";
  };
  telemetryArgs = lib.concatStringsSep " " (lib.mapAttrsToList (name: value: "${name}=${value}") telemetryEnvironment);
  t3code = inputs.t3-code-nix.packages.${pkgs.stdenv.hostPlatform.system}.t3code;
  opencodeProgram =
    if config.programs.opencode.package != null
    then config.programs.opencode.package.meta.mainProgram or "opencode"
    else "opencode";
  opencodeProfileBin = "${config.home.profileDirectory}/bin/${opencodeProgram}";
  opencodeWithOpenrouter = pkgs.writeShellScriptBin "t3code-opencode" ''
    set +x
    if [[ ! -r ${lib.escapeShellArg cfg.openrouterApiKeyFile} ]]; then
      echo "T3 Code OpenCode: OpenRouter key file is unreadable" >&2
      exit 1
    fi
    OPENROUTER_API_KEY="$(${pkgs.coreutils}/bin/cat ${lib.escapeShellArg cfg.openrouterApiKeyFile})"
    if [[ -z "$OPENROUTER_API_KEY" ]]; then
      echo "T3 Code OpenCode: OpenRouter key file is empty" >&2
      exit 1
    fi
    export OPENROUTER_API_KEY
    exec ${lib.escapeShellArg opencodeProfileBin} "$@"
  '';
  hasSpeechCustomWords = cfg.speechCustomWords != [] || cfg.speechCustomWordsFiles != [];
  publicSpeechCustomWordsFile = pkgs.writeText "t3code-speech-custom-words.json" (
    builtins.toJSON (map (entry: {
        inherit (entry) term aliases;
      })
      cfg.speechCustomWords)
  );
  clientSettingsPath = "${config.home.homeDirectory}/.t3/userdata/client-settings.json";
  speechWordType = lib.types.submodule {
    options = {
      term = lib.mkOption {
        type = lib.types.str;
        description = "Canonical spelling (1-50 characters) for T3 Code voice transcription.";
      };
      aliases = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = ''
          Up to 8 mis-transcriptions (1-50 characters each) replaced
          case-insensitively with `term`. Avoid ordinary English words.
        '';
      };
    };
  };
in {
  options.dotfiles.t3code = {
    openrouterApiKeyFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        Runtime path to an OpenRouter API key for OpenCode launched by T3 Code.
        The key is read when the OpenCode process starts and is never embedded in
        Nix store settings or the launcher.
      '';
    };

    speechCustomWords = lib.mkOption {
      type = lib.types.listOf speechWordType;
      default = [];
      description = ''
        Public custom voice dictionary entries merged into T3 Code's
        `~/.t3/userdata/client-settings.json` (`speechCustomWords`). Keep
        work-internal or private terms out of this option and supply them via
        `speechCustomWordsFiles` (for example, backed by agenix) instead.
      '';
    };

    speechCustomWordsFiles = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = ''
        Runtime paths to JSON files containing additional T3 Code
        `speechCustomWords` entries (for example, agenix-decrypted work jargon).
        Each file must be a JSON array of `{"term": "...", "aliases": [...]}`
        objects or bare term strings. Files are read during Home Manager
        activation and never copied into the Nix store.
      '';
    };
  };

  config = {
    assertions = [
      {
        assertion = config.programs.opencode.enable && config.programs.opencode.package != null;
        message = "dotfiles.t3code requires programs.opencode.enable = true with a non-null package so opencode is present in home.profileDirectory.";
      }
      {
        assertion =
          !hasSpeechCustomWords
          || (config.programs.t3code.mutableClientSettings && !(config.programs.t3code.clientSettings ? speechCustomWords));
        message = "dotfiles.t3code.speechCustomWords* requires programs.t3code.mutableClientSettings = true and programs.t3code.clientSettings.speechCustomWords unset.";
      }
    ];

    dotfiles.t3code.speechCustomWords = lib.mkDefault [
      {
        term = "T3 Code";
        aliases = ["t3code"];
      }
      {term = "OpenCode";}
      {term = "OpenRouter";}
      {
        term = "Agenix";
        aliases = ["age nix"];
      }
      {
        term = "Nixpkgs";
        aliases = ["nix pkgs"];
      }
      {
        term = "nix-darwin";
        aliases = ["nix darwin"];
      }
      {term = "Jujutsu";}
      {term = "jj";}
      {
        term = "ZeroClaw";
        aliases = ["zero claw"];
      }
      {term = "rdny";}
      {
        term = "Suremac";
        aliases = ["sure mac"];
      }
      {
        term = "WezTerm";
        aliases = ["wez term"];
      }
      {
        term = "Hyprland";
        aliases = ["hyper land" "hyperland"];
      }
      {
        term = "sccache";
        aliases = ["sc cache"];
      }
      {
        term = "KISS principle";
        aliases = ["kiss principal"];
      }
    ];

    home.activation.t3codeSpeechCustomWords = lib.mkIf hasSpeechCustomWords (
      lib.hm.dag.entryAfter (
        ["writeBoundary"]
        ++ lib.optional (config.programs.t3code.mutableClientSettings && config.programs.t3code.clientSettings != {}) "t3codeClientSettingsActivation"
      ) ''
        (
          args=(
            --target ${lib.escapeShellArg clientSettingsPath}
            --public-file ${lib.escapeShellArg publicSpeechCustomWordsFile}
            ${lib.concatMapStringsSep "\n            " (file: "--secret-file ${lib.escapeShellArg file}") cfg.speechCustomWordsFiles}
            ${lib.optionalString (cfg.speechCustomWordsFiles != []) "--mode 0600"}
          )
          if [[ -v DRY_RUN ]]; then
            args+=(--dry-run)
          fi
          ${pkgs.python3}/bin/python3 ${./t3code-merge-speech-words.py} "''${args[@]}"
        )
      ''
    );

    home.packages = lib.optional (cfg.openrouterApiKeyFile != null) opencodeWithOpenrouter;
    home.sessionVariables = telemetryEnvironment;

    # Finder launches need the flags in each new GUI login session.
    launchd.agents.t3code-telemetry = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
      enable = true;
      config = {
        ProgramArguments =
          ["/bin/launchctl" "setenv"]
          ++ lib.concatLists (lib.mapAttrsToList (name: value: [name value]) telemetryEnvironment);
        RunAtLoad = true;
      };
    };

    programs.t3code = {
      enable = true;
      package = t3code;
      userSettings = {
        defaultModelSelection = lib.mkIf (cfg.openrouterApiKeyFile != null) (lib.mkDefault {
          instanceId = "opencode";
          model = "openrouter/~google/gemini-neon-latest";
          options = [
            {
              id = "variant";
              value = "high";
            }
          ];
        });
        textGenerationModelSelection = lib.mkIf (cfg.openrouterApiKeyFile != null) (lib.mkDefault {
          instanceId = "opencode";
          model = "openrouter/~anthropic/claude-haiku-latest";
          options = [
            {
              id = "variant";
              value = "none";
            }
          ];
        });
        defaultAutoPull = lib.mkDefault true;
        removeAgentCreditsOnMerge = lib.mkDefault true;
        workflowsEnabled = lib.mkDefault true;
        sidebarAutoSettleOnMerge = lib.mkDefault false;
        sidebarAutoSettleAfterDays = lib.mkDefault 3;
        sidebarAutoSettleKeepPullRequests = lib.mkDefault false;
        fastWorktreeCheckout = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin (lib.mkDefault true);
        storageCleanup = lib.mkDefault {
          worktreeKeepWhen = "uncommitted-changes";
          worktreeOnMerge = false;
          worktreeOnDelete = true;
          worktreeUnchanged = true;
          worktreeSettledAfterDays = 3;
          worktreeAfterDays = 14;
          browserArtifactsAfterDays = 14;
          logsAfterDays = 14;
        };
        providerInstances.opencode = {
          driver = "opencode";
          enabled = true;
          config = {
            enabled = true;
            binaryPath =
              if cfg.openrouterApiKeyFile == null
              then opencodeProfileBin
              else "${config.home.profileDirectory}/bin/t3code-opencode";
          };
        };
      };
      clientSettings = {
        threadDetailsItems = {
          usage = lib.mkDefault true;
          context = lib.mkDefault true;
          tasks = lib.mkDefault true;
        };
      };
    };

    # The upstream AppImage keeps its desktop entry outside usr/share, which
    # the Nix package copies. Pass the flags when launched outside a login shell.
    xdg.desktopEntries.t3code = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      name = "T3 Code";
      exec = "${pkgs.coreutils}/bin/env ${telemetryArgs} ${lib.getExe t3code} %U";
      icon = "t3code";
      categories = ["Development"];
      mimeType = ["x-scheme-handler/t3code" "x-scheme-handler/t3code-dev"];
      settings.StartupWMClass = "com.t3tools.T3Code";
    };
  };
}
