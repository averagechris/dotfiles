#!/bin/sh
set -eu
# Use Darwin install and the system Swift toolchain.
export PATH=/usr/bin:/bin
cd "$(dirname "$0")"

state="$HOME/.local/state/t3-review-queue"
workflows="$HOME/.t3/workflows"
mkdir -p "$workflows" "$state/alerts"

copy_file() {
  if [ -L "$2" ] || { [ -e "$2" ] && [ ! -f "$2" ]; }; then
    echo "Refusing to replace non-regular file $2" >&2
    exit 1
  fi
  if [ -f "$2" ] && ! cmp -s "$1" "$2"; then
    backup=$(mktemp "$state/${1##*/}.bak.XXXXXX")
    cp -p "$2" "$backup"
    echo "Saved previous $2 to $backup"
  fi
  install -C -m "$3" "$1" "$2"
}

copy_file astra-report.py "$state/astra-report.py" 0700
copy_file alerts/ReviewQueue.swift "$state/alerts/ReviewQueue.swift" 0644
copy_file alerts/build.sh "$state/alerts/build.sh" 0644
copy_file review-queue.ts "$workflows/review-queue.ts" 0644

# Preserve the authorized app. Alerts are optional if Swift isn't installed yet.
if [ ! -x "$HOME/Applications/Review Queue.app/Contents/MacOS/ReviewQueue" ]; then
  sh "$state/alerts/build.sh" || echo "Review Queue alerts unavailable. Retry with sh '$state/alerts/build.sh'." >&2
fi
