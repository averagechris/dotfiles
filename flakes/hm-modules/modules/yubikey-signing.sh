#!/usr/bin/env bash
# yubikey-signing: sign git commits with a YubiKey touch. Packaged by
# signing.nix, which puts ykman on PATH and sets YUBIKEY_SIGNING_SSH_KEYGEN.
#
#   yubikey-signing enroll    create the signing key on the inserted YubiKey,
#                             register it on GitHub, let a touch approve sudo
#                             on this machine, and turn off OTP typing; safe
#                             to rerun
#   yubikey-signing sign [R]  sign the latest commit (jj: revision R) with the
#                             YubiKey; a human touches the key, so an agent
#                             can run it
#   yubikey-signing restore   recreate this machine's key file from the
#                             inserted YubiKey (new laptop, wiped ~/.ssh)
#   yubikey-signing keygen …  ssh-keygen drop-in for git's and jj's signing
#                             program: signs with the YubiKey when an enrolled
#                             one is inserted and a human is at the terminal,
#                             otherwise with the usual key
#
# Each YubiKey holds one resident ed25519-sk key (application ssh:git-signing)
# that signs with a touch. The file in ~/.ssh is only a handle: signing needs
# the physical key. Enrollment also saves a FIDO attestation and its
# challenge next to it, which an allowlist can use to check the key is
# genuine.
set -euo pipefail

ssh_keygen=${YUBIKEY_SIGNING_SSH_KEYGEN:?set by the Nix wrapper}
ssh_dir="$HOME/.ssh"
allowed_signers="$ssh_dir/allowed_signers"
key_prefix="$ssh_dir/id_ed25519_sk_yk_"
app="ssh:git-signing"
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
  local pub=$1 title=$2 keys
  keys=$(gh api --paginate /user/ssh_signing_keys --jq '.[].key' 2>/dev/null || true)
  if grep -qF "$(cut -d' ' -f2 "$pub")" <<<"$keys"; then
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
  local serial key apps fido replug
  serial=$(inserted_serial)
  key="$key_prefix$serial"
  replug="Unplug YubiKey $serial, plug it back in and enroll again."

  # First: a touch with OTP on types a code plus Enter, which would land in
  # the PIN prompt below as a wrong PIN. Disabling it restarts the YubiKey.
  # ykman's output is saved before grep reads it: piping into grep -q can
  # hide a match under pipefail, and a failed ykman inside an if reads as
  # "no".
  apps=$(ykman --device "$serial" config usb --list) || die "$replug"
  if grep -qx 'Yubico OTP' <<<"$apps"; then
    ykman --device "$serial" config usb --disable OTP --force >/dev/null
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      sleep 1
      ykman --device "$serial" fido info >/dev/null 2>&1 && break
    done
    apps=$(ykman --device "$serial" config usb --list) || die "$replug"
    if grep -qx 'Yubico OTP' <<<"$apps"; then die "OTP typing is still on. $replug"; fi
    say "Turned off one-time-code typing on YubiKey $serial."
  fi

  fido=$(ykman --device "$serial" fido info) || die "$replug"
  if grep -qi 'pin:.*not set' <<<"$fido"; then
    say "This YubiKey has no PIN yet. Pick one: 6 to 10 letters and numbers."
    say "Creating keys and signing in to sites ask for it. Signing commits doesn't."
    ykman --device "$serial" fido access change-pin
  fi

  mkdir -p "$ssh_dir"
  chmod 700 "$ssh_dir"
  if [[ ! -f $key ]]; then
    say "Creating the signing key. Type the YubiKey PIN, then touch the key when it blinks."
    say "If ssh-keygen offers to overwrite an existing $app key, answer y only to replace an older setup's key on this YubiKey."
    head -c 32 /dev/urandom >"$key.challenge"
    "$ssh_keygen" -t ed25519-sk -O resident -O application="$app" -N "" \
      -O challenge="$key.challenge" -O write-attestation="$key.attestation" \
      -C "$(user_email) yubikey $serial" -f "$key"
  fi

  trust_locally "$key.pub"
  register_on_github "$key.pub" "YubiKey $serial signing"
  register_for_sudo "$serial"
  say "Done. Enroll your backup YubiKey too."
}

# Global so the EXIT trap still sees it: ssh-keygen -K downloads every ssh:
# resident key on the YubiKey, and the unused ones must not stay on disk.
restore_tmp=""
cmd_restore() {
  local serial found key
  serial=$(inserted_serial)
  key="$key_prefix$serial"
  [[ ! -f $key ]] || die "$key already exists; leaving it."
  restore_tmp=$(mktemp -d)
  trap 'rm -rf "$restore_tmp"' EXIT
  say "Enter the YubiKey PIN to read its signing key."
  (cd "$restore_tmp" && "$ssh_keygen" -K -N "")
  found=$(find "$restore_tmp" \( -name "id_ed25519_sk_rk_${app#ssh:}" -o -name "id_ed25519_sk_rk_${app#ssh:}_*" \) ! -name '*.pub' | head -n1)
  [[ -n $found ]] || die "YubiKey $serial has no signing key. Run: yubikey-signing enroll"
  mkdir -p "$ssh_dir"
  chmod 700 "$ssh_dir"
  mv "$found" "$key"
  mv "$found.pub" "$key.pub"
  chmod 600 "$key"
  trust_locally "$key.pub"
  say "Restored YubiKey $serial."
}

cmd_sign() {
  local serial key rev=${1:-}
  serial=$(inserted_serial)
  key="$key_prefix$serial"
  [[ -f $key ]] || die "YubiKey $serial isn't set up on this machine. Run: yubikey-signing enroll (new key) or restore (enrolled elsewhere)"
  # Unset SSH_AUTH_SOCK so ssh-keygen asks the YubiKey, not an agent.
  local direct=(env -u SSH_AUTH_SOCK)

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
    say "Touch YubiKey $serial when it blinks."
    "${direct[@]}" jj --config 'signing.backend="ssh"' \
      --config "signing.backends.ssh.program=\"$ssh_keygen\"" \
      sign -r "$rev" --key "$key"
    say "Signed $(jj log --no-graph -r "$rev" -T 'commit_id.short()'). Push as usual."
  elif git rev-parse --git-dir >/dev/null 2>&1; then
    [[ -z $rev ]] || die "with git, sign checks out the commit and signs HEAD; no revision argument"
    say "Touch YubiKey $serial when it blinks."
    "${direct[@]}" git -c gpg.format=ssh -c gpg.ssh.program="$ssh_keygen" -c user.signingKey="$key" \
      commit --amend --only --no-edit --no-verify --allow-empty -S --quiet
    say "Signed $(git rev-parse --short HEAD). Push it (git push --force-with-lease if it was already pushed)."
  else
    die "not inside a git or jj repository"
  fi
}

# Prints the serial of an inserted YubiKey enrolled on this machine.
# Quiet and fast when none is plugged in: it runs on every commit.
enrolled_serial() {
  local pub serial
  for pub in "$key_prefix"*.pub; do
    [[ -f $pub ]] && break
  done
  [[ -f $pub ]] || return 1
  if [[ -x /usr/sbin/ioreg ]]; then
    [[ $(/usr/sbin/ioreg -p IOUSB -w0 2>/dev/null) == *YubiKey* ]] || return 1
  fi
  for serial in $(ykman list --serials 2>/dev/null); do
    if [[ -f "$key_prefix$serial" ]]; then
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
  if [[ $signing == yes ]] && human_at_terminal && serial=$(enrolled_serial); then
    for ((i = 0; i + 1 < ${#args[@]}; i++)); do
      # Leave explicit YubiKey keys (yubikey-signing sign) alone.
      if [[ ${args[i]} == -f && ${args[i + 1]} != "$key_prefix"* ]]; then
        args[i + 1]="$key_prefix$serial"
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

case ${1:-help} in
enroll) cmd_enroll ;;
restore) cmd_restore ;;
sign) cmd_sign "${2:-}" ;;
keygen)
  shift
  cmd_keygen "$@"
  ;;
*)
  cat <<'EOF'
usage: yubikey-signing <command>

  enroll      set up the inserted YubiKey: signing key on GitHub, sudo by
              touch, no OTP typing; safe to rerun
  sign [REV]  sign your latest commit with the YubiKey (touch to approve)
  restore     set up an already-enrolled YubiKey on a new machine
  keygen ...  ssh-keygen drop-in that prefers an inserted YubiKey
EOF
  ;;
esac
