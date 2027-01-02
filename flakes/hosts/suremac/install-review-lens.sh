#!/usr/bin/env bash
set -euo pipefail

# Fetch this private flake as the signed-in user, outside the public host build.
ref='git+ssh://git@github.com/averagechris/review-lens?ref=main'
app="$HOME/Applications/Review Lens.app"
id=local.chris.review-lens
if [[ -e "$app" ]]; then
  if [[ $(/usr/bin/plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist") != "$id" ]]; then
    echo "Another app already exists at $app" >&2
    exit 1
  fi
fi

installed=$(nix profile list --json | jq -r '.elements["review-lens"].originalUrl // empty')
case "$installed" in
  "") nix profile add "$ref" ;;
  "$ref") nix profile upgrade review-lens ;;
  *) echo "review-lens already installed from $installed" >&2; exit 1 ;;
esac

# Match the bundle resources to the exact commit installed in the profile.
entry=$(nix profile list --json | jq -ce '.elements["review-lens"]')
package=$(jq -er '.storePaths[0]' <<<"$entry")
url=$(jq -er '.url' <<<"$entry")
source_dir=$(nix flake prefetch --json "$url" | jq -er .storePath)

mkdir -p "$HOME/Applications"
stage=$(mktemp -d "$HOME/Applications/.review-lens.XXXXXX")
trap 'rm -rf "$stage"' EXIT
contents="$stage/Review Lens.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
install -m 755 "$package/bin/review-lens" "$contents/MacOS/ReviewLens"
install -m 644 "$source_dir/assets/ReviewLens.icns" \
  "$source_dir"/{sync,journal,github_evidence}.py "$contents/Resources/"
cat > "$contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$id</string>
<key>CFBundleName</key><string>Review Lens</string>
<key>CFBundleExecutable</key><string>ReviewLens</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>ReviewLens.icns</string>
<key>CFBundleVersion</key><string>1</string>
<key>NSHighResolutionCapable</key><true/>
<key>LSEnvironment</key><dict>
  <key>REVIEW_LENS_GH</key><string>/etc/profiles/per-user/chris/bin/gh</string>
</dict>
</dict></plist>
PLIST
/usr/bin/codesign --force --sign - "$stage/Review Lens.app"
/usr/bin/codesign --verify --strict "$stage/Review Lens.app"
if [[ -d "$app" ]]; then mv "$app" "$stage/previous"; fi
if ! mv "$stage/Review Lens.app" "$app"; then
  if [[ -d "$stage/previous" ]]; then mv "$stage/previous" "$app"; fi
  exit 1
fi
echo "Installed $app and review-lens"
if [[ ! -s "$HOME/.cache/review-lens/snapshot.json" ]]; then
  echo "Run review-lens-sync before opening the app for the first time."
fi
