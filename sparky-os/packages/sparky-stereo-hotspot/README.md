# sparky-stereo-hotspot

The edition's hotspot comes up where devices can join it, shares the computer's internet, and tells the person when it cannot (row 1016).
The person switches the hotspot on in the network applet, or a program of the edition asks for it, and it works: no channel, band, firewall or password step is theirs.

Daniel, 2026-11-29: "the idea here is that is shares the internet and also connect the pc to the android/iphone for sharing the screen with flatheaset or the VR versions".

## What a start does

`sparky-stereo-hotspot start` (from the network applet through `pkexec /usr/libexec/sparky-stereo-hotspot/pkexec-hotspot start`, the polkit action `org.sparkylinux.sparkystereo.hotspot.start`, allowed without a window in an active local session) reads `ssid=`, `psk=` and `channel=` lines on standard input, then:

1. switches Wi-Fi on when it is off, and says so; a hardware switch that holds it off is said, not overridden;
2. asks the card for a fresh scan through NetworkManager and reads what it heard (each network's primary channel and width, NetworkManager's AccessPoint `Frequency` and `Bandwidth`), and the card's own channel table through nl80211 (a channel marked disabled, no-IR or radar is never a candidate);
3. takes the highest channel no other network covers, 165 first (a network covers the 20 MHz channels of its 40, 80 or 160 MHz block, which the 5 GHz band plan fixes); when every channel is covered, the one whose strongest overlapping network is weakest, said; 2.4 GHz only when the card cannot serve 5 GHz, said;
4. makes it as wide as its block stays free and allowed (20, 40 or 80 MHz);
5. starts a volatile access point profile in NetworkManager with the internet shared and the password held by NetworkManager itself (`psk-flags 0`), so no start ever waits for a password window;
6. writes the choice (no secret) to `/run/sparky-stereo-hotspot/IFACE` and prints `channel=`, `width=`, `band=`, `active=` and a `say=` line with the reason, in the person's language.

A channel the person chose in the hotspot's settings (`channel=N`) is respected; when other networks cover it, that is said.

The rule comes from the station's measurements of 2026-11-30 (row 1019): on a 5 GHz channel inside another network's 40 or 80 MHz block, devices saw the card and their requests to join went unanswered; on 165, which no wide block can cover, the phone and a second device joined at once.

## The hotspot's life

NetworkManager's dispatcher (`90-sparky-stereo-hotspot`) starts `sparky-stereo-hotspot@IFACE.service` when any access point comes up, and stops it when it goes down.
The unit:

- adds two rules to Docker's `DOCKER-USER` chain (in from the interface; out to it for established connections), only where Docker made that chain, and removes them when it ends (`ExecStopPost`, also after a failure). Docker's iptables backend sets the FORWARD policy to drop, so NetworkManager's shared mode passes nothing without them; its nftables backend has no such chain and drops nothing of the hotspot's (Docker's documentation, "Packet filtering and firewalls");
- tells a firewall of the person's (firewalld, ufw, nftables) and changes nothing in it;
- tells when the internet cannot be shared because the computer reaches it through the same card;
- watches the stations (nl80211's `NEW_STATION` and `DEL_STATION`, and each one's authenticated, associated and authorized flags): a device whose join never gets past its authentication for 20 s, with nobody joined, moves the hotspot to the next measured channel, said; after the last one it says that no device could join, and why (other networks cover every channel, or the card's answers did not reach the devices even on free ones); a channel the person chose is not moved, said.

Every sentence goes through the problems engine (`sparky-stereo-problems`), kept for this boot with its severity and cleared by the hotspot's own check (a device joined, the hotspot stopped), in the ten languages.

## When it goes down without anyone's stop

A hotspot that was up comes back by itself with the same choice, and one sentence says so, after NetworkManager restarts (an update), after the computer wakes from sleep, and after NetworkManager crashed and systemd restarted it; where it cannot, the person is told at once what happened and the one thing to do. A stop by the person, the network applet or the last device that asked is never undone, nor is networking switched off or a shutdown. Each case is told apart where it happens:

- a restart: the dispatcher's `down` while NetworkManager's unit is not active, or runs another process than when the hotspot came up (`nm-down`);
- a sleep: logind's `PreparingForSleep` at that `down`, or, since the dispatcher may get to the `down` only after the wake, the mark systemd-sleep's hook leaves right before the kernel sleeps (`/usr/lib/systemd/system-sleep/sparky-stereo-hotspot`, `sleep-pre`; after the wake `sleep-post` starts the return);
- a crash: no `down` comes at all; the drop-in `/usr/lib/systemd/system/NetworkManager.service.d/sparky-stereo-hotspot.conf` runs `nm-stopped` after NetworkManager stops, and it acts only when systemd's `SERVICE_RESULT` is not `success`.

`sparky-stereo-hotspot-return@IFACE.service` brings it back. The person's switches, in the hotspot's settings: "Turn on again after NetworkManager restarts" (`set-return`, which covers a crash) and "Turn on again after the computer wakes" (`set-wake`), both on by default, kept in `/var/lib/sparky-stereo-hotspot/settings`.

## Power saving

Daniel, 2026-11-30: power saving makes no sense while the hotspot is up, "so, as long as it's only disabled on the hotspot, that's it".
That is the driver's work, not this package's: the kernel's mt7921 driver keeps the card's runtime power saving and deep sleep off while an access point beacons (the edition kernel's series group 50).
On a kernel without it, an MT7921 or MT7922 card keeps its power saving while it serves, which costs beacons (row 1019 measured it); nothing here writes the driver's debugfs switches.

## Commands

- `sparky-stereo-hotspot choose [--iface IF]`: the dry run; what a start would choose now, from the card's own scan, channel by channel; changes nothing.
- `sparky-stereo-hotspot status [--iface IF]`: what is, as `state=`: `up` (the start's choice and its reason), `stopped` (the hotspot is off, where it was; the last start's lines apart), `refused` (a start refused since the last one that worked, with its sentence), `other` (another program's hotspot), `none` (no start since boot).
- `sparky-stereo-hotspot stop [--iface IF]`: stops the hotspot this program started.
- `sparky-stereo-hotspot channels [--iface IF]`: what this card may serve here: its channels, widths and 802.11 generations.
- `sparky-stereo-hotspot cable check`: whether the USB cable can carry the link here (a driver for a device's USB network in the running kernel, NetworkManager answering); exit 4 and why when it cannot.
- `sparky-stereo-hotspot cable [--iface IF]`: the cable as the link, when no Wi-Fi works for both: waits up to 5 minutes for a device's USB network (Android's USB tethering, rndis_host or cdc_ncm; an iPhone's, ipheth) and brings it up with an address from the device, never its default route and metered, in a volatile profile that goes with the cable; one that carries this computer's internet is taken only when it appeared after the request or announced itself metered (DHCP option 43 `ANDROID_METERED`); prints `address=` (this computer on the cable) and `gateway=` (the device).

The width: with the edition's network-manager (its version carries `+stereo3d`, `ap-secondary-channel-below.patch`) a channel that is the upper member of its 40 MHz pair (40, 48, 153, 161 ...) is asked as wide as its block is free; with Debian's, which can only ask for the secondary channel above, such a channel starts at 20 MHz. Either way the width the card really serves is read back and is the one said.

## Files

- `/usr/bin/sparky-stereo-hotspot`, `/usr/libexec/sparky-stereo-hotspot/pkexec-hotspot` (start, stop and cable only)
- `/usr/lib/NetworkManager/dispatcher.d/90-sparky-stereo-hotspot`, `/usr/lib/systemd/system/sparky-stereo-hotspot@.service`, `/usr/lib/systemd/system/sparky-stereo-hotspot-return@.service`
- `/usr/lib/systemd/system/NetworkManager.service.d/sparky-stereo-hotspot.conf`, `/usr/lib/systemd/system-sleep/sparky-stereo-hotspot`
- `/usr/share/polkit-1/actions/org.sparkylinux.sparkystereo.hotspot.policy`, `/usr/lib/tmpfiles.d/sparky-stereo-hotspot.conf`
- `/usr/lib/systemd/catalog/sparky-stereo-hotspot.*.catalog`: the messages, from `lang/`

## Proof

`zig test src/rule.zig` proves the rule against the measured cases and the band plan.
The guest proofs (mac80211_hwsim radios, NetworkManager, hostapd's other networks, Docker's chains, a phone that joins or whose replies are lost) are in skill `drivers`, reference "A hotspot that comes up where devices can join it".
