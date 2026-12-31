# agenix secrets and the post-quantum migration

This repo encrypts secrets with [agenix](https://github.com/ryantm/agenix).
This page explains how secrets are encrypted and decrypted, how far the move to
post-quantum encryption has gone, and how to run the suremac pilot and the
rollout after it.

## How secrets work here

- `secrets/secrets.nix` lists the recipients, meaning public keys, for each
  `secrets/*.age` file.
- Each host decrypts its secrets during activation. It uses the private keys
  listed in `age.identityPaths` and writes the results to `/run/agenix/<name>`.
- NixOS hosts do not set `age.identityPaths`, so agenix uses their SSH host keys
  by default. suremac sets it to `~/.ssh/id_ed25519` plus the post-quantum
  identity described below.
- On suremac, agenix runs as the launchd daemon `org.nixos.activate-agenix`
  with the age binary from `config.age.ageBin` (age 1.4.0 at the current pin).

To edit a secret, run the repo's agenix from `secrets/`:

```sh
cd secrets
nix run ..#agenix -- -e <name>.age
```

Without `-i`, agenix tries `~/.ssh/id_rsa` and `~/.ssh/id_ed25519`. With `-i`,
it uses only the identities you name. Secrets with a post-quantum recipient need
`-i` (see [Edit a post-quantum secret](#edit-a-post-quantum-secret)).

## Why we are moving to post-quantum encryption

Every recipient used to be an `ssh-ed25519` key, which relies on X25519. This
repo is public, so anyone can copy today's ciphertext and decrypt it later if
X25519 is ever broken. That is a "harvest now, decrypt later" attack.

age 1.3 and later support hybrid post-quantum recipients (`age1pq1…`, ML-KEM-768
combined with X25519). A file stays secure as long as either half holds.

Three rules shape the migration:

1. **age refuses to mix post-quantum and classic recipients in one file.** Every
   host that reads a secret needs its post-quantum identity in place before
   that secret is re-encrypted.
2. **Rotate a value only after its file is post-quantum.** A new value encrypted
   to a classic key is published under the weaker key. Each secret can be
   rotated as soon as its own file is migrated.
3. **Git history keeps the old ciphertext.** Re-encrypting protects future
   commits only. Every past version of every secret is still in public history,
   encrypted to classic keys. Rotation fixes this for credentials that a
   provider can revoke. It cannot fix it for content that has no new value (see
   [What rotation cannot fix](#what-rotation-cannot-fix)).

## Status

| Step | State |
| --- | --- |
| Remove unused secrets | Done (PR #104) |
| Replace the shared GPG signing key with SSH keys | Done (PR #122, [ssh-signing](ssh-signing.md)) |
| suremac pilot: post-quantum identity and one canary secret | In progress (PR #127) |
| Remaining suremac-only secrets, then rotate them | Next |
| Other hosts and shared secrets | Not started (see [Rollout plan](#rollout-plan)) |

The pinned agenix works without upstream changes. Its CLI passes each recipient
to age as `--recipient`, and its module passes each identity as `-i`. Upstream
PR [ryantm/agenix#468](https://github.com/ryantm/agenix/pull/468) adds
`agenix --keygen` and an `age.requirePostQuantum` guard. Adopt it when it lands,
but the migration does not depend on it.

## The suremac pilot

The pilot moves one secret, `t3code-speech-words-work.age` (the T3 Code voice
dictionary), to a post-quantum identity. Its content is low sensitivity. If the
T3 merge step cannot read it, T3 keeps its existing dictionary.

The pilot still carries an availability risk for every suremac secret. From the
first switch, agenix needs the identity file to decrypt the canary, and one
failed decryption stops the whole run (see
[When decryption fails](#when-decryption-fails)).

What changed:

- `~/.config/age/suremac-pq.key` holds suremac's post-quantum identity, created
  with `age-keygen -pq` and mode `0600`. It is not managed by Nix and is not in
  the repo.
- `secrets/secrets.nix` defines `suremac-pq-key`, the public `age1pq1…`
  recipient. `t3code-speech-words-work.age` is encrypted only to it.
- `age.identityPaths` in `flakes/hosts/suremac/configuration.nix` lists
  `~/.ssh/id_ed25519` and the new key. The stale `~/.ssh/id_rsa` entry was
  removed because that file does not exist.
- `secrets/recreate-secrets.sh` accepts `AGENIX_IDENTITY`, stops before opening
  your editor when decryption fails, and reports failed saves instead of
  claiming success.

### Back up the identity before you merge

If `~/.config/age/suremac-pq.key` is lost, suremac's agenix run fails and every
suremac secret disappears at the next reboot. Store a copy in your password
manager before merging the pilot. To recover without the backup, create a new
identity and re-enter each migrated value.

### Key custody

The identity is readable by any process running as `chris`, including coding
agents. That matches `~/.ssh/id_ed25519`, which already decrypts every suremac
secret, so the pilot does not widen access. `owner` and `mode` on
`/run/agenix/*` already do not isolate secrets from `chris` today, because
`~/.ssh/id_ed25519` decrypts them too, and the migration does not change that.
Anyone who can read the identity can decrypt the files in the repo directly.

### Switch and verify

suremac also updates itself from `main` (`flakes/hosts/suremac/self-update.nix`),
so a merged pilot can activate without a manual switch. Check that the identity
is in place before merging.

1. Confirm the identity decrypts the canary. Run from the repo root:

   ```sh
   (cd secrets && nix run ..#agenix -- -d t3code-speech-words-work.age \
     -i ~/.config/age/suremac-pq.key) | shasum -a 256
   ```

   Expected: a hash and no error. Do not merge or switch if this fails.

2. Note the current generation, then switch:

   ```sh
   readlink /run/agenix
   nh darwin switch . --hostname suremac
   ```

   A successful `self-update` run does not prove agenix succeeded, because
   launchd runs `org.nixos.activate-agenix` asynchronously. Step 3 is the
   authoritative check.

3. Confirm that the new agenix script ran and succeeded:

   ```sh
   script=$(grep -o '/nix/store/[^ <"]*activate-agenix-start' \
     /Library/LaunchDaemons/org.nixos.activate-agenix.plist)
   grep -c suremac-pq.key "$script"
   launchctl print system/org.nixos.activate-agenix | grep -E 'last exit code|job state'
   readlink /run/agenix
   ```

   Expected: a count of at least `1`, `last exit code = 0`, `job state =
   exited`, and a generation number higher than in step 2. launchd starts the
   daemon asynchronously, so repeat the check if the job is still running.

   Do not use the canary's content to verify. The plaintext did not change, so
   an old generation would pass that check too.

### When decryption fails

On suremac, the agenix script runs with `set -e`. It decrypts every secret into
a new generation and links `/run/agenix` to it only after all of them succeed.
If one secret fails:

- `/run/agenix` keeps pointing at the previous generation, so existing secrets
  keep working until the next reboot.
- launchd restarts the daemon, which fails the same way until the cause is
  fixed.
- After a reboot, `/run/agenix` is missing, so every suremac secret is missing.

NixOS hosts behave differently. Activation continues past a failed secret and
links the new generation anyway, so `/run/agenix` immediately loses that secret
and the previous generation is deleted.

To recover on suremac, restore the identity file from your backup, or revert
the pilot commit and switch again.

## Edit a post-quantum secret

Pass the post-quantum identity with `-i`:

```sh
cd secrets
nix run ..#agenix -- -e t3code-speech-words-work.age -i ~/.config/age/suremac-pq.key
```

To use the pre-filled editor wrapper:

```sh
AGENIX_IDENTITY=~/.config/age/suremac-pq.key \
  ./secrets/recreate-secrets.sh t3code-speech-words-work.age
```

Without `AGENIX_IDENTITY`, the script cannot decrypt a post-quantum secret and
stops before opening your editor, leaving the file unchanged.

`agenix -c` checks recipients and rejects `age1pq1…` keys, so it fails on
post-quantum secrets. Nothing in CI runs it.

## Move a secret to post-quantum recipients

1. In `secrets/secrets.nix`, replace the secret's classic recipients with the
   post-quantum ones.
2. Re-encrypt the file without changing its content. Use an identity that can
   read the current file:

   ```sh
   cd secrets
   EDITOR=: nix run ..#agenix -- -e <name>.age -i ~/.ssh/id_ed25519
   ```

   `EDITOR=:` matters. Plain `agenix -e` skips re-encryption when the content
   did not change, so the file would keep its old recipients.
3. Check the header: `sed -n 2p <name>.age` should start with
   `-> mlkem768x25519`.

Do not use `agenix -r` during the migration. It works through every secret in
order and stops at the first one the identity cannot decrypt, leaving earlier
files rewritten and later files untouched.

## What rotation cannot fix

Some secrets are content, not credentials a provider can revoke. Rotating them
changes nothing for the copies already in git history:

- `t3code-speech-words-work.age` (voice dictionary)
- `opencode-sure-stack-context.age` (work context)
- `suremac-kubeconfig-eks.age` (cluster endpoints and CA data; the access
  tokens come from AWS SSO and are not stored in it)
- The Telegram IDs in `thorny/zeroclaw-env.age`

For these, the migration protects future edits only.

## Rollout plan

1. **suremac-only secrets.** After the canary survives a switch and a reboot,
   move each remaining secret whose only recipient is `suremac-key`, using
   [Move a secret to post-quantum recipients](#move-a-secret-to-post-quantum-recipients).
   Then rotate the revocable ones (API keys and tokens) and revoke the old
   values at each provider.
2. **Prune dead recipients.** Remove keys in `systems-keys` for hosts that no
   longer exist before migrating shared secrets. A shared secret cannot move to
   post-quantum while it still lists a host that will never get an identity.
3. **Other hosts.** Create an identity on each host at a root-only path, such as
   `/var/lib/agenix/pq.key` with mode `0400`, and back it up. Keep the SSH host
   key in the list, because setting `age.identityPaths` replaces the default
   instead of adding to it:

   ```nix
   age.identityPaths = [
     "/etc/ssh/ssh_host_ed25519_key"
     "/var/lib/agenix/pq.key"
   ];
   ```

   Write the paths as strings so the key files never enter the Nix store.
   Deploy this to each host before any of its secrets are re-encrypted. Confirm
   that each host's `config.age.ageBin` is age 1.3 or later.
4. **Shared secrets.** Re-encrypt a shared secret only after every host that
   reads it has its identity deployed. Include `suremac-pq-key` as a recipient
   so you can still edit the secret from suremac. thorny, trainwreck and suremac
   deploy themselves from `main`, so merge the identity change, confirm it is
   live, and only then merge the re-encrypted secret. Then rotate it.
5. **Lock it in.** When agenix#468 lands, bump agenix and enable
   `age.requirePostQuantum`.
