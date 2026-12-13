{
  description = "Suremac Darwin system configuration";

  inputs = {
    base-lib.url = "path:../../base-lib";
    nixpkgs.follows = "base-lib/nixpkgs";
    hm-modules = {
      url = "path:../../hm-modules";
      inputs.base-lib.follows = "base-lib";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-utils.follows = "flake-utils";
      inputs.home-manager.follows = "home-manager";
      inputs.opencode.follows = "base-lib/opencode";
      inputs.fleet.follows = "fleet";
    };
    darwin-modules.url = "path:../../darwin-modules";
    darwin.follows = "base-lib/darwin";
    home-manager.follows = "base-lib/home-manager";
    flake-utils.follows = "base-lib/flake-utils";
    agenix.follows = "base-lib/agenix";
    deploy-rs.follows = "base-lib/deploy-rs";
    titlecase.follows = "base-lib/titlecase";
    starship-jj.follows = "hm-modules/starship-jj";
    linear-cli.follows = "hm-modules/linear-cli";
    fleet = {
      url = "github:averagechris/averagechris.github.io";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    granola-cli = {
      url = "github:averagechris/granola-cli";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-utils.follows = "flake-utils";
      inputs.fleet.follows = "fleet";
    };
    rdny = {
      url = "github:averagechris/rdny";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.fleet.follows = "fleet";
    };
    t3-code-nix = {
      url = "github:LisaScheers/t3-code-nix";
      inputs.home-manager.follows = "home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    memo = {
      url = "github:averagechris/memo";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs @ {
    self,
    base-lib,
    ...
  }: let
    inherit (base-lib) lib;
    system = "aarch64-darwin";
    pkgs = inputs.nixpkgs.legacyPackages.${system};
  in {
    darwinConfigurations.suremac = lib.mkDarwinHost {
      hostPath = ./configuration.nix;
      extraInputs = inputs;
    };

    checks.${system} = {
      t3-bay-refresh = let
        settings = self.darwinConfigurations.suremac.config.home-manager.users.chris.programs.t3code.userSettings;
        setup = builtins.head (builtins.filter (s: s.runOnWorktreeCreate) settings.defaultProjectScripts);
      in
        assert setup.async;
          pkgs.runCommand "t3-bay-refresh" {
            nativeBuildInputs = [pkgs.gitMinimal pkgs.jujutsu];
          } ''
            export HOME="$(pwd -P)/home" XDG_CONFIG_HOME="$(pwd -P)/config"
            export JJ_USER=test JJ_EMAIL=test@example.invalid
            mkdir -p "$HOME/sureapp" "$XDG_CONFIG_HOME/bay" task
            printf 'schema = 1\n[[groups]]\npath = "%s"\n' "$HOME/sureapp" > "$XDG_CONFIG_HOME/bay/config.toml"
            git init -b main source
            echo old > source/value
            git -C source add value
            git -C source -c user.name=test -c user.email=test@example.invalid commit -m old
            for name in app api unrelated; do
              jj git clone source "$HOME/sureapp/$name"
            done
            for name in app api; do
              git -C "$HOME/sureapp/$name" worktree add --detach "$(pwd -P)/task/$name" HEAD
            done
            ln -s "$HOME/sureapp/unrelated" task/unrelated
            echo new > source/value
            git -C source -c user.name=test -c user.email=test@example.invalid commit -am new
            export T3CODE_PROJECT_ROOT="$HOME/sureapp/app" T3CODE_WORKTREE_PATH="$(pwd -P)/task/app"
            (cd task/app && ${setup.command})
            for name in app api; do
              grep -qx new "$HOME/sureapp/$name/value"
              grep -qx old "task/$name/value"
            done
            grep -qx old "$HOME/sureapp/unrelated/value"
            touch "$out"
          '';

      t3-speech-custom-words = let
        mergeScript = "${inputs.hm-modules.outPath}/modules/t3code-merge-speech-words.py";
      in
        pkgs.runCommand "t3-speech-custom-words" {
          nativeBuildInputs = [pkgs.python3];
        } ''
          python3 - <<'PY'
          import json, os, pathlib, stat, subprocess, tempfile

          script = "${mergeScript}"
          sentinel = "SENTINEL_PRIVATE_WORD_9481"

          with tempfile.TemporaryDirectory() as td:
              td = pathlib.Path(td)
              target = td / "client-settings.json"
              public = td / "public.json"
              secret = td / "secret.json"

              public.write_text(json.dumps([
                  {"term": "OpenCode", "aliases": []},
              ]), encoding="utf-8")

              target.write_text(json.dumps({
                  "fontSizePrompt": 14,
                  "voiceShortcutMode": "auto",
                  "speechCustomWords": [{"term": "Stale", "aliases": []}],
              }), encoding="utf-8")

              # 49 ASCII chars + 1 supplementary char = 51 UTF-16 code units (over T3's 50 limit)
              astral_overlong = f"{sentinel}_" + ("x" * (48 - len(sentinel))) + "\U0001F600"
              secret.write_text(json.dumps([
                  {"term": "ExampleInternal", "aliases": ["exampel internal", "example  internal", "\ufeff"]},
                  {"term": "opencode", "aliases": [sentinel]},
                  {"term": astral_overlong, "aliases": []},
                  {"term": "\ufeff", "aliases": []},
              ]), encoding="utf-8")

              # Dry-run must leave target untouched and never leak private words to logs
              dry = subprocess.run(
                  ["python3", script, "--target", str(target), "--public-file", str(public),
                   "--secret-file", str(secret), "--mode", "0600", "--dry-run"],
                  capture_output=True, text=True, check=True,
              )
              assert "Would update" in dry.stdout
              assert sentinel not in dry.stdout and sentinel not in dry.stderr
              assert json.loads(target.read_text())["speechCustomWords"] == [{"term": "Stale", "aliases": []}]

              # Real merge preserves unrelated keys, replaces speechCustomWords, normalizes/dedupes,
              # enforces UTF-16/BOM limits, sets 0600, and leaks no spellings to logs
              run = subprocess.run(
                  ["python3", script, "--target", str(target), "--public-file", str(public),
                   "--secret-file", str(secret), "--mode", "0600"],
                  capture_output=True, text=True, check=True,
              )
              assert sentinel not in run.stdout and sentinel not in run.stderr
              assert stat.S_IMODE(target.stat().st_mode) == 0o600
              # Re-running after a looser UI write repairs permissions even when content is unchanged
              os.chmod(target, 0o644)
              subprocess.run(
                  ["python3", script, "--target", str(target), "--public-file", str(public),
                   "--secret-file", str(secret), "--mode", "0600"],
                  capture_output=True, text=True, check=True,
              )
              assert stat.S_IMODE(target.stat().st_mode) == 0o600
              merged = json.loads(target.read_text())
              assert merged["fontSizePrompt"] == 14
              assert merged["voiceShortcutMode"] == "auto"
              entries = merged["speechCustomWords"]
              normalized_terms = [e["term"].lower() for e in entries]
              assert len(normalized_terms) == len(set(normalized_terms))
              assert normalized_terms == ["opencode", "exampleinternal"]
              ex_entry = next(e for e in entries if e["term"] == "ExampleInternal")
              assert ex_entry["aliases"] == ["exampel internal", "example internal"]

              # Wrapped {"settings": {...}} compatibility document updates inner settings only
              wrapped = td / "wrapped-client-settings.json"
              wrapped.write_text(json.dumps({
                  "version": 1,
                  "settings": {"fontSizePrompt": 16, "speechCustomWords": []},
              }), encoding="utf-8")
              subprocess.run(
                  ["python3", script, "--target", str(wrapped), "--public-file", str(public),
                   "--mode", "0600"],
                  capture_output=True, text=True, check=True,
              )
              wrapped_doc = json.loads(wrapped.read_text())
              assert "speechCustomWords" not in wrapped_doc
              assert wrapped_doc["settings"]["fontSizePrompt"] == 16
              assert wrapped_doc["settings"]["speechCustomWords"] == [{"term": "OpenCode", "aliases": []}]

              # Missing secret file must leave existing client-settings.json untouched
              before = target.read_text()
              missing = subprocess.run(
                  ["python3", script, "--target", str(target), "--public-file", str(public),
                   "--secret-file", str(td / "missing.json"), "--mode", "0600"],
                  capture_output=True, text=True, check=True,
              )
              assert "leaving existing speechCustomWords unchanged" in missing.stderr
              assert target.read_text() == before

              # Malformed secret JSON must fail non-zero and preserve existing target
              bad = td / "bad.json"
              bad.write_text("{not json", encoding="utf-8")
              failed = subprocess.run(
                  ["python3", script, "--target", str(target), "--public-file", str(public),
                   "--secret-file", str(bad), "--mode", "0600"],
                  capture_output=True, text=True,
              )
              assert failed.returncode != 0
              assert target.read_text() == before
          PY
          touch "$out"
        '';

      opencode-jj-skills =
        pkgs.runCommand "opencode-jj-skills" {
          nativeBuildInputs = [
            (pkgs.python3.withPackages (python: [python.pyyaml]))
          ];
          skillRoot = inputs.hm-modules.outPath;
          checkScript = "${inputs.hm-modules.outPath}/modules/opencode/tests/check-jj-skills.py";
          suremacConfig = ./configuration.nix;
        } ''
          python3 "$checkScript" "$skillRoot" "$suremacConfig"
          if python3 "$checkScript" ${inputs.hm-modules.outPath}/tests/agent-skills/malformed; then
            echo "malformed skill YAML unexpectedly passed" >&2
            exit 1
          fi
          mkdir -p "$out"
        '';

      opencode-deployed-skills = let
        files = self.darwinConfigurations.suremac.config.home-manager.users.chris.xdg.configFile;
        skillFiles = pkgs.lib.filterAttrs (name: _: pkgs.lib.hasPrefix "opencode/skills/" name) files;
        manifest = pkgs.writeText "opencode-deployed-skills.json" (builtins.toJSON (map (destination: {
          inherit destination;
          source = "${skillFiles.${destination}.source}";
        }) (builtins.attrNames skillFiles)));
      in
        pkgs.runCommand "opencode-deployed-skills" {
          nativeBuildInputs = [(pkgs.python3.withPackages (python: [python.pyyaml]))];
        } ''
          python3 ${inputs.hm-modules.outPath}/modules/opencode/tests/check-deployed-skills.py ${manifest}
          mkdir -p "$out"
        '';

      opencode-bay-plugin-loader = let
        homeConfig = self.darwinConfigurations.suremac.config.home-manager.users.chris;
        plugin = homeConfig.xdg.configFile."opencode/plugins/dotfiles-bay-worktrees.js".source;
        opencode = pkgs.lib.getExe homeConfig.programs.opencode.package;
        bay = "${homeConfig.dotfiles.jujutsu.workflowPackage}/bin/bay";
        deniedPackageManager = pkgs.writeShellScript "deny-opencode-package-manager" ''
          touch "$PACKAGE_MANAGER_MARKER"
          exit 99
        '';
      in
        pkgs.runCommand "opencode-bay-plugin-loader" {} ''
          mkdir -p home/.config/opencode/plugins home/.config/bay projects/demo fake-bin
          cp ${plugin} home/.config/opencode/plugins/dotfiles-bay-worktrees.js
          cat > home/.config/bay/config.toml <<EOF
          schema = 1
          [[groups]]
          path = "$PWD/projects"
          workspaces = "ws"
          EOF
          HOME="$PWD/home" ${pkgs.jujutsu}/bin/jj git init projects/demo
          repo="$PWD/projects/demo"
          HOME="$PWD/home" XDG_CONFIG_HOME="$PWD/home/.config" ${bay} list "$repo" --json > bay-list.json
          ${pkgs.jq}/bin/jq -e --arg repo "$repo" \
            'any(.workspaces[]; .path == $repo and .kind == "main")' bay-list.json
          for command in bun npm npx pnpm yarn; do
            ln -s ${deniedPackageManager} "fake-bin/$command"
          done
          ${pkgs.coreutils}/bin/env \
            HOME="$PWD/home" \
            XDG_CONFIG_HOME="$PWD/home/.config" \
            PATH="$PWD/fake-bin:${pkgs.coreutils}/bin" \
            PACKAGE_MANAGER_MARKER="$PWD/package-manager-attempted" \
            HTTPS_PROXY=http://127.0.0.1:9 \
            HTTP_PROXY=http://127.0.0.1:9 \
            NO_PROXY=127.0.0.1 \
            OPENCODE_PASSWORD=loader-test \
            OPENCODE_DISABLE_AUTOUPDATE=1 \
            ${opencode} --print-logs --log-level debug serve --hostname 127.0.0.1 --port 4099 \
            > server.txt 2> loader.log &
          pid=$!
          loaded=false
          for attempt in $(seq 1 50); do
            if ${pkgs.curl}/bin/curl --fail --silent --get \
              --user opencode:loader-test \
              --data-urlencode "location[directory]=$repo" \
              http://127.0.0.1:4099/api/config > config-sources.json; then
              loaded=true
              break
            fi
            ${pkgs.coreutils}/bin/sleep 0.1
          done
          ${pkgs.coreutils}/bin/sleep 1
          ${pkgs.curl}/bin/curl --fail --silent \
            --user opencode:loader-test --request POST \
            "http://127.0.0.1:4099/api/worktree/refresh?location%5Bdirectory%5D=$repo"
          ${pkgs.curl}/bin/curl --silent --get \
            --user opencode:loader-test \
            --data-urlencode "location[directory]=$repo" \
            http://127.0.0.1:4099/api/worktree > worktrees.json
          ${pkgs.curl}/bin/curl --silent \
            --user opencode:loader-test \
            --header 'content-type: application/json' \
            --request POST \
            --data "$( ${pkgs.jq}/bin/jq -nc \
              --arg directory "$PWD/requested" --arg from "$repo" \
              '{strategy:"bay", name:"loader-check", $directory, $from}' )" \
            --output created.json --write-out '%{http_code}' \
            "http://127.0.0.1:4099/api/worktree?location%5Bdirectory%5D=$repo" > created.status
          # The fresh project has not yet persisted a source row, but selecting
          # `bay` reaches source validation only if plugin setup registered that
          # strategy through ctx.worktree.transform(...).
          test "$(cat created.status)" = 400
          ${pkgs.jq}/bin/jq -e --arg repo "$repo" \
            '.name == "WorktreeError" and .data.message == ("Worktree source not found: " + $repo)' created.json
          ${pkgs.coreutils}/bin/sleep 0.5
          if kill -0 "$pid" 2>/dev/null; then
            kill -9 "$pid" || true
            wait "$pid" || true
          else
            wait "$pid" || status=$?
          fi
          test "$loaded" = true
          ${pkgs.gnugrep}/bin/grep -F 'loading plugin' loader.log
          ${pkgs.gnugrep}/bin/grep -F 'dotfiles-bay-worktrees.js' loader.log
          test ! -e package-manager-attempted
          test ! -e home/.config/opencode/package.json
          test ! -e home/.config/opencode/package-lock.json
          test ! -e home/.config/opencode/node_modules
          mkdir -p "$out"
        '';
    };
  };
}
