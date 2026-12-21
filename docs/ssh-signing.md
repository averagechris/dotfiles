# SSH commit signing

Git and jj sign commits and release tags with a per-machine SSH key. This
replaced the shared GPG key that used to live in agenix, so no signing key is
stored in this repository.

## How it works

`flakes/hm-modules/modules/signing.nix` (`dotfiles.signing.enable`, on by
default):

- On first Home Manager activation, creates `~/.ssh/commit_signing`, an
  RSA-4096 key with no passphrase. It never overwrites an existing key.
- Sets git to `gpg.format = ssh` with `user.signingkey` pointing at the public
  key, and signs commits by default.
- Sets jj to `signing.backend = "ssh"` with the same key and
  `signing.behavior = "own"`.
- Removes any `user.signingkey` left in `~/.gitconfig` by the old GPG module.
  Git reads that file after the Home Manager config, so a stale GPG key ID
  there would break SSH signing.
- Writes `~/.ssh/allowed_signers` on every activation, trusting this machine's
  key for the emails in `dotfiles.signing.emails`. Git needs this for
  `git verify-tag` (used by `jj tag-push`) and `git log --show-signature`.

RSA-4096 is a hedge against the December 2026 concerns about 256-bit curves
(Ed25519 and P-256). Switch to a post-quantum SSH key type once GitHub accepts
one for signing.

The key has no passphrase, so signing never prompts. It is as protected as the
machine's SSH login keys: by full-disk encryption and file permissions.

## New machine

1. Activate Home Manager. The activation prints the command to run next.
2. Register the key on GitHub as a signing key:

   ```bash
   gh ssh-key add ~/.ssh/commit_signing.pub --type signing \
     --title "$(hostname -s) commit signing"
   ```

   `gh` needs the `admin:ssh_signing_key` scope. Add it with
   `gh auth refresh -s admin:ssh_signing_key`.
3. Check a commit: `git log --show-signature -1` locally, and look for
   "Verified" on GitHub after pushing.

## Retiring a machine or rotating a key

Delete the key from GitHub (Settings → SSH and GPG keys). Commits GitHub
already verified stay verified. To rotate, delete `~/.ssh/commit_signing*`,
re-activate, and register the new public key.

## YubiKey signing

A YubiKey can hold an SSH signing key that needs a touch for every
signature. That gives a change a signature proving someone held the key,
which a reviewer or CI check can require. On suremac, every interactive
commit also signs with the YubiKey while one is plugged in.

`dotfiles.signing.yubikey.enable` (on for suremac) installs `ykman` and
`yubikey-signing` (`flakes/hm-modules/modules/yubikey-signing.sh`). The script
assumes this module: it gets `ssh-keygen` from Nix's OpenSSH and expects `gh`
on PATH.

`enroll` creates one resident `ed25519-sk` key per YubiKey (application
`ssh:git-signing`, touch only) at `~/.ssh/id_ed25519_sk_yk_<serial>` and
registers it on GitHub as a signing key. Creating the key needs the YubiKey's
FIDO2 PIN; signing with it needs only a touch.

`enroll` also saves `id_ed25519_sk_yk_<serial>.attestation` and `.challenge`.
The attestation is the YubiKey's certificate that the key was made on genuine
hardware; it can only be captured when the key is created. An allowlist of
signing keys can require it. It proves a genuine YubiKey, not which unit, and
it contains the key's credential ID, so treat a lost YubiKey as usable for
signing until its key is off every allowlist.

GitHub marks the YubiKey key and the software key as plain "Verified". To tell
them apart, a verifier must check the raw SSH signature against a list of
known `sk-ssh-ed25519@openssh.com` keys and require the user-present flag
(`0x01`). Anyone holding a `gh` token with `admin:ssh_signing_key` can add a
software key to GitHub, so a verifier shouldn't trust GitHub's key list.

| Command | What it does |
| --- | --- |
| `yubikey-signing enroll` | Sets a FIDO2 PIN if missing, creates the key with its attestation, registers it on GitHub, lets a touch approve sudo on this machine, and turns off one-time-code typing over USB. Run once per YubiKey, including the backup; rerunning only does the missing steps. |
| `yubikey-signing sign [REV]` | Signs the latest commit with the YubiKey. jj: `@-` when `@` is empty, else `@`, or `REV`; unsigned earlier commits are signed with the usual key first so the push can't rebase away the YubiKey signature. git: `commit --amend --only`, so staged changes stay out. Says when to touch the key. |
| `yubikey-signing restore` | Recreates the key file from the YubiKey on a new machine. |
| `yubikey-signing keygen ...` | `ssh-keygen` drop-in used as git's and jj's signing program. |

### Signing from an agent

The module installs a `yubikey-signing` agent skill for OpenCode, Codex, and
Claude Code. Asked to sign a commit with the YubiKey, the agent names the
commit, runs `yubikey-signing sign`, and the user touches the key. `sign`
unsets `SSH_AUTH_SOCK` so ssh-keygen talks to the YubiKey rather than an
agent. The touch is the only gate, so check the commit ID the agent names
before touching.

### Automatic YubiKey signing

With the option on, `gpg.ssh.program` and jj's
`signing.backends.ssh.program` point at `yubikey-signing keygen`. For each
`ssh-keygen -Y sign`, it swaps in the YubiKey key when both hold:

- a key is enrolled on this machine and its YubiKey is inserted
  (`ioreg -p IOUSB` on macOS first, so it costs about 20 ms when none is
  plugged in), and
- the process has a terminal (`/dev/tty`) and no agent or CI marker
  (`AI_AGENT`, `AGENT`, `CLAUDECODE`, `OPENCODE`, `CODEX_THREAD_ID`,
  `CODEX_SANDBOX`, `CODEX_CI`, `CI`). Most agents have no terminal; Codex PTY
  tools do, hence the env check. `YUBIKEY_SIGNING_AUTO=0` turns it off.

Explicit YubiKey keys, such as `yubikey-signing sign`, pass through unchanged.

jj would otherwise ask for a touch on every rewrite, so the option sets
`signing.behavior = "drop"` and `revsets.git-sign-on-push = "~signed() &
mine()"`. jj signs unsigned commits at `jj git push`, one touch per commit.
Commits stay unsigned locally until pushed. A rebase after
`yubikey-signing sign` drops that signature, so sign last. `jj ship --tag`
tags the commit the bookmark points at after the push, and `jj tag-push`
treats `drop` plus a sign-on-push revset as signing enabled.

Home Manager activation adds every `~/.ssh/id_ed25519_sk_yk_*.pub` to
`allowed_signers`, so local signature checks trust both YubiKeys.

FIDO2 keys only support Ed25519 and P-256, so YubiKey signatures don't get the
RSA-4096 hedge. They prove someone held an enrolled key. They don't prove
which machine signed. macOS's `/usr/bin/ssh-keygen` can't use security keys
(`No FIDO SecurityKeyProvider specified`), so the module uses Nix's OpenSSH.

### Moving from the two-key setup

Before December 21, 2026, `enroll` made two keys per YubiKey: a PIN key
(`id_ed25519_sk_yk<serial>`, `ssh:git-signing`, `verify-required`) and a
touch key (`id_ed25519_sk_yk<serial>_daily`, `ssh:git-signing-daily`), with
no attestation. To move a YubiKey to the single key:

1. Run `yubikey-signing enroll` with that YubiKey plugged in. When ssh-keygen
   offers to overwrite the existing `ssh:git-signing` key, answer `y`: that
   replaces the old PIN key on the YubiKey.
2. Delete the old files: `rm ~/.ssh/id_ed25519_sk_yk<serial>{,.pub,_daily,_daily.pub}`.
3. Remove the old keys from GitHub (Settings → SSH and GPG keys) and from any
   allowlist. Optionally free the old touch key's slot: run
   `ykman fido credentials list`, copy the Credential ID on the
   `ssh:git-signing-daily` row, and pass it to
   `ykman fido credentials delete`. ykman matches only credential IDs, so
   the application name finds nothing.
4. Switch Home Manager so `allowed_signers` drops the old keys.

### sudo with a YubiKey touch

On suremac, nix-darwin adds Yubico's `pam_u2f` to `/etc/pam.d/sudo_local`
as `sufficient`, so touching an enrolled YubiKey replaces the sudo password.
With no key registered, sudo asks for the password as usual (`nouserok`).
`enroll` registers each YubiKey with `pamu2fcfg -o pam://yubikey-signing`,
keeps its line in `~/.config/Yubico/u2f_keys.d/<serial>`, and rebuilds
`~/.config/Yubico/u2f_keys` from those. The registration is per machine:
on a new machine, run `restore`, then `enroll` again.

A blinking key can now mean sudo, not just signing, so only touch it when
you started something that needs it. An agent's `sudo` waits for a touch
the same way.

Before the first switch with this, keep a root shell open (`sudo -s`) in
another terminal in case the PAM line fails to load.

`enroll` starts with `ykman config usb --disable OTP`, so a stray touch no
longer types a one-time code. Left on, a touch before the PIN prompt types the
code and Enter into it, which counts as a wrong PIN. NFC still offers it.
`enroll` checks again afterward and stops if OTP is still on.

### Backup YubiKey and a stolen laptop

Keep one enrolled YubiKey away from the laptop, for example at home. Enroll it
while you have it in hand with `yubikey-signing enroll`. Also register it
as a security key or MFA device everywhere the main YubiKey is one, or it
can't get you back in.

If the laptop is stolen, assume the thief has the laptop's YubiKey and can
sign with it. From another machine, sign in with the backup and:

1. On GitHub, delete the lost YubiKey's signing key, the laptop's
   `commit signing` and SSH keys, and its security key. Revoke the GitHub CLI
   under Settings → Applications, and sign out other sessions.
2. Remove the lost YubiKey's key from every signing allowlist, and the
   YubiKey from every other account that uses it for MFA.
3. Lock or wipe the laptop remotely.
4. On the new machine, plug in the backup and run `yubikey-signing restore`.

## Servers

Hosts that never make signed commits set
`home-manager.users.chris.dotfiles.signing.enable = false;` so they do not
create an unused key. See [nixos.md](nixos.md).

## History

Until December 2026 the repo shipped one GPG private key to every host through
agenix. It was replaced because the encrypted key sat in a public repo, was
encrypted to hosts that never used it, and needed gpg-agent workarounds. The
old GPG key must be removed from GitHub (and revoked) once every machine signs
with SSH: the encrypted private key is still in git history, and anyone who
later obtains one of the old host keys could decrypt it.
