#!/usr/bin/env bash
# yubikey-signing: sign git commits with a YubiKey. Packaged by signing.nix,
# which puts ykman on PATH and sets YUBIKEY_SIGNING_SSH_KEYGEN.
#
#   yubikey-signing enroll [--pin-only]
#                             create signing keys on the inserted YubiKey,
#                             register them on GitHub, let a touch approve
#                             sudo on this machine, and turn off OTP typing;
#                             safe to rerun
#   yubikey-signing sign [R]  sign the latest commit (jj: revision R) with the
#                             PIN key; reads the PIN from the terminal, or from
#                             the file in YUBIKEY_SIGNING_PIN_FILE (deleted
#                             once read), so an agent can sign for a human
#   yubikey-signing restore   recreate this machine's key files from the
#                             inserted YubiKey (new laptop, wiped ~/.ssh)
#   yubikey-signing keygen …  ssh-keygen drop-in for git's and jj's signing
#                             program: signs with the touch key when an
#                             enrolled YubiKey is inserted and a human is at
#                             the terminal, otherwise with the usual key
#
# Each YubiKey holds up to two resident ed25519-sk keys:
#   PIN (application ssh:git-signing): PIN + touch, for sensitive commits
#   touch (application ssh:git-signing-daily): touch only, used by keygen
# The files in ~/.ssh are only handles: signing needs the physical key.
set -euo pipefail

ssh_keygen=${YUBIKEY_SIGNING_SSH_KEYGEN:?set by the Nix wrapper}
ssh_dir="$HOME/.ssh"
allowed_signers="$ssh_dir/allowed_signers"
key_prefix="$ssh_dir/id_ed25519_sk_yk"
pin_app="ssh:git-signing"
daily_app="ssh:git-signing-daily"
# sudo's pam_u2f reads ~/.config/Yubico/u2f_keys: one "user:cred:cred" line.
# Each YubiKey's credential is kept in u2f_keys.d/<serial> to rebuild it.
u2f_dir="$HOME/.config/Yubico"
u2f_origin="pam://yubikey-signing"

die() {
  printf 'yubikey-signing: %s\n' "$*" >&2
  exit 1
}
say() { printf '%s\n' "$*"; }

# Prints the serial of the one inserted YubiKey.
inserted_serial() {
  local serials count
  serials=$(ykman list --serials 2>/dev/null || true)
  count=$(printf '%s' "$serials" | grep -c . || true)
  [[ $count -gt 0 ]] || die "no YubiKey found. Plug one in and try again."
  [[ $count -eq 1 ]] || die "found $count YubiKeys. Plug in just one."
  printf '%s\n' "$serials"
}

otp_enabled() {
  grep -qx 'Yubico OTP' <<<"$(ykman --device "$1" config usb --list)"
}

user_email() {
  git config --get user.email || die "set user.email in git first"
}

# Home Manager activation rewrites allowed_signers with every enrolled key;
# this makes a new key trusted locally before the next switch.
trust_locally() {
  local pub=$1
  [[ -f $allowed_signers ]] || return 0
  grep -qF "$(cut -d' ' -f2 "$pub")" "$allowed_signers" ||
    printf '%s %s\n' "$(user_email)" "$(cat "$pub")" >>"$allowed_signers"
}

register_on_github() {
  local pub=$1 title=$2
  if grep -qF "$(cut -d' ' -f2 "$pub")" <<<"$(gh api --paginate /user/ssh_signing_keys --jq '.[].key' 2>/dev/null)"; then
    say "GitHub already has \"$title\"."
  elif gh ssh-key add "$pub" --type signing --title "$title"; then
    say "Registered \"$title\" on GitHub."
  else
    die "GitHub registration failed. Run: gh auth refresh -h github.com -s admin:ssh_signing_key, then enroll again"
  fi
}

register_for_sudo() {
  local serial=$1 cred="$u2f_dir/u2f_keys.d/$1"
  [[ -f $cred ]] && return 0
  mkdir -p "$u2f_dir/u2f_keys.d"
  say "Letting YubiKey $serial approve sudo. Enter the PIN if asked, then touch the key."
  pamu2fcfg -n -o "$u2f_origin" >"$u2f_dir/.$serial.tmp"
  mv "$u2f_dir/.$serial.tmp" "$cred"
  { id -un; cat "$u2f_dir/u2f_keys.d/"*; } | tr -d '\n' >"$u2f_dir/u2f_keys"
  echo >>"$u2f_dir/u2f_keys"
}

cmd_enroll() {
  local serial pin_key daily
  serial=$(inserted_serial)
  pin_key="$key_prefix$serial"
  daily="$key_prefix${serial}_daily"

  # First: a touch with OTP on types a code plus Enter, which would land in
  # the PIN prompt below as a wrong PIN. This restarts the YubiKey.
  # Checks read ykman's output before grepping it: under pipefail, grep -q
  # exiting on an early match breaks the pipe and the match reads as a miss.
  if otp_enabled "$serial"; then
    ykman --device "$serial" config usb --disable OTP --force >/dev/null
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      ykman --device "$serial" info >/dev/null 2>&1 && break
      sleep 1
    done
    otp_enabled "$serial" && die "OTP typing is still on. Replug YubiKey $serial and enroll again."
    say "Turned off one-time-code typing on YubiKey $serial."
  fi

  if grep -qi 'pin:.*not set' <<<"$(ykman --device "$serial" fido info 2>/dev/null)"; then
    say "This YubiKey has no PIN yet. Pick one (at least 6 characters)."
    say "Sites that use this key for sign-in will ask for this PIN too."
    ykman --device "$serial" fido access change-pin
  fi

  mkdir -p "$ssh_dir"
  chmod 700 "$ssh_dir"
  if [[ ! -f $pin_key ]]; then
    say "Creating the PIN key. Type the YubiKey PIN, then touch the key when it blinks."
    "$ssh_keygen" -t ed25519-sk -O resident -O verify-required \
      -O application="$pin_app" -N "" \
      -C "$(user_email) yubikey $serial pin" -f "$pin_key"
  fi
  if [[ ${1:-} != --pin-only && ! -f $daily ]]; then
    say "Creating the touch key. Type the YubiKey PIN, then touch the key when it blinks."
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
  register_for_sudo "$serial"
  say "Done. Enroll your backup YubiKey too (--pin-only is enough for a spare)."
}

# Global so the EXIT trap still sees it: ssh-keygen -K downloads every ssh:
# resident key on the YubiKey, and the unused ones must not stay on disk.
restore_tmp=""
cmd_restore() {
  local serial found name file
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
  say "Restored YubiKey $serial."
}

cmd_sign() {
  local serial key rev=${1:-}
  # Unset SSH_AUTH_SOCK: ssh-keygen prefers an agent holding the key, which
  # would skip the PIN prompt below.
  local ask=(env -u SSH_AUTH_SOCK YUBIKEY_SIGNING_ASKPASS=1 SSH_ASKPASS="$0" SSH_ASKPASS_REQUIRE=force)
  # Check for a PIN source before touching any commits.
  if [[ -n ${YUBIKEY_SIGNING_PIN_FILE:-} ]]; then
    trap 'rm -f -- "$YUBIKEY_SIGNING_PIN_FILE"' EXIT
    [[ -s $YUBIKEY_SIGNING_PIN_FILE ]] || die "the PIN file is missing or empty"
  elif ! { : </dev/tty; } 2>/dev/null; then
    die "no terminal to ask for the PIN; run this yourself or set YUBIKEY_SIGNING_PIN_FILE"
  fi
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
    say "Signing with YubiKey $serial."
    "${ask[@]}" jj --config 'signing.backend="ssh"' \
      --config "signing.backends.ssh.program=\"$ssh_keygen\"" \
      sign -r "$rev" --key "$key"
    say "Signed $(jj log --no-graph -r "$rev" -T 'commit_id.short()'). Push as usual."
  elif git rev-parse --git-dir >/dev/null 2>&1; then
    [[ -z $rev ]] || die "with git, sign checks out the commit and signs HEAD; no revision argument"
    say "Signing with YubiKey $serial."
    "${ask[@]}" git -c gpg.format=ssh -c gpg.ssh.program="$ssh_keygen" -c user.signingKey="$key" \
      commit --amend --only --no-edit --no-verify --allow-empty -S --quiet
    say "Signed $(git rev-parse --short HEAD). Push it (git push --force-with-lease if it was already pushed)."
  else
    die "not inside a git or jj repository"
  fi
}

# Prints the serial of an inserted YubiKey with a touch key on this machine.
# Quiet and fast when none is plugged in: it runs on every commit.
daily_serial() {
  local daily serial
  for daily in "$key_prefix"*_daily; do
    [[ -f $daily ]] && break
  done
  [[ -f $daily ]] || return 1
  if [[ -x /usr/sbin/ioreg ]]; then
    [[ $(/usr/sbin/ioreg -p IOUSB -w0 2>/dev/null) == *YubiKey* ]] || return 1
  fi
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

# cmd_sign routes ssh-keygen's PIN prompt here (SSH_ASKPASS). ssh-keygen
# waits for a touch after the PIN without saying so, so add that cue.
if [[ ${YUBIKEY_SIGNING_ASKPASS:-} == 1 ]]; then
  if [[ -n ${YUBIKEY_SIGNING_PIN_FILE:-} ]]; then
    pin=$(<"$YUBIKEY_SIGNING_PIN_FILE")
    rm -f -- "$YUBIKEY_SIGNING_PIN_FILE"
  else
    printf '%s' "${1:-Enter PIN: }" >/dev/tty
    IFS= read -rs pin </dev/tty
    printf '\nNow touch the YubiKey.\n' >/dev/tty
  fi
  [[ -n $pin ]] || exit 1
  printf '%s\n' "$pin"
  exit
fi

case ${1:-help} in
enroll) cmd_enroll "${2:-}" ;;
restore) cmd_restore ;;
sign) cmd_sign "${2:-}" ;;
keygen)
  shift
  cmd_keygen "$@"
  ;;
*)
  cat <<'EOF'
usage: yubikey-signing <command>

  enroll [--pin-only]  set up the inserted YubiKey: signing keys on GitHub,
                       sudo by touch, no OTP typing; --pin-only skips the
                       touch key; safe to rerun
  sign [REV]           sign your latest commit with the PIN key (PIN from the
                       terminal, or the file named by YUBIKEY_SIGNING_PIN_FILE)
  restore              set up an already-enrolled YubiKey on a new machine
  keygen ...           ssh-keygen drop-in that prefers an inserted YubiKey
EOF
  ;;
esac
