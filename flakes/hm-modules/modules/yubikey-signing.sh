#!/usr/bin/env bash
# yubikey-signing: sign git commits with a YubiKey.
#
#   yubikey-signing enroll [--daily]
#                             create the signing key on the inserted YubiKey and
#                             register it on GitHub (run once per YubiKey);
#                             --daily also creates the touch-only key
#   yubikey-signing sign [R]  sign the latest commit (jj: revision R) with the
#                             PIN key, for commits that need a PIN-verified
#                             signature
#   yubikey-signing restore   recreate this machine's key files from the
#                             inserted YubiKey (new laptop, wiped ~/.ssh)
#   yubikey-signing status    show enrolled keys and what GitHub knows
#   yubikey-signing keygen …  drop-in for ssh-keygen as git's/jj's signing
#                             program: signs with the touch-only key when an
#                             enrolled YubiKey is inserted and a human is at
#                             the terminal, otherwise with the usual key
#
# Each YubiKey holds one or two ed25519-sk keys:
#   PIN (application ssh:git-signing): PIN + touch, for sensitive commits
#   touch (application ssh:git-signing-daily, opt-in): touch only, used by
#     the keygen shim for every interactive commit
# The files in ~/.ssh are only handles: signing needs the physical key.
#
# Works on macOS (Homebrew or Nix) and Linux. Needs ykman, git, gh, and an
# OpenSSH ssh-keygen built with security-key support.
set -euo pipefail

ssh_dir="$HOME/.ssh"
key_prefix="$ssh_dir/id_ed25519_sk_yk"
pin_app="ssh:git-signing"
daily_app="ssh:git-signing-daily"

die() {
  printf 'yubikey-signing: %s\n' "$*" >&2
  exit 1
}
say() { printf '%s\n' "$*"; }

# Sets $ssh_keygen to an ssh-keygen that supports security keys.
ssh_keygen=""
need_ssh_keygen() {
  [[ -z $ssh_keygen ]] || return 0
  local candidate
  for candidate in "${YUBIKEY_SIGNING_SSH_KEYGEN:-}" \
    /opt/homebrew/bin/ssh-keygen /usr/local/bin/ssh-keygen \
    "$(command -v ssh-keygen || true)"; do
    if [[ -n $candidate && -x $candidate ]]; then
      ssh_keygen=$candidate
      break
    fi
  done
  [[ -n $ssh_keygen ]] || die "ssh-keygen not found. On macOS: brew install openssh"
  if [[ $(uname -s) == Darwin && $ssh_keygen == /usr/bin/ssh-keygen ]]; then
    die "macOS's built-in ssh-keygen can't talk to YubiKeys. Run: brew install openssh"
  fi
}

allowed_signers() {
  local configured
  configured=$(git config --type=path --get gpg.ssh.allowedSignersFile 2>/dev/null || true)
  printf '%s\n' "${configured:-$ssh_dir/allowed_signers}"
}

# Prints the serial of the one inserted YubiKey.
inserted_serial() {
  command -v ykman >/dev/null || die "ykman not found. On macOS: brew install ykman"
  local serials count
  serials=$(ykman list --serials 2>/dev/null || true)
  count=$(printf '%s' "$serials" | grep -c . || true)
  [[ $count -gt 0 ]] || die "no YubiKey found. Plug one in and try again."
  [[ $count -eq 1 ]] || die "found $count YubiKeys. Plug in just one."
  printf '%s\n' "$serials"
}

user_email() {
  local email
  email=$(git config --get user.email || true)
  [[ -n $email ]] || die "set your git email first: git config --global user.email you@example.com"
  printf '%s\n' "$email"
}

# Lets `git log --show-signature` verify YubiKey signatures locally. Skipped
# when there is no allowed signers file; GitHub verification doesn't need it.
trust_locally() {
  local pub=$1 file
  file=$(allowed_signers)
  [[ -f $file ]] || return 0
  grep -qF "$(cut -d' ' -f2 "$pub")" "$file" ||
    printf '%s %s\n' "$(user_email)" "$(cat "$pub")" >>"$file"
}

register_on_github() {
  local pub=$1 title=$2
  if ! command -v gh >/dev/null; then
    say "Add this key at https://github.com/settings/ssh/new as a *Signing Key* titled \"$title\":"
    cat "$pub"
    return
  fi
  if gh api --paginate /user/ssh_signing_keys --jq '.[].key' 2>/dev/null | grep -qF "$(cut -d' ' -f2 "$pub")"; then
    say "GitHub already has \"$title\"."
    return
  fi
  if gh ssh-key add "$pub" --type signing --title "$title"; then
    say "Registered \"$title\" on GitHub."
  else
    say "GitHub registration failed. Grant gh the scope, then rerun enroll:"
    say "  gh auth refresh -h github.com -s admin:ssh_signing_key"
    exit 1
  fi
}

cmd_enroll() {
  local serial pin_key daily with_daily=${YUBIKEY_SIGNING_DAILY:-0}
  [[ ${1:-} != --daily ]] || with_daily=1
  need_ssh_keygen
  serial=$(inserted_serial)
  pin_key="$key_prefix$serial"
  daily="$key_prefix${serial}_daily"

  if ykman --device "$serial" fido info 2>/dev/null | grep -qi 'pin:.*not set'; then
    say "This YubiKey has no PIN yet. Pick one (at least 6 characters)."
    say "Sites that use this key for sign-in will ask for this PIN too."
    ykman --device "$serial" fido access change-pin
  fi

  mkdir -p "$ssh_dir"
  chmod 700 "$ssh_dir"
  if [[ ! -f $pin_key ]]; then
    say "Creating the PIN key for sensitive commits."
    say "    Enter the YubiKey PIN, then touch the key when it blinks."
    "$ssh_keygen" -t ed25519-sk -O resident -O verify-required \
      -O application="$pin_app" -N "" \
      -C "$(user_email) yubikey $serial pin" -f "$pin_key"
  fi
  if [[ $with_daily != 0 && ! -f $daily ]]; then
    say "Creating the touch-only key for everyday commits."
    say "    Enter the YubiKey PIN, then touch the key when it blinks."
    "$ssh_keygen" -t ed25519-sk -O resident \
      -O application="$daily_app" -N "" \
      -C "$(user_email) yubikey $serial daily" -f "$daily"
  fi

  trust_locally "$pin_key.pub"
  register_on_github "$pin_key.pub" "YubiKey $serial signing (PIN)"
  if [[ -f $daily ]]; then
    trust_locally "$daily.pub"
    register_on_github "$daily.pub" "YubiKey $serial signing (touch)"
  fi
  say ""
  say "Done. Enroll your backup YubiKey the same way, then keep it somewhere safe."
}

# Global so the EXIT trap still sees it: ssh-keygen -K downloads every ssh:
# resident key on the YubiKey, and the unused ones must not stay on disk.
restore_tmp=""
cmd_restore() {
  local serial found name file
  need_ssh_keygen
  serial=$(inserted_serial)
  restore_tmp=$(mktemp -d)
  trap 'rm -rf "$restore_tmp"' EXIT
  say "Enter the YubiKey PIN to read its signing keys."
  (cd "$restore_tmp" && "$ssh_keygen" -K -N "")
  mkdir -p "$ssh_dir"
  chmod 700 "$ssh_dir"
  for name in git-signing git-signing-daily; do
    file="$key_prefix$serial"
    [[ $name == git-signing ]] || file="${file}_daily"
    found=$(find "$restore_tmp" \( -name "id_ed25519_sk_rk_$name" -o -name "id_ed25519_sk_rk_${name}_*" \) ! -name '*.pub' | head -n1)
    if [[ -z $found ]]; then
      [[ $name == git-signing ]] || continue
      die "YubiKey $serial has no signing key. Run: yubikey-signing enroll"
    fi
    if [[ -f $file ]]; then
      say "$file already exists; leaving it."
      continue
    fi
    mv "$found" "$file"
    mv "$found.pub" "$file.pub"
    chmod 600 "$file"
    trust_locally "$file.pub"
  done
  say "Restored YubiKey $serial. Check GitHub has it: yubikey-signing status"
}

cmd_sign() {
  local serial key rev=${1:-}
  need_ssh_keygen
  serial=$(inserted_serial)
  key="$key_prefix$serial"
  [[ -f $key ]] || die "YubiKey $serial isn't set up on this machine. Run: yubikey-signing enroll (new key) or restore (enrolled elsewhere)"

  if jj root >/dev/null 2>&1; then
    if [[ -z $rev ]]; then
      rev=@
      [[ $(jj log --no-graph -r @ -T 'empty') == true ]] && rev=@-
    fi
    # Pin the change ID: rewriting ancestors gives $rev a new commit ID.
    rev=$(jj log --no-graph -r "exactly($rev, 1)" -T 'change_id') ||
      die "pass exactly one revision"
    # When jj signs at push time (signing.behavior = "drop" plus
    # revsets.git-sign-on-push), signing an unsigned ancestor during push
    # rebases $rev and drops its YubiKey signature. Sign everything from the
    # first unsigned ancestor up to $rev with the usual key first.
    local on_push stale
    on_push=$(jj config get revsets.git-sign-on-push 2>/dev/null || echo 'none()')
    if [[ $on_push != "none()" ]]; then
      stale="mutable() & mine() & ~signed() & ::$rev ~ $rev"
      if [[ -n $(jj log --no-graph -r "$stale" -T 'commit_id ++ "\n"') ]]; then
        say "Signing earlier commits with your usual key first."
        jj sign -r "((descendants($stale) & ::$rev) ~ $rev) & mine()"
      fi
    fi
    say "Signing with YubiKey $serial: enter the PIN, then touch the key."
    jj --config 'signing.backend="ssh"' \
      --config "signing.backends.ssh.program=\"$ssh_keygen\"" \
      sign -r "$rev" --key "$key"
    say "Signed $(jj log --no-graph -r "$rev" -T 'commit_id.short()'). Push as usual."
  elif git rev-parse --git-dir >/dev/null 2>&1; then
    [[ -z $rev ]] || die "with git, sign checks out the commit and signs HEAD; no revision argument"
    say "Signing with YubiKey $serial: enter the PIN, then touch the key."
    git -c gpg.format=ssh -c gpg.ssh.program="$ssh_keygen" -c user.signingKey="$key" \
      commit --amend --only --no-edit --no-verify --allow-empty -S --quiet
    say "Signed $(git rev-parse --short HEAD). Push it (git push --force-with-lease if it was already pushed)."
  else
    die "not inside a git or jj repository"
  fi
}

# Prints the serial of an inserted YubiKey with a daily key on this machine.
# Quiet and fast when none is plugged in: it runs on every commit.
daily_serial() {
  local daily
  for daily in "$key_prefix"*_daily; do
    [[ -f $daily ]] && break
  done
  [[ -f $daily ]] || return 1
  if [[ -x /usr/sbin/ioreg ]]; then
    [[ $(/usr/sbin/ioreg -p IOUSB -w0 2>/dev/null) == *YubiKey* ]] || return 1
  fi
  command -v ykman >/dev/null || return 1
  local serial
  for serial in $(ykman list --serials 2>/dev/null); do
    if [[ -f "$key_prefix${serial}_daily" ]]; then
      printf '%s\n' "$serial"
      return 0
    fi
  done
  return 1
}

# Only a human at a terminal can touch the key. Agents usually have no
# terminal; the env check covers those that do (Codex PTY tools, CI).
# YUBIKEY_SIGNING_AUTO=0 turns this off.
human_at_terminal() {
  [[ ${YUBIKEY_SIGNING_AUTO:-1} != 0 ]] || return 1
  [[ -z "${AI_AGENT:-}${AGENT:-}${CLAUDECODE:-}${OPENCODE:-}${CODEX_THREAD_ID:-}${CODEX_SANDBOX:-}${CODEX_CI:-}${CI:-}" ]] || return 1
  { : </dev/tty; } 2>/dev/null
}

cmd_keygen() {
  need_ssh_keygen
  local args=("$@") i serial signing=no
  for ((i = 0; i + 1 < ${#args[@]}; i++)); do
    [[ ${args[i]} == -Y && ${args[i + 1]} == sign ]] && signing=yes
  done
  if [[ $signing == yes ]] && human_at_terminal && serial=$(daily_serial); then
    for ((i = 0; i + 1 < ${#args[@]}; i++)); do
      # Leave explicit YubiKey keys (yubikey-signing sign) alone.
      if [[ ${args[i]} == -f && ${args[i + 1]} != "$key_prefix"* ]]; then
        args[i + 1]="$key_prefix${serial}_daily"
        # -U means "the key is in ssh-agent"; the handle file replaces that.
        local kept=() arg
        for arg in "${args[@]}"; do [[ $arg == -U ]] || kept+=("$arg"); done
        args=("${kept[@]}")
        printf 'Touch YubiKey %s to sign.\n' "$serial" >/dev/tty
        break
      fi
    done
  fi
  exec "$ssh_keygen" "${args[@]}"
}

cmd_status() {
  local pub inserted github serial on_github
  inserted=$(ykman list --serials 2>/dev/null | paste -sd, - || true)
  github=$(gh api --paginate /user/ssh_signing_keys --jq '.[].key' 2>/dev/null) || github=unknown
  need_ssh_keygen
  say "ssh-keygen: $ssh_keygen"
  say "inserted YubiKey: ${inserted:-none}"
  local found=no
  for pub in "$key_prefix"*.pub; do
    [[ -f $pub ]] || continue
    found=yes
    serial=${pub#"$key_prefix"}
    serial=${serial%.pub}
    on_github=no
    [[ $github != unknown ]] || on_github="unknown (gh needs read:ssh_signing_key)"
    grep -qF "$(cut -d' ' -f2 "$pub")" <<<"$github" && on_github=yes
    case $serial in
    *_daily) say "YubiKey ${serial%_daily} touch key: on GitHub: $on_github" ;;
    *) say "YubiKey $serial PIN key:   on GitHub: $on_github" ;;
    esac
  done
  [[ $found == yes ]] || say "no YubiKeys enrolled on this machine. Run: yubikey-signing enroll"
}

case ${1:-help} in
enroll) cmd_enroll "${2:-}" ;;
restore) cmd_restore ;;
sign) cmd_sign "${2:-}" ;;
status) cmd_status ;;
keygen)
  shift
  cmd_keygen "$@"
  ;;
*)
  cat <<'EOF'
usage: yubikey-signing <command>

  enroll [--daily]  create the signing key on the inserted YubiKey and add it
                    to GitHub; --daily adds a touch-only key for every commit
  sign [REV]  sign your latest commit with the PIN key
  restore     set up an already-enrolled YubiKey on a new machine
  status      show enrolled YubiKeys and whether GitHub has them
  keygen ...  ssh-keygen drop-in that prefers an inserted YubiKey
EOF
  ;;
esac
