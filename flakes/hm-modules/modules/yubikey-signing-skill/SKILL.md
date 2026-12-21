---
name: yubikey-signing
description: >-
  Use when the user asks to sign a commit or PR with their YubiKey ("sign that
  with my yubi", "YubiKey-sign the PR commit"). Runs `yubikey-signing sign`;
  the user approves by touching the key.
---

# YubiKey commit signing

`yubikey-signing sign` re-signs one commit with the inserted YubiKey. You run it; the user approves by touching the key. It needs no PIN, so never ask for one.

## Steps

1. **Finish the commit first.** Content, message, rebase, and checks come before signing. Any later rewrite drops or replaces the signature.
2. **Name the commit.** git signs `HEAD` of the current checkout (no revision argument). jj takes a revision and defaults to `@`, or `@-` when `@` is empty. Note its short ID and subject.
3. **Sign.** Tell the user which commit you're signing (short ID and subject) and to touch the key when it blinks. Then run, in the repository:

   ```sh
   yubikey-signing sign [REV]
   ```

   It blocks until the touch and prints `Signed <id>`.
4. **Push only if the user asked.** git: `git push --force-with-lease`. jj: push as usual. Do not rewrite the commit after signing.

## Failures

- `isn't set up on this machine`: the user needs `yubikey-signing enroll` (new key) or `restore` (enrolled elsewhere).
- More than one YubiKey inserted: ask the user to remove one.
- No touch in time: offer one retry, then stop.
