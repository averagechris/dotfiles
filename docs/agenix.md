# agenix secrets and the post-quantum migration

This repo encrypts secrets with [agenix](https://github.com/ryantm/agenix).
This page explains how secrets are encrypted and decrypted, how far the move to
post-quantum encryption has gone, and how to run the suremac pilot.

## How secrets work here

- `secrets/secrets.nix` lists the recipients, meaning public keys, for each
  `secrets/*.age` file.
- Each host decrypts its secrets during activation. It uses the private keys
  listed in `age.identityPaths` and writes the results to `/run/agenix/<name>`.
- NixOS hosts decrypt with their SSH host key. suremac decrypts with
  `~/.ssh/id_ed25519`, plus the post-quantum identity described below.
- On suremac, agenix runs as the launchd daemon `org.nixos.activate-agenix`. It
  uses the age binary from `config.age.ageBin`, which is age 1.4.0 at the
  current pin.

To edit a secret, run the repo's agenix from `secrets/`:

```sh
cd secrets
nix run ..#agenix -- -e <name>.age
```

Without `-i`, agenix tries `~/.ssh/id_rsa` and `~/.ssh/id_ed25519`. Pass `-i`
for a secret that uses a post-quantum recipient (see
[Edit a post-quantum secret](#edit-a-post-quantum-secret)).

## Why we are moving to post-quantum encryption

Every recipient used to be an `ssh-ed25519` key, which relies on X25519. This
repo is public, so anyone can copy today's ciphertext and decrypt it later if
X25519 is ever broken. That is a "harvest now, decrypt later" attack. The
December 2026 NSA advisory raised concern that 256-bit curves could weaken
sooner than expected.

age 1.3 and later support hybrid post-quantum recipients (`age1pq1…`, ML-KEM-768
combined with X25519). A file stays secure as long as either half holds. The age
project's guidance is to stop encrypting new data to SSH keys.

Two rules shape the migration:

1. **age refuses to mix post-quantum and classic recipients in one file.** Every
   host that reads a secret needs its post-quantum identity in place before
   that secret is re-encrypted.
2. **Rotate values only after re-encryption.** A secret value that is rotated
   but still encrypted to a classic key gets published under the weaker key.
   The order is: move each secret to post-quantum recipients, then rotate every
   value.

## Status

| Step | State |
| --- | --- |
| Remove unused secrets | Done (PR #104) |
| Replace the shared GPG signing key with SSH keys | Done (PR #122, [ssh-signing](ssh-signing.md)) |
| suremac pilot: post-quantum identity and one canary secret | This change |
| Remaining suremac-only secrets | After the pilot works |
| Other hosts and shared secrets | Not started (see [Rollout plan](#rollout-plan)) |
| Rotate every secret value | After all secrets are post-quantum |

The pinned agenix works without upstream changes. Its CLI passes each recipient
to age as `--recipient`, and its module passes each identity as `-i`. Upstream
PR [ryantm/agenix#468](https://github.com/ryantm/agenix/pull/468) adds
`agenix --keygen` and an `age.requirePostQuantum` guard. Adopt it when it lands,
but the migration does not depend on it.

## The suremac pilot

The pilot moves one low-risk secret, `t3code-speech-words-work.age` (the T3 Code
voice dictionary), to a post-quantum identity. If it breaks, voice transcription
loses some custom words. No credentials are affected.

What changed:

- `~/.config/age/suremac-pq.key` holds suremac's post-quantum identity, created
  with `age-keygen -pq` and mode `0600`. It is not managed by Nix and is not in
  the repo.
- `secrets/secrets.nix` defines `suremac-pq-key`, the public `age1pq1…`
  recipient. `t3code-speech-words-work.age` is encrypted only to it.
- `age.identityPaths` in `flakes/hosts/suremac/configuration.nix` lists
  `~/.ssh/id_ed25519` and the new key. The stale `~/.ssh/id_rsa` entry was
  removed because that file does not exist.

### Back up the identity

If `~/.config/age/suremac-pq.key` is lost, suremac can no longer decrypt any
secret moved to it. Store a copy in your password manager before migrating
anything beyond the canary. You can recover from a lost key by creating a new
one and re-entering each secret value, but that is slow.

### Switch and verify

1. Confirm the identity exists and decrypts the canary. Run from the repo root:

   ```sh
   (cd secrets && nix run ..#agenix -- -d t3code-speech-words-work.age \
     -i ~/.config/age/suremac-pq.key) | head -c 40; echo
   ```

   Expected: the start of a JSON array. Do not switch if this fails.

2. Switch:

   ```sh
   nh darwin switch . --hostname suremac
   ```

3. Confirm agenix succeeded and the canary is in place:

   ```sh
   launchctl print system/org.nixos.activate-agenix | grep 'last exit code'
   head -c 40 /run/agenix/t3code-speech-words-work; echo
   ```

   Expected: `last exit code = 0` and the same JSON as step 1.

### When decryption fails

agenix decrypts all secrets into a new generation and links `/run/agenix` to it
only after every secret succeeds. If one secret fails:

- `/run/agenix` keeps pointing at the previous generation, so existing secrets
  keep working until the next reboot.
- launchd restarts the daemon, which fails the same way until the cause is
  fixed.
- After a reboot, `/run/agenix` is empty, so every suremac secret is missing.

To recover, restore the identity file from your backup, or revert the pilot
commit and switch again.

## Edit a post-quantum secret

When you pass `-i`, agenix stops trying its default SSH keys, so name the
post-quantum identity:

```sh
cd secrets
nix run ..#agenix -- -e t3code-speech-words-work.age -i ~/.config/age/suremac-pq.key
```

`agenix -r` re-encrypts every secret, including ones suremac cannot read, so
avoid it during the migration. Re-encrypt one file at a time with `-e`.

`secrets/recreate-secrets.sh` calls `agenix -d` without `-i`, so it shows an
empty value for post-quantum secrets. Update it before the rotation step.

## Rollout plan

1. **suremac-only secrets.** After the canary survives a switch and a reboot,
   move the other secrets whose only recipient is `suremac-key`.
2. **Other hosts.** Create an identity on each host at a root-only path, such as
   `/var/lib/agenix/pq.key` with mode `0400`, and add it to that host's
   `age.identityPaths`. Deploy that change to each host before any of its
   secrets are re-encrypted.
3. **Shared secrets.** Re-encrypt each shared secret only after every host that
   reads it has its identity deployed. thorny and trainwreck deploy themselves
   from `main`, so merge the identity change, confirm it is live, and only then
   merge the re-encrypted secret.
4. **Rotate.** Generate new values for every secret, encrypt them to the
   post-quantum recipients, and revoke the old values at each provider.
5. **Lock it in.** When agenix#468 lands, bump agenix and enable
   `age.requirePostQuantum`.
