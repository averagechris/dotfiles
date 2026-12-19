---
name: yubikey-signing
description: >-
  Use when the user asks to sign a commit or PR with their YubiKey ("sign that
  with my yubi", "YubiKey-sign the PR commit"). Signs with the PIN key through
  `yubikey-signing sign`; the user enters the PIN in a private prompt and
  touches the key. Never ask for the PIN in chat.
---

# YubiKey commit signing

`yubikey-signing sign` re-signs one commit with the inserted YubiKey's PIN key. Only the user can finish it: they enter the PIN and touch the key. Never ask for, type, echo, or log the PIN.

## Steps

1. **Finish the commit first.** Content, message, rebase, and checks come before signing. Any later rewrite drops or replaces the signature.
2. **Name the commit.** git signs `HEAD` of the current checkout (no revision argument). jj takes a revision and defaults to `@`, or `@-` when `@` is empty. Note its short ID and subject.
3. **Get the PIN.**
   - If a private secret prompt is available (T3 Code's `request_secret`), request it with `delivery: "file"`, label `YubiKey PIN`, and a reason that names the commit, such as: "Sign `abc1234` 'fix: …' with your YubiKey. After you submit, wait for the key to blink, then touch it." Use the returned path only in the next command.
   - Otherwise, ask the user to run `yubikey-signing sign` in their own terminal and stop.
4. **Sign.** The command blocks until the touch, so tell the user to touch the key when it blinks before you run it. Then run, in the repository:

   ```sh
   YUBIKEY_SIGNING_PIN_FILE=<path> yubikey-signing sign [REV]
   ```

   The helper deletes the PIN file once read and prints `Signed <id>`.
5. **Push only if the user asked.** git: `git push --force-with-lease`. jj: push as usual. Do not rewrite the commit after signing.

## Failures

- `no terminal to ask for the PIN`: the PIN file was not passed. Go back to step 3.
- `isn't set up on this machine`: the user needs `yubikey-signing enroll` (new key) or `restore` (enrolled elsewhere).
- More than one YubiKey inserted: ask the user to remove one.
- Wrong PIN or no touch in time: offer one retry with a fresh prompt, then stop. The key locks after 8 wrong PINs; unplugging it resets the 3-in-a-row limit.
