# tracy-xps

This Dell XPS 13 9310 2-in-1 runs KDE Plasma on Wayland. Helium opens web links.
Firefox is available for sites that need another browser. LibreOffice handles
documents. Plasma provides the file manager, PDF viewer and photo viewer.

Tracy can open **Signal Desktop** from the Plasma application launcher and
link it to her phone. NixOS updates Signal with the system, so she can skip
installing a second copy from Discover.

## Before handing it over

1. Keep the existing encrypted installation. Verify the backup and compare
   `lsblk -f` with [hardware.nix](../flakes/hosts/tracy-xps/hardware.nix) before
   staging a release. Root and swap share the encrypted LVM volume. Preserve
   the installed system's `24.11` state version.
2. Keep `chris` as the local administrator. The standard account `tracy` uses
   UID 1100 to avoid reusing old home directory owners. Passwords stay on
   the machine. Set a password with `sudo passwd tracy` if needed. Check for
   old accounts, home directories, saved credentials and previous boot
   generations separately. Switching desktops does not erase them.
3. Build the reviewed configuration. To stage a local build on the laptop,
   run `sudo nixos-rebuild boot --flake .#tracy-xps` from its updated checkout.
   OpenSSH stays disabled. Keep the disk passphrase available and test
   the administrator login locally. The timer starts on first boot.
   It can fetch this target once the PR lands on `main`.
4. Test a cold boot. Enter the existing disk passphrase at the graphical
   Breeze prompt. Press Esc to see boot messages if needed. Sign in with
   the account password to unlock KWallet. Test password unlock after suspend.
   The 2-in-1's Goodix reader (27c6:532d) did not appear in fprintd with
   the standard 9310 driver. Fingerprint login is disabled. Check tablet
   rotation and touch input at the panel's native 3840×2400, 60 Hz and
   200% scale.
5. Pin Helium to the panel and remove any unwanted shortcuts. Check display
   scaling with the user. Open a link from a document, join a video call,
   test driverless printing and set up any permanent printer queues as root,
   then close and reopen the lid and check Wi-Fi and sound.
   Agree on a backup destination and test restoring a file.

## Boot menu and disk unlock

Hold Space during startup to open the generation menu. On the built-in
display, check that you can read the entries and use the arrow keys to
highlight an older generation. Return to the newest one and press Enter.

The menu requests UEFI mode 0 (80 columns by 25 rows). The firmware
controls the actual text size. If the menu is still tiny, press Shift+R
to clear any saved override. Press lowercase r to cycle through other
supported modes. The selection persists across boots.

Breeze masks the disk passphrase by default. Press **F2** to show or hide
it. Try **Fn+F2** if F2 controls the volume. The hint below the field shows
what the next press will do. Plymouth's script interface has no mouse or
touch events, so the hint works by keyboard only.

Test with dummy input first. Reveal it, edit it, then press F2 again and
check that the dots return. Reveal it again and press Esc twice to check
that it stays masked when you return from the text view. Press Ctrl+U to
clear the field. After a failed attempt, check that the new prompt starts
masked. Unlock normally.

This host builds Plymouth without debug tracing because its text renderers
can log displayed text. Neither `plymouth.debug` nor Ctrl+V can enable
tracing on this build. When updating Plymouth or Breeze, retest F2 on the
built-in keyboard and check the text fallback before handing it over.

## Install apps in Discover

Sign in as Tracy, connect to Wi-Fi and open **Discover**. Search for an
app, check the publisher and permissions, then choose the Flathub source
and click **Install**. Apps installed this way belong to Tracy and need
no administrator password. Use **Discover → Updates** to update them.
The NixOS update timer handles system software separately.

If the catalog is empty on first login, wait five minutes and reopen
Discover. The setup service retries while Tracy is signed in. Check
`flatpak remotes --user` for `flathub` and inspect
`journalctl --user -u tracy-flathub -b` if it is missing. To verify the
setup, install an app, launch it from Plasma and remove it in Discover.

## Time zone

Plasma uses KDE's GeoIP service to estimate the time zone from the network's
public IP. The first boot keeps Eastern time until a zone is detected or
selected. After connecting to a new unmetered network, allow up to five
minutes. A VPN, hotspot or inaccurate IP location can prevent a useful result.

For a manual override, open **System Settings → Background Services**, turn
off **Location-based System Time Zone**, and apply. If it still says
**Running**, click **Stop Service** (the pause icon). Then choose the zone in
**Date & Time → Time Zone**. Leave automatic clock synchronization on. Turn
the background service back on and click **Start Service** if needed to
resume detection.

Automatic zone changes need no prompt. Plasma's Date & Time panel also
requests clock and network time permissions. Tracy can authorize those
with her own password in an active local session. Verify that the selected
zone survives a restart with detection off, then test detection on another
network.

## Update manually over SSH

After [enrolling the XPS](#enroll-once-on-the-xps), run
`ssh -t chris@tracy-xps 'tracy-update'` to stage the latest `main` for the
next restart. Only the XPS's `chris` account gets this command. It uses
`nh` on the laptop without a local checkout. Enter your administrator
password if prompted.

From a shell on the XPS, use `tracy-update build` to build without
activating, `tracy-update boot` to stage, or `tracy-update switch` to
activate immediately. Prefer staging while Tracy is working. Switching
can restart services and interrupt SSH. None of these commands reboots
the laptop.

## Release an update

Updates only need outbound internet access. They follow the locked configuration
on `main`. Anyone who can merge changes there can run code as root on this
laptop. Review the host and shared inputs before merging the PR.

```sh
nix flake check --no-build --all-systems ./flakes/hosts/tracy-xps
nh os build . --hostname tracy-xps
```

Run the build on x86_64 Linux or with a compatible builder. Merge browser
and system fixes promptly.
Helium follows the repository's [package pin](helium.md). The laptop never
updates the lock file itself.

Every six hours, with up to 15 minutes of jitter, NixOS checks the release
while plugged in. A missed timer can run after startup. A battery skip or
network failure waits for the next run. A successful change sets the next
boot entry and prompts in Plasma, including at login if nobody was signed in.
The laptop never restarts itself. Restart to apply browser fixes too.

## Verify and recover

From a root console on AC power, run `systemctl start nixos-upgrade` and
check `journalctl -u nixos-upgrade -b`. Test a changed release while signed
in and check for one notification. Repeating the same release should stay
quiet. Check `systemctl --user status tracy-xps-update.path` from Plasma.
After restart, compare `readlink -f /run/current-system` with
`readlink -f /nix/var/nix/profiles/system`.

If a release breaks startup, hold Space during boot and choose the previous
generation. Stop the timer with `systemctl stop nixos-upgrade.timer` and
publish a tested revert before retrying. The boot menu keeps up to five
entries. Garbage collection removes old generations after 14 days.

## Firmware

The laptop automatically refreshes firmware metadata through fwupd. Open
**Discover → Updates** in Plasma to review available device updates. Plug in
power and save work before selecting an update. Follow any restart prompt.
Some changes require administrator approval. Firmware installation stays
manual and separate from the automatic NixOS updates.

Compare `fwupdmgr get-updates` with Dell's support page for the **9310
2-in-1**. This machine reports system ID `09FF`. The Linux firmware catalog
only offered BIOS 2.7.0 when Dell already listed
[2.36.0 for the convertible](https://www.dell.com/support/home/en-us/drivers/driversdetails?driverid=0FNGF).
The standard 9310 uses a different image. Verify the downloaded file against
Dell's SHA-256 and read the release notes before flashing. Use AC power,
keep the disk passphrase handy and test a full boot between BIOS and OS
changes. Handle Secure Boot key changes separately.

## If the desktop lags

Compare the same scrolling and video playback on AC and battery. Check
`powerprofilesctl get`, `free -h`, `swapon --show` and `journalctl -k -b`
for memory pressure, throttling or GPU resets. In Helium, check
`chrome://gpu` for hardware compositing and `chrome://media-internals` for
the active decoder during playback. Check firmware with `fwupdmgr get-updates`
during maintenance. If only the internal display stutters, compare one boot
with `i915.enable_psr=0` in the boot editor before changing any defaults.

## Remote support

Tailscale stays off until local setup. Use Tailscale SSH from a personal
device signed into the same tailnet as the support user. The XPS needs
to be awake, online and past disk unlock. OpenSSH stays off.

### Set the policy first

In **Access controls**, merge these entries into the existing policy.
Replace `owner@example.com` with your actual Tailscale login. Keep the
tag exclusive to this laptop.

```json
{
  "tagOwners": { "tag:tracy-xps": ["owner@example.com"] },
  "grants": [
    { "src": ["owner@example.com"], "dst": ["tag:tracy-xps"], "ip": ["tcp:22"] }
  ],
  "ssh": [
    {
      "action": "check",
      "src": ["owner@example.com"],
      "dst": ["tag:tracy-xps"],
      "users": ["chris"]
    }
  ]
}
```

Permissions add up. Replace any default allow-all rule with explicit access
for existing devices first. Check both ACLs and grants for wildcards, address
ranges and other rules that would let the XPS initiate connections or let
others reach it. Check SSH rules for other allowed logins. Use the policy
preview to confirm the tag has no outbound access and only the owner can
reach TCP 22. Keep unrelated access working. Stop if the preview differs.

Tailnet rules leave LAN and internet paths open. Before handoff, check the
retained administrator's SSH keys and the host key in `/etc/ssh`. Revoke
obsolete keys in the [shared SSH configuration](../flakes/base-lib/ssh-keys/default.nix)
and deploy to affected hosts. Review [agenix recipients](../secrets/secrets.nix),
rekey affected files and rotate any credentials the old keys could recover
from Git history. Disabling OpenSSH on this laptop does none of that.

### Enroll once on the XPS

After booting the update, sign in locally as `chris`. Retire any old XPS
entries in **Machines** across all previous tailnets after verifying them.
Run this block once to isolate the old state and start a [tagged login](https://tailscale.com/docs/features/tags).
Open the sign-in link on your own device as the tag owner. Keep the XPS on
its usual Wi-Fi DNS so browsing works independently of the tailnet.

```bash
sudo bash -e <<'ENROLL'
test ! -e /var/lib/tracy-support/enabled
systemctl stop tailscaled
install -d -m 700 /var/lib/tracy-support
if test -d /var/lib/tailscale; then
  test ! -e /var/lib/tracy-support/previous
  mv -T /var/lib/tailscale /var/lib/tracy-support/previous
fi
touch /var/lib/tracy-support/enabled
systemctl start tailscaled
tailscale login --advertise-tags=tag:tracy-xps --accept-routes=false --accept-dns=false
ENROLL
```

If you cancel sign-in, repeat only the `tailscale login` line with `sudo`.
In **Machines**, verify the XPS has only the intended tag and no user
identity. If it differs, revoke the new device immediately, stop
`tailscaled` and clear the failed enrollment from `/var/lib/tailscale`
before retrying the tagged login with the daemon running.
Once verified, run `sudo tailscale set --ssh` on the XPS.

With MagicDNS on your personal device, run `ssh chris@tracy-xps` and complete
the browser check when prompted. Otherwise use the XPS Tailscale IP.
Verify `ssh tracy@tracy-xps` fails and the XPS cannot connect to a known
listening port on thorny's Tailscale IP. Repeat after a restart. If KWallet
stores the Wi-Fi password, Tracy may need to sign in before Wi-Fi connects.
After successful testing, confirm the old profiles are revoked and remove
the archived state with `sudo rm -r -- /var/lib/tracy-support/previous`
if it exists.

To disable support locally, remove the marker with
`sudo rm /var/lib/tracy-support/enabled` and run `sudo systemctl stop tailscaled`.
To resume the same enrollment, recreate the marker with `sudo touch
/var/lib/tracy-support/enabled` and run `sudo systemctl start tailscaled`.
Revoke the machine in the admin console for immediate remote removal.

### Allow a website later

[MagicDNS](https://tailscale.com/kb/1081/magicdns) resolves names. It grants
no access. To allow HTTPS, add this entry to `grants` after replacing the
example addresses with thorny's Tailscale IPv4 and IPv6 addresses.

```json
{ "src": ["tag:tracy-xps"], "dst": ["100.101.102.103", "fd7a:115c:a1e0::1234"], "ip": ["tcp:443"] }
```

Use `tcp:80` instead for plain HTTP. Every site on that address and port
becomes reachable, so use a dedicated port if needed. For HTTPS, use the
full URL matching the certificate, such as `https://thorny.example.ts.net`.

For access by name, check that the tailnet DNS settings do not require a
private resolver the XPS cannot reach. Enable MagicDNS on the tailnet and
run `sudo tailscale set --accept-dns=true` on the XPS. Test ordinary browsing
after switching Wi-Fi networks, verify the site opens by name and check
that SSH to thorny still fails. Restore Wi-Fi DNS with
`sudo tailscale set --accept-dns=false`. Remove the grant to revoke access.
