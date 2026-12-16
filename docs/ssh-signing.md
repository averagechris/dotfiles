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
