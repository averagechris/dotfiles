{
  config,
  lib,
  pkgs,
  ...
}: let
  appTrampolinePackage = pkgs.writeShellApplication {
    name = "dotfiles-mac-app-trampolines";
    runtimeInputs = [pkgs.coreutils];
    text = ''
      set -euo pipefail

      usage() {
        printf 'usage: %s sync-trampolines SOURCE_DIR TARGET_DIR\n' "$0" >&2
      }

      xml_escape() {
        local s="$1"
        s="''${s//&/&amp;}"
        s="''${s//</&lt;}"
        s="''${s//>/&gt;}"
        printf '%s' "$s"
      }

      sh_quote() {
        printf "'%s'" "''${1//\'/\'\\\'\'}"
      }

      if [[ "''${1:-}" != sync-trampolines || $# -ne 3 ]]; then
        usage
        exit 2
      fi

      source_dir="$2"
      target_dir="$3"
      mkdir -p "$target_dir"

      shopt -s nullglob

      # Remove stale trampolines we previously created for apps no longer linked.
      for existing_app in "$target_dir"/*.app; do
        existing_name="$(basename "$existing_app")"
        if [[ ! -e "$source_dir/$existing_name" ]]; then
          bundle_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$existing_app/Contents/Info.plist" 2>/dev/null || true)"
          if [[ "$bundle_id" == com.thesogu.dotfiles.trampoline.* ]]; then
            rm -rf "$existing_app"
          fi
        fi
      done

      if [[ ! -d "$source_dir" ]]; then
        exit 0
      fi

      for source_app in "$source_dir"/*.app; do
        app_name="$(basename "$source_app")"
        bundle_name="''${app_name%.app}"
        target_app="$target_dir/$app_name"
        executable="$target_app/Contents/MacOS/open-source-app"
        source_plist="$source_app/Contents/Info.plist"

        rm -rf "$target_app"
        mkdir -p "$target_app/Contents/MacOS"

        icon_plist_entry=""
        if [[ -f "$source_plist" ]]; then
          icon_file="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' "$source_plist" 2>/dev/null || true)"
          if [[ -n "$icon_file" ]]; then
            icon_src="$source_app/Contents/Resources/$icon_file"
            if [[ ! -f "$icon_src" && -f "''${icon_src}.icns" ]]; then
              icon_file="''${icon_file}.icns"
              icon_src="''${icon_src}.icns"
            fi
            if [[ -f "$icon_src" ]]; then
              mkdir -p "$target_app/Contents/Resources"
              install -m 0644 "$icon_src" "$target_app/Contents/Resources/$icon_file"
              icon_plist_entry="$(printf '  <key>CFBundleIconFile</key>\n  <string>%s</string>' "$(xml_escape "$icon_file")")"
            fi
          fi
        fi

        escaped_bundle_name="$(xml_escape "$bundle_name")"
        cat >"$target_app/Contents/Info.plist" <<PLIST
      <?xml version="1.0" encoding="UTF-8"?>
      <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
      <plist version="1.0">
      <dict>
        <key>CFBundleExecutable</key>
        <string>open-source-app</string>
        <key>CFBundleIdentifier</key>
        <string>com.thesogu.dotfiles.trampoline.$escaped_bundle_name</string>
        <key>CFBundleName</key>
        <string>$escaped_bundle_name</string>
        <key>CFBundlePackageType</key>
        <string>APPL</string>
      $icon_plist_entry
      </dict>
      </plist>
      PLIST

        resolved_app="$(realpath "$source_app" 2>/dev/null || printf '%s' "$source_app")"
        quoted_source="$(sh_quote "$source_app")"

        # LaunchServices ignores symlink targets whose resolved directory does
        # not end in .app (for example t3code's Applications/*.app -> ../libexec/t3code).
        # Exec their bundle binary directly; use /usr/bin/open for standard .app bundles.
        bundle_exec=""
        if [[ "$resolved_app" != *.app && -f "$source_plist" ]]; then
          bundle_exec="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$source_plist" 2>/dev/null || true)"
        fi

        if [[ -n "$bundle_exec" && -x "$source_app/Contents/MacOS/$bundle_exec" ]]; then
          quoted_exec="$(sh_quote "$source_app/Contents/MacOS/$bundle_exec")"
          cat >"$executable" <<SCRIPT
      #!/bin/sh
      exec $quoted_exec "\$@"
      SCRIPT
        else
          cat >"$executable" <<SCRIPT
      #!/bin/sh
      if [ "\$#" -gt 0 ]; then
        exec /usr/bin/open $quoted_source --args "\$@"
      fi
      exec /usr/bin/open $quoted_source
      SCRIPT
        fi
        chmod +x "$executable"
        touch "$target_app"
      done
    '';
  };
in {
  config = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    # Symlink managed .app bundles instead of rsync-copying them in place so
    # notarized bundles (e.g. T3 Code) never fail activation with macOS App
    # Management TCC errors (Operation not permitted / rsync exit 23).
    targets.darwin.copyApps.enable = lib.mkDefault false;
    targets.darwin.linkApps.enable = lib.mkDefault true;

    home.activation.trampolineApps = lib.mkIf config.targets.darwin.linkApps.enable (
      lib.hm.dag.entryAfter ["linkGeneration"] ''
        fromDir="${config.home.homeDirectory}/${config.targets.darwin.linkApps.directory}"
        toDir="${config.home.homeDirectory}/Applications/Home Manager Trampolines"
        run ${appTrampolinePackage}/bin/dotfiles-mac-app-trampolines sync-trampolines "$fromDir" "$toDir"
      ''
    );
  };
}
