# Row 1019 kit: the MT7922's frames before a connection

For the main session to run on the station on Daniel's word. Every script refuses to start unless `MAIN_SESSION_RUNS_THIS=1` is set, and all but the read-only probe need root.
Nothing is written to disk outside the results folder you name: modules and firmware are swapped in memory only, so a restart also returns to the shipped ones.
No script prints or saves an address, a network name of the person's or a secret.

## The scripts

| Script | What it changes | How it is undone |
|---|---|---|
| `nl80211probe.py wiphy IF`, `station IF`, `reg` | nothing (reads nl80211: antennas, per-chain signal of the link, domains in force) | nothing to undo |
| `nl80211probe.py scan IF BSSID [N]` (on a second machine) | nothing but rescans (reads the level of the card's beacons in that machine's scan results) | nothing to undo |
| `airwatch.py --iface IF --freq MHZ --seconds S --card MAC --peer MAC [--release\|--anchor]` (on a second machine; `--card` is the card's address read while its access point is up, its BSSID; NOT on the A10: its QCA9377 heard 1 frame in 90 s with `--anchor` on 2026-11-30) | adds a monitor interface to the listener's radio; `--anchor` raises a hidden WPA2 access point of its own on MHZ (volatile, random passphrase never shown), `--release` takes the interface from NetworkManager for the run | at its end: monitor removed, anchor deleted, the previous connection up again (three tries, then NetworkManager's own choice; otherwise "NOT RESTORED" with the command, exit 5), or the interface given back |
| `measure.sh --iface IF --profile NAME --ap 2.4GHz=BSSID --ap 5GHz=BSSID [--joins N] [--via nmcli\|wpa_cli]` | disconnects IF and joins N times per access point with the named profile, each activation pinned to one BSSID (the profile is used, never read or edited) | at its end the connection active before is brought up again; `restore-all.sh` does it if the run was cut |
| `swap-modules.sh SET [IF]` | the running mt76 modules are replaced by a candidate set's files (insmod, with the options modprobe would give) | `restore-modules.sh [IF]` (the shipped modules, checked by their taint) |
| `swap-firmware.sh FOLDER [IF]` | the runtime firmware path (`/sys/module/firmware_class/parameters/path`) points at FOLDER and the driver is reloaded; checks the card's "Build Time" lines | `restore-firmware.sh [IF]` (the path as it was, the firmware build as before, checked) |
| `ap-test.sh --iface IF --peer-cmd 'CMD' [--joins N]` | the card becomes a throwaway WPA2-AES access point (volatile profile, its own passphrase, never saved), wpa_supplicant's debug level is raised for the run; CMD runs `peer-join.sh` on the second machine | at its end: profile deleted, debug level back, the previous connection up again; the peer goes back to its own network by itself |
| `ap-test.sh --serve --iface IF --band a\|bg --channel C` (on the A10, the mirror) | the A10 becomes the throwaway access point for the card, holding the A10's bench lock; it hands the network's name, passphrase, BSSID and frequency to its caller over the pipe, then counts the card's frames it heard and their level | at its end: profile deleted, debug level back, the A10's Wi-Fi as found (checked), the lock released |
| `ap-channel-test.sh --iface IF --role ap,mirror,client --channels "149 36 44 1" ...` | runs the scripts above per channel and role under the record (`trace-joins.sh`), reads the card's counters and power table before and after (`cardsnap.py`), and writes one block per channel and role (`channel_report.py`) | each script undoes its own change; `restore-all.sh` after a kill |
| `cardsnap.py take IF DIR LABEL`, `diff DIR A B` | nothing (reads `ethtool -S`'s counters through the ioctl, and mt76's `txpower_sku`, `tx_stats`, `runtime-pm`, `deep-sleep`, `idle-timeout`, `runtime_pm_stats`) | nothing to undo |
| `peer_steps.py --iface IF --windows FILE` (on the peer, run by peer-join.sh) | nothing (names the step each join stopped at from the journal) | nothing to undo |
| `sysram-read.py --iface IF --out FILE [--range ADDR:LEN]` | debugfs `regidx` (the driver's variable) for the read, and the L1 remap window as every remapped access does; reads two control words first and last (refuses as "path not proved", exit 3, when either is wrong), then CONN_INFRA pages 0x7c050000-0x7c05ffff and 0x18050000-0x1805ffff only | `regidx` put back at the end |
| `compare-frames.py --a TRACE[:KIND[:SELECT]] --b ... [--joins]` (no card: reads traces) | nothing | nothing |
| `ack-table.py [--queue all|altx|ac] TRACE...` (no card: reads traces) | nothing | nothing |
| `timing-read.py --iface IF --out FILE [--watch S --every S]` | debugfs `regidx` for the read (fixed map, no remap window); reads MT_HW_CHIPID first and last and nine timing registers only | `regidx` put back |
| `pass-card.sh --guest DIR [--pci 0000:06:00.0] [--driver mt7921e] [--iface wlp6s0] [--results DIR]` | the card is handed to a KVM guest without a restart, to run under another kernel: the connection on the interface is taken down (recorded), mt7921e lets go of the card, vfio-pci takes it (refused unless the card is alone in its IOMMU group), QEMU boots DIR's image (snapshot: never written) with the card, the kit, a results folder and the card folder (`/run/mt1019-kit/card`, markers and the guest's throwaway access point secrets) | `return-card.sh`: the guest powered down through QEMU's monitor (killed after 90 s), vfio-pci lets go, mt7921e takes the card back, the interface awaited, the recorded connection brought back; each step said |
| `card-peer.sh --phase ap5\|ap24 --peer-cmd 'CMD'` | nothing on the station: waits for the guest's access point of that phase and feeds its name, passphrase and BSSID to CMD (peer-join.sh on the A10), then tells the guest to count | nothing to undo |
| `nl80211probe.py set-antenna IF 0x1\|0x3` | the radio's antenna mask (0x1 = WF0 only); mac80211 takes it only while every interface of the radio is down | the same with 0x3, or a driver reload |
| `restore-all.sh` | undoes every change still in force, newest first (the kit's journal in `/run/mt1019-kit`) | |

Counting: `count_joins.py` (client joins, from the kernel's mac80211 lines) and `count_ap.py` (the access point's side, from wpa_supplicant's debug lines); their tests are in `tests/` (`python3 -I tests/test_count_joins.py`, `tests/test_count_ap.py`), the first one reproducing the station's own count of 2026-11-29 (2.4 GHz 21 attempts, 13 answered, 10 at the first frame; 5 GHz 20, none).

Candidate module sets (built against the published `linux-headers-7.3.4-stereo3d18`, unsigned) and firmware folders are in the lane's scratch, each with `SHA256SUMS`:
- `sets/c0-v7.3.4-control`: pristine v7.3.4, code equal to the shipped modules';
- `sets/c1-v7.3.4+spe_idx`: MediaTek's fix for management frames sent on one transmit path (mainline e9fd0a209ff7, 7.3.y 11b56b4461 in v7.3.6);
- `sets/c2-v7.3.4+join-roc`: the join remain-on-channel kept until authorized (mainline 6f591a4bb5, 7.3.y 5a16c3533c);
- `sets/c3-v7.3.4+spe_idx+join-roc`: both, as the series group 48 carries them;
- `sets/c4-v7.3.6-mt76`: linux 7.3.6's whole mt76 (every mt76 fix of 7.3.5 and 7.3.6);
- `sets/c5-v7.3.1-mt76`: linux 7.3.1's mt76, unchanged;
- `sets/c7-v7.0.14-mt76` and `sets/c8-v6.18.65-mt76`: linux 7.0.14's and 6.18.65's (long-term) mt76, the driver an older kernel would run, without a restart; each with one adaptation of four lines to 7.3's action-frame layout (`candidates/patches/adapt/`) and only the mt76 core and mt7921e built (`MT76_ONLY_MT7921E=1` in `tools/build-set.sh`: the other chips' drivers call mac80211 functions whose arguments changed);
- `firmware/YYYYMMDD-COMMIT/`: MediaTek's MT7922 builds from linux-firmware's history: 20261027 (newer than the station's), 20260724 (the station's), 20260605, 20260224, 20260106, 20251118, 20251020, 20250523 (the build linux-firmware went back to when it reverted 2025-09-09's update, and the one an Arch reporter's MT7922 works with).
A set's outside dependencies (cfg80211, mac80211, rfkill) are the shipped modules; `swap-modules.sh` loads them with modprobe when they are not loaded.
Mainline's current mt76 (7.4-rc) cannot be built as modules for 7.3.4: it needs 7.4's `devm_kzalloc_obj()` and mac80211's link-station `ieee80211_rx_list()`, so it needs a kernel build.

## A test evening, in order

Set `K=/K3D/partners/queue/mt7922-frames-1019/kit`, `X=/var/lib/sparky-lanes/mt7922-frames-1019`, and `export MAIN_SESSION_RUNS_THIS=1`; run as root.
Write the results under a folder of the evening (`--out`); each run's `summary.txt` is the line to read.
Before swapping, `modprobe -c | grep -E '^options (mt76|mt7921|mt792x)'` shows the options a module gets; the swap passes the same ones.

1. Read-only first: `python3 -I $K/nl80211probe.py wiphy wlp6s0`; while connected to the home network on 2.4 GHz, `python3 -I $K/nl80211probe.py station wlp6s0` (per-chain signal: `chains avg [a, b]`).
2. Shipped modules, the baseline: `bash $K/measure.sh --iface wlp6s0 --profile 'NAME' --ap 2.4GHz=BSSID --ap 5GHz=BSSID --joins 10 --out EVENING/0-shipped`, then `bash $K/ap-test.sh --iface wlp6s0 --joins 5 --out EVENING/0-shipped-ap --peer-cmd '...'` (the peer: the A10, with `peer-join.sh` copied there; see below).
3. The control set: `bash $K/swap-modules.sh $X/sets/c0-v7.3.4-control wlp6s0`, the same two runs into `EVENING/1-c0`, then `bash $K/restore-modules.sh wlp6s0`. It must read like step 2; if it does not, the swap itself changes something and the later sets cannot be judged.
4. The fix: the same with `c1-v7.3.4+spe_idx`, then with `c3-v7.3.4+spe_idx+join-roc`.
4b. On the A10, at the phone's distance: `python3 -I nl80211probe.py scan A10_IFACE CARD_BSSID 10` with the hotspot on each band (the beacon level), and the A10 joining through `ap-test.sh` with `peer-join.sh`, whose own kernel lines say whether the card acknowledged each try. The A10 is not a listener: airwatch on its QCA9377 heard 1 frame in 90 s (2026-11-30); use airwatch only with a driver that delivers monitor frames.
5. Firmware, with the shipped modules: `bash $K/swap-firmware.sh $X/firmware/20261027-24526129 wlp6s0`, the two runs, then 20250523 (the reporters' last good), the builds between only if those two differ, and `bash $K/restore-firmware.sh wlp6s0`.
5b. The CLC power tables, with the shipped modules: `echo Y > /sys/module/mt7921_common/parameters/disable_clc`, `rmmod mt7921e; modprobe mt7921e`, the runs, then `N` and the same reload (the parameter is mt7921-common's; mt7921e ignores it).
6. If nothing above changed the result: `c8-v6.18.65-mt76` (an older kernel's driver; if it works, `c7` and `c5` narrow the range), then `c4-v7.3.6-mt76`.
7. `bash $K/restore-all.sh`: it must say that every change is undone.
The order for the station after c1's result is kept up to date in the lane's CHECKPOINT.md, "READY FOR THE STATION": every step that needs no unsigned module comes first, since each unsigned load needs Daniel's word.

The peer (the A10, or any machine with NetworkManager): copy `peer-join.sh` there once; the access point test passes it the network's name, its passphrase and the card's BSSID on standard input, for example `--peer-cmd 'ssh a10 sudo -n env MAIN_SESSION_RUNS_THIS=1 bash mt1019-kit/peer-join.sh --iface A10_IFACE'`.
It joins with a volatile profile, reports each join, and goes back to its own network at the end, on any signal, and at a deadline (600 s by default).
At the end it counts its own tries from its kernel lines with `count_joins.py` (copy it beside `peer-join.sh`): "retry gaps: no-ack N" means the card did not acknowledge the peer's authentication requests, "acked-no-answer M" that it did and no reply came. The summary of `ap-test.sh` carries that line. The phone stops retrying a network after repeated failures; the A10 does not, so it is the peer for every comparison.

## What each result means

The client runs count, per band: attempts, answered (and at the first frame), timeouts, and the gap between tries, which mac80211 sets from the card's transmit status (`net/mac80211/mlme.c`, v7.3.4, lines 9013-9031 and 9104-9124):
- `no-ack` (under 90 ms): the card reported the frame unacknowledged, so mac80211 tried again at once: the access point did not acknowledge it (not received, or not decodable);
- `acked-no-answer` (90 to 400 ms): acknowledged, no answer heard within 100 ms: the frame arrived, the answer was lost or late;
- `no-tx-status` (400 ms or more): the card reported nothing for 500 ms.
The access point runs count, per joining peer: authentication requests heard, replies sent, replies acknowledged or not, association requests, stations connected.

| Result | Reading |
|---|---|
| beacons from the A10: c1 about 3 dB above c0 | Both transmit paths work; the single path only costs array gain |
| beacons from the A10: c1 6 dB or more above c0 | WF0 transmits weakly; MediaTek's fix works around it for every frame built by the driver, not for the hardware's own acknowledgements |
| c0 like shipped, c1 answers at the first frame on both bands and its access point replies are acknowledged | The cause is the single transmit path of management frames (MediaTek's fix); carry series group 48. If `station` shows the two chains 10 dB or more apart, the WF0 path itself (its antenna or cable) is the weak one, which the fix works around |
| c1 helps 2.4 GHz but 5 GHz stays at 0 | The single path is part of it; 5 GHz has a second cause: go on with the firmware folders and c4 |
| a firmware folder changes the result with the shipped modules | A firmware regression: name the last good and first bad build; the newest that works is the candidate |
| c3 removes the handshake timeouts after association, c1 does not | The join remain-on-channel fix is needed too (it is in group 48 already) |
| nothing changes, gaps `no-ack` | The frames leave without being acknowledged whatever the driver does: see the ranked causes below |
| c0 differs from shipped | Stop: the swap changes the result by itself; report it before any reading |

## The causes still open, ranked, and the measurement that settles each

Measured on the station on 2026-11-30 with c1 loaded: 0 of 73 authentication replies acknowledged by the phone, each sent at 1 Mb/s with 14 retries, no association request; so management frames on one transmit path are not this card's cause (the fix stays carried, group 48). Ranked after that result:
1. **Transmission that depends on the channel or band: calibration or power** (the client link works on channel 1; the access point on channel 11 and the client on 5 GHz fail). Settled by the air capture (step 4b, `--anchor`: the replies' and acknowledgements' level beside the beacons'), the access point on channel 1 against 11 (`ap-test.sh --channel`), and `txpower_sku` read on channel 11 and on 5 GHz.
2. **The firmware build 20260724.** The same build is on openwrt/mt76 #1178 (MT7922, 5 GHz handshake failures on 7.2.15, 2026-11-07) and #1167 (authentication timeouts after a roam on 7.3.0). Settled by step 5 (20261027 and 20250523).
3. **The CLC power tables** (Debian #1105211: an MT7922 of the same revision stuck at 3 dB until `disable_clc=1`). Settled by step 5b.
4. **A mt76 regression older than 7.3.** Settled by c8 (6.18.65's driver), then c7 and c5.
5. **The card's antenna connection** (the board was fitted on 2026-11-28; Nick of morrownr's projects suggested the same on a similar report). Read with step 1's per-chain signal: one read of [-45, -82] beside [-47, -45] and [-46, -46] is a lead, not a measure; averages over a minute settle it. Checking the two connectors needs hands, nothing to buy.
6. **The join remain-on-channel ending too early** (client mode only). Settled by c3 against c1; it cannot explain the access point side.
Ruled out on the station: management frames on one transmit path (c1, above); the channel on 2.4 GHz (the access point on channel 1 fails like 11); the CLC power tables (`disable_clc=Y` raised CCK from tmac 36 to 44 and nothing changed). Causes 1 and 3 above are therefore closed for 2.4 GHz; the order of the next steps is in the lane's CHECKPOINT.md.
Not causes, by the station's own tests on 2026-11-29: the password and cipher set, the random scanning address, the card's power saving, Bluetooth, the regulatory domain.

## The record of each attempt (second part of row 1019): no load, no restart

`trace-joins.sh --iface IF --out DIR -- COMMAND...` records, while COMMAND runs, what tracefs already offers on the running kernel, and lays out each attempt as one line (`read-trace.py`).
- A tracefs instance of its own (`instances/mt1019`, clock `mono`): mac80211's driver API events (`drv_mgd_prepare_tx` and its `drv_return_void` time the join remain-on-channel, scans, ROCs, station states, channel contexts), cfg80211's (`rdev_auth`, `cfg80211_rx_mlme_mgmt`, `rdev_mgmt_tx`, `cfg80211_mgmt_tx_status` for the access point's replies), `printk:console` (mac80211's own lines on the same clock), mt76's `mac_txdone` and mt792x's `lp_event`; each taken only if `available_events` lists it.
- 17 dynamic probes in the group mt1019 on mt76's own functions, each defined only if its module is loaded and the kernel accepts it: every frame's descriptor (`mt76_connac_write_hw_txp`, 32 bytes before its third argument), every transmit-status record (`mt7921_mac_add_txs`: ACK, RTS or queue timeout, power, antenna, the shared-antenna bit, delay, PID), every firmware event with the ROC grant's fields (`mt7921_mcu_rx_event`: token, status, channel, band, length), each ROC request and `mt7921_set_roc()`'s result, aborts, timer expiries, scans, BSS, device and station records, and the low-power hand-overs.
- Addresses become stable names (`maskmap.py`: the card's own "card", others "addr-1", "addr-2"); the mapping is never written.
- Undo: the instance and the probe definitions are removed at the end; `restore-all.sh` removes them if the script was killed ("trace" and "probes" in the journal).

On the station, around the joins of `measure.sh` (about 2 minutes for 6 joins per band, nothing to restore beyond what measure.sh already restores):
```
sudo env MAIN_SESSION_RUNS_THIS=1 bash trace-joins.sh --iface wlp6s0 --out EVENING/trace-client -- \
	env MAIN_SESSION_RUNS_THIS=1 bash measure.sh --iface wlp6s0 --profile HOME --ap 2.4GHz=BSSID24 --ap 5GHz=BSSID5 --joins 6 --out EVENING/trace-client/measure
```
and around the access point's test the same way with `ap-test.sh`.
Read `attempts.txt`: per attempt the ROC wait, the grant's token against the request's, `set_roc` results other than 0, timer expiries, and for each try the status record (`acked`, `ack-timeout`, `queue-timeout`, with the power, antenna and the shared-antenna bit).
Proof without the card: guest scenarios `trace-green`, `trace-red` and `trace-ap` (`tools/guest-run.sh SCRATCH SCENARIO`), and `tests/test_read_trace.py` for the probe lines, which cannot fire in the guest.

## The second evening: 5 GHz, ranked (row 1019, second continuation)

What the first record showed: every authentication on 5 GHz (channel 44) lost its three tries, each try 15 transmissions at OFDM 6 Mb/s ending in an ACK timeout, while 2.4 GHz was answered; the descriptor of each such frame has spe_idx 0 (`w7` bits 15:11), which on connac2 means one transmit path, WF0 (MediaTek's words in series group 49's first commit). Each test below needs no restart; the first four need no unsigned module.
1. **The 5 GHz record with the receive levels per chain and the firmware's own log** (about 3 minutes): `fw-debug.sh --iface wlp6s0 on`, then `trace-joins.sh --iface wlp6s0 --out EVENING/t1 -- env MAIN_SESSION_RUNS_THIS=1 bash measure.sh ... --ap 5GHz=BSSID5 --ap 2.4GHz=BSSID24 --joins 4 --out EVENING/t1/measure`, then `fw-debug.sh --iface wlp6s0 off`. Undo: `off`, `restore-all.sh`. Read `attempts.txt`: the `rx` lines (chain 0 against chain 1 on 5220 and on 2412 MHz) and each try's `tx_done` fields; `kernel.txt` for the firmware's lines. A chain 0 far weaker at 5 GHz than chain 1 (and than at 2.4 GHz) says WF0's 5 GHz path is the weak one; equal chains say the path is not it.
2. **The card as access point on channel 149, where Windows served the A10, and on 36** (needs the A10, so its lock): `ap-test.sh --band a --channel 149` under `trace-joins.sh`, with `cat /sys/kernel/debug/ieee80211/PHY/mt76/txpower_sku > EVENING/t2/sku-149.txt` while it is up; the same on 36. Undo: as ap-test.sh. If 149 works and 36 does not, the fault follows the sub-band (power table, calibration); if both fail, it does not.
3. **WF0 alone for everything, on 2.4 GHz, with Bluetooth soft-blocked** (rfkill, as in the second record): `nmcli radio wifi off`, `nl80211probe.py set-antenna wlp6s0 0x1` (mac80211 takes a mask only while the radio is stopped), `nmcli radio wifi on`, two joins and a minute of traffic on 2.4 GHz, `nl80211probe.py station wlp6s0` for retries and failures; then `set-antenna wlp6s0 0x3` the same way (radio off, set, on). Undo: 0x3 (or a driver reload). mt7921 refuses 0x2 (`mt7921/main.c:1124-1128`), so WF1 alone cannot be chosen. Data that fails on WF0 alone where it passed on both says WF0 is weak at 2.4 GHz too.
4. **Without the CLC power tables on 5 GHz** (a reload of the shipped modules with an option, no unsigned module): `modprobe -r mt7921e mt7921_common && modprobe mt7921_common disable_clc=1 && modprobe mt7921e`, then test 1's record pinned to 5 GHz; undo: the same reload without the option. The first record reports 39 (half dB) for these frames, so a power table near zero is unlikely; this rules it out on 5 GHz, where it was never tried.
5. **On Daniel's word, one unsigned load, no restart:** the existing set c3 (series group 49: MediaTek's spe_idx fix and the join-ROC hold), or c1 (spe_idx alone), then test 1's record on 5 GHz. c1 was measured only as an access point on 2.4 GHz channel 11 (0 of 73); never as a 5 GHz client. If 5 GHz authentications are then answered, the next kernel build already carries the cure; if not, "WF0 alone" is excluded. Undo: `restore-modules.sh`.
6. **Hands, a restart's cost:** reseat both antenna leads (power off). Last, because Windows works with the same leads.

### Test 5's reading, in a minute
- Loaded: `cat /sys/module/{mt76,mt76_connac_lib,mt792x_lib,mt7921_common,mt7921e}/taint` gives OE five times; the record's `probes-refused.txt` is empty.
- Acting: `grep ' mt1019_txd: ' trace.txt | grep 'w2=0x8000200b' | grep -o 'w6=0x[0-9a-f]* w7=0x[0-9a-f]*' | sort | uniq -c`. A 5 GHz authentication (`w6=0x4b0004`) must show `w7=0xbc000` (bits 15:11 = 24, both paths) instead of `w7=0xb0000` (spe_idx 0, WF0 alone); `w6` bit 10 stays 0.
- Then `grep '^band' attempts.txt`: spe_idx 24 with 5 GHz answered means the single path was the cause and series group 49 cures it; spe_idx 24 with 5 GHz still 0 of N excludes the single path; spe_idx 0 means the set is not the one running.
- **The result (main session, 2026-11-30, on Daniel's word):** the five modules loaded with taint OE, 19 probes, none refused; every authentication descriptor carried `w7=0xbc000` (18 at `w6=0x4b0004` on 5220 MHz, 11 at `w6=0x4` on 2412 MHz); 5 GHz 0 of 6 answered, each try an ACK timeout at OFDM 6 Mb/s, reported power 30 where the shipped modules reported 39; 2.4 GHz 7 of 8. The single transmit path is excluded; the shipped modules are back (taint empty). Next: the access-point test per channel and its mirror, below.

## The access-point test per channel, and its mirror (row 1019, fourth continuation)

One command per module set gives both roles and the mirror; run it once with the shipped modules and once with a loaded set (c3: `swap-modules.sh $X/sets/c3-v7.3.4+spe_idx+join-roc wlp6s0` first, `restore-modules.sh wlp6s0` after).

**Copy to the A10, once, into `~/mt1019-kit`:** `peer-join.sh`, `peer_steps.py`, `count_joins.py`, `nl80211probe.py` (the peer role), and `ap-test.sh`, `lib.sh`, `count_ap.py`, `cardsnap.py` (the mirror role, `ap-test.sh --serve`). Nothing is installed there; `sudo -n` must be allowed for those two scripts.

**The one command, on the station, as root:**
```
sudo env MAIN_SESSION_RUNS_THIS=1 bash ap-channel-test.sh --iface wlp6s0 --role all --channels "149 36 44 1" \
	--joins 5 --out EVENING/ap-channel-shipped \
	--profile HOME --ap 5GHz=BSSID5 --ap 2.4GHz=BSSID24 \
	--peer-cmd 'ssh a10 sudo -n env MAIN_SESSION_RUNS_THIS=1 bash mt1019-kit/peer-join.sh --iface A10_IFACE' \
	--mirror-cmd 'ssh a10 sudo -n env MAIN_SESSION_RUNS_THIS=1 bash mt1019-kit/ap-test.sh --serve --iface A10_IFACE'
```
`--role both` is the client and access-point roles without the mirror; `--role ap`, `mirror` or `client` alone runs one.

**How long:** measured in the guest under a host load of 17 to 19: 112 s for five channels of 2 joins each when every join connects (one channel refused at once), so about 25 s per channel plus 5 s per join; a join that fails ends at `--timeout` (30 s) or NetworkManager's own give-up, about 45 s (the four failing steps of chan-red: 227 s with the lock case). With `--role all`, four channels and 5 joins: about 10 minutes if everything connects, about 30 if every 5 GHz join fails in both roles (3 channels x 2 roles x 5 joins x 45 s, 22 minutes, plus the rest). The A10's bench lock is waited for up to `--lock-wait` (300 s) per channel and role; when it stays taken the line says "the peer did not run: could not get the bench lock" and the run goes on.

**What it changes, and how each change is undone:**
- On the station: per channel a tracefs instance and probe definitions (removed at the end of each channel; `restore-all.sh` after a kill), the throwaway access point's volatile profile and wpa_supplicant's debug level (deleted and put back by `ap-test.sh`), a volatile client profile for the mirror's joins (deleted by `peer-join.sh`), the client joins of `measure.sh`; after each step the home connection is brought back and the card's state is compared with what it was ("station's card baseline: as found").
- On the A10: as peer, a volatile client profile (deleted), its Wi-Fi switch and device state, autoconnect flag and connection read before and compared after ("peer baseline: as found"; its baseline is disconnected and it stays so); as the mirror's access point, a volatile hotspot profile and wpa_supplicant's debug level (deleted and put back), the same baseline check ("the A10's access point baseline: as found"); in both roles the bench lock `/var/tmp/a10-bench.lock` for the whole run, released at its end. The A10 never learns a secret of the home network; the throwaway network's name and passphrase exist only for the run.

**The security set:** `--security wpa2` (default) offers WPA2 with AES only, as the hotspot of 2026-11-29 (protected management frames off, which keeps WPA3's SAE out); `--security transition` leaves NetworkManager's own choice, WPA2 and WPA3 together. With SAE a join shows two authentication exchanges (commit and confirm) and an acknowledged try is retried after 2 s, which the counters read as acknowledged.

**The efuse witness, before or after (one reload of the shipped driver, no unsigned module, no restart, about a minute):**
```
sudo env MAIN_SESSION_RUNS_THIS=1 bash trace-joins.sh --iface wlp6s0 --out EVENING/efuse -- \
	sh -c 'rmmod mt7921e && modprobe mt7921e && sleep 20'
```
Only mt7921e is reloaded (its helpers stay loaded, so the probes on them stay defined); the firmware starts again and reads one efuse block for the hardware type. `grep '^efuse block' EVENING/efuse/attempts.txt`: "valid 1" is a written block; "valid 0" says this card's efuse block is unwritten (v7.3.4 ignores the flag; openwrt/mt76 1152058a), which is weight for the efuse lead in the ranking. Changes: the interface goes away and comes back, NetworkManager reconnects the home network by itself; if `modprobe mt7921e` failed, run it again.

**Reading it in a minute** (`EVENING/ap-channel-*/summary.txt`; every file stays under the folder):
- The header: the five modules' srcversion and taint (empty: shipped; `OE`: a loaded set such as c3), the firmware's build lines.
- `## channel N (F MHz): the card as access point`: "beacons at the peer" (level of the card's beacons at the A10), "peer joins: K of 5", then one line per join, "join i: peer ... || station ...". The peer's half: connected, or "stopped at step S" with its tries and retry gaps (no-ack: the card's hardware acknowledgement did not reach the A10; acked-no-answer: it did and no reply came). The station's half: what the card heard (kinds and level), what it sent (kinds, acknowledged or not), EAPOL over nl80211, the highest station state (4 authorized), and with the mt76 probes the replies' descriptors and status records (rate, power, antenna, spe_idx in w7). Then "card counters changed" (`tx_mpdu_attempts` against `tx_mpdu_success`, `v_tx_mode_*`, `rx_mpdu_cnt`) and "txpower_sku: same/differs".
- `## channel N (F MHz): the mirror`: the A10's beacons at the card, "card joins: K of 5", "join i: card ..." (the card's own step and gaps), "card trace attempt ..." lines (descriptor and status per try), and "the A10 heard: the card heard (nl80211 RX frame): probe-req a (median L dBm), auth b (median L dBm)" and "the card asked: auth requests b, replies r (acked x, not acked y)".
- A refused channel reads "refused: ..." with the radio's own flags for it (disabled, no-IR) or the start's error.

| Reading on 5 GHz | Means |
|---|---|
| as access point: beacons heard, the peer's gaps no-ack, the card heard its requests | the card receives from idle; its hardware acknowledgements are not received |
| mirror: the A10 hears no authentication from the card | the card's addressed frames are not on the air as sent (transmit side of an exchange) |
| mirror: the A10 hears them at about the beacons' level, its replies are never acknowledged, the card's tries end in ACK timeouts | the card transmits; it does not hear what comes right after its own transmission (the turnaround to receive) |
| a channel works and another does not | the fault follows the channel: the firmware's per-channel calibration or power table (`txpower_sku` before and after) |
| the same readings with c3 as with the shipped modules | the single transmit path is excluded (test 5 already showed it for the client role) |

**Ranked after test 5** (every step: no restart; nothing unsigned unless said):
1. The 5 GHz front end and calibration the firmware takes from the card's efuse: Linux sends `EFUSE_BUFFER_MODE` with `EE_MODE_EFUSE` and no image (`mt7921/mcu.c:947-960`) and nothing else about the front end; the beacon, heard loud, has the same rate, bandwidth flag and antenna index as the replies that fail, and only exchanges (a turnaround between transmit and receive) fail; Windows, where 5 GHz works, has `EfuseBufferModeCal` and names an EEPROM image for this chip. Settled by this test and its mirror (where it fails, and whether 149 differs from 36), the efuse witness, and a read-only look at the Windows driver's settings; then, if Windows feeds an image, a set that sends `EE_MODE_BUFFER` with it (not built).
2. The firmware builds linux-firmware carries (three behave alike; the Windows build cannot run under mt7921e).
3. The card's own 5 GHz front end or its leads (Windows works with them on 5745 MHz): last, it needs hands and a power-off.

## The Windows driver's calibration cache, and two reads without a restart (row 1019, fifth continuation)

**What Windows keeps that Linux never does.** The Windows driver writes `mtkRunTimeDataWdi.bin` the first time it runs. By structure alone (`tools/runtime-data-sections.py FILE`, which never prints the card's address):
- a header with the chip id 0x7922, the card's address and the firmware build stamp;
- six sections, each a list of {address, length} and the bytes read from there, filling the file exactly;
- two address spaces: CONN_INFRA SYSRAM 0x7c05004c-0x7c0507c3 (mt7925/pci.c:219 names that page), and the firmware's own memory in the RAM code's region 1 (0x0204bc2c-0x0204d49c);
- one consistent image: every byte read twice is equal.

Inside: an array of 23 records of 40 bytes (two halves, each a flag and 11 packed bytes, changing step by step from record to record) and two entries of 2,120 bytes of a second array.

The driver's own names around the file are `writeFactCalfile`, `readFactCalFile`, `factCalAddData`, `isLegalData`, `MtFwCmdGetCr`/`MtFwCmdSetCr`, `MtCmdFactCalSet`, `MtCmdFactCalUpdateFlag`, and elsewhere `DoPreCal` and `DoStaticPreCal`. So it is a calibration cache that Windows reads out of the firmware and can hand back. mt7921 sends no calibration command at all; its siblings do:
- mt7615: `CAL_CACHE` 0x67, `RXDCOC_CAL` 0x59, `TXDPD_CAL` 0x60;
- mt7915: `GROUP_PRE_CAL_INFO` 0xab, `DPD_PRE_CAL_INFO` 0xac.

**Read 1, CONN_INFRA SYSRAM under Linux** (no module load, no restart, about 10 s):
```
sudo env MAIN_SESSION_RUNS_THIS=1 python3 -I sysram-read.py --iface wlp6s0 --out EVENING/sysram-before.txt
```
- Run it once after the driver starts and before any 5 GHz use, and once after a 5 GHz attempt (`--out .../sysram-after.txt`).
- It reads the Windows file's SYSRAM span (478 words) through mt7921's own debugfs path: `regidx`, then `regval`, with the L1 remap.
- It accepts only addresses in 0x7c050000-0x7c05ffff and puts `regidx` back.
- Hand both files to the lane. The comparison with the Windows file (non-zero words, the same layout) is done there, because that file holds the card's address and stays in the lane.
- Caveat: the firmware and patch builds differ (Linux 20260724, Windows 20241115), so a differing word is a lead, not a proof.

**Read 2, the firmware's events at start and at the first 5 GHz use** (one reload of the shipped driver, no unsigned module, no restart):
```
sudo env MAIN_SESSION_RUNS_THIS=1 bash trace-joins.sh --iface wlp6s0 --out EVENING/events -- \
	sh -c 'rmmod mt7921e && modprobe mt7921e && sleep 20 && env MAIN_SESSION_RUNS_THIS=1 bash measure.sh --iface wlp6s0 --profile HOME --ap 5GHz=BSSID5 --joins 2 --out EVENING/events/measure'
```
Then read `grep '^event ' EVENING/events/attempts.txt`. It shows every firmware event by name, with its extended id and its length, in the order each kind first came. A calibration-type event, at start or at the first 5 GHz attempt, would show here; none is known in mt76's tables.

## Reading a join from both ends, and a read that proves its own path (row 1019, sixth continuation)

**Two groups of the card's frames, word by word** (no card needed, the traces only):
```
python3 -I compare-frames.py --joins \
	--a EVENING/events/trace.txt:auth:answered,freq=2412 --name-a router \
	--b EVENING/mirror/mirror-ch1/trace/trace.txt:auth:attempts=1-6 --name-b A10
```
- A group is `TRACE[:KIND[:SELECT]]`: the frame kind (auth, action, probe-resp, data...), then the frame's own status (`acked`, `ack-timeout`, `none`) or the client attempts (`answered`, `timeout`, `attempts=1-6`, `freq=2412`, comma-separated).
- It prints every field of the transmit descriptor, of the status record and of the firmware's TX_DONE event for each group, then the fields whose values differ. With `--joins`, every command the driver sent from cfg80211's `rdev_auth` to the first authentication frame (station record, channel request and its grant), and the first attempt of each group compared command by command.
- What it showed on 2026-11-30: an answered authentication to the home router and an unanswered one to the A10, both at 2412 MHz and CCK 1 Mb/s, are the same descriptor and the same 14 commands. What differs between frames that come back acknowledged and frames that never do is the hardware queue: ALTX0 (every management frame before the station has rates) against an AC queue (after association).

**Retry gaps on 2.4 GHz read "unclear".** An acknowledged try makes mac80211 wait 100 ms after its status, so a gap under 90 ms is always "no-ack". A longer gap means "acknowledged" only when an unacknowledged try reports fast: true for the card on 5 GHz (10 to 11 ms). At 1 Mb/s on 2.4 GHz the card's unacknowledged tries took 41 to 104 ms, once 477 ms, to report, each with an ACK-timeout status. So peer_steps.py and count_joins.py now take the frequency (`--freq MHZ`; peer-join.sh passes the one it reads) and say "unclear" for a 90 to 600 ms gap off 5 GHz or with no frequency. Before this, three of the card's tries on channel 1 were counted "acked-no-answer" against its own status records.

**Read 1 proves its path first.** sysram-read.py reads two control words through the same regidx/regval path and L1 window, before and after the ranges:
- MT_HW_CHIPID 0x70010200: low 16 bits 0x7922 on this card;
- 0x18000140, CONN_INFRA's WFSYS reset on connac2: bits 0 and 4 set while the card runs.

When either reads otherwise it writes why and exits 3, "path not proved", having read no range. It now reads both the host alias page 0x7c050000 and the connac2 bus page 0x18050000 (default: both Windows spans, 956 words):
```
sudo env MAIN_SESSION_RUNS_THIS=1 python3 -I sysram-read.py --iface wlp6s0 --out EVENING/sysram-2.txt
```

**The A10's bench lock against a long series.** `--lock-wait` (default 300 s per channel and role in ap-channel-test.sh, 900 s used on 2026-11-30) is a wait for one holder's job to end, not for a queue. Another series holds the lock for its whole run: about 25 s per channel plus 45 s per failing join, so a four-channel series of 3 joins each can hold it for 10 minutes or more. Give `--lock-wait` at least the other series' whole length, or run the two series one after the other. Not built yet: the summary does not say how long the holder has held the lock.

**What the A10's throwaway access point leaves behind.** NetworkManager's shared mode (the mirror's `ap-test.sh --serve`) loads netfilter modules for its NAT and leaves them loaded: nf_conntrack_ and nf_nat_ ftp, h323, irc, sip and tftp, nf_reject_ipv4, nft_ct, nft_reject and nft_reject_ipv4 (14 counted on 2026-11-30). The baseline check compares Wi-Fi, NetworkManager's state, autoconnect and the connection, not modules, so it says "as found" with them loaded. They do nothing until a rule uses them. Unloading them is the main session's choice on the A10 (`modprobe -r` of each, in reverse order of `lsmod`'s "Used by").

## The test set for the management queue, the records' content, and the second machine without counters (row 1019, seventh continuation)

**Set c13-v7.3.4+mgmt-ac-queue** (`/var/lib/sparky-lanes/mt7922-frames-1019/linux-side/sets`, its line in that folder's SHA256SUMS):
- mt7921e of v7.3.4 without `MT_DRV_HW_MGMT_TXQ` (one line, mt7921/pci.c:265), so that mt76/tx.c:680-688 leaves a management frame on its AC queue instead of moving it to ALTX0. It is a test, not a fix.
- The other four modules are the same v7.3.4 source. In the binary, mt7921e's `drv_ops` driver-flags word reads 0x21 against 0x31 in the control set c0.
- Load it with swap-modules.sh (no restart) and record with trace-joins.sh as always: `sudo env MAIN_SESSION_RUNS_THIS=1 bash swap-modules.sh /var/lib/sparky-lanes/mt7922-frames-1019/linux-side/sets/c13-v7.3.4+mgmt-ac-queue`, then the mirror and the access-point role with the A10 on channels 1 and 44 and the client on the router's 5 GHz, then restore-modules.sh.
- **It counts as loaded and acting** when the authentication's descriptor word 0 carries queue 0x03 (AC03, bits 31:25) instead of 0x10 (ALTX0): w0 = 0x0600003e where the shipped driver writes 0x2000003e (compare-frames.py shows it as `Q_IDX 0x3 (AC3)`).
- **Its outcomes:**
  - frames acknowledged and joins working on the AC queue: the queue decides;
  - the same failure on the AC queue: it does not, and what the firmware knows of the peer before association is next (the records below);
  - a new failure (frames held, no status, deauthentications that do not leave): the queue matters but the test cannot say how. Restore the shipped modules.

**What the driver tells the firmware about the peer.** trace-joins.sh's record probes now carry their content:
- `mt1019_starec`: each station record's entry, state and peer address;
- `mt1019_adddev`: the device record's own address, own-MAC index, band index and entry;
- `mt1019_addbss`: the BSS record's BSSID, entry, interface type and the channel's frequency.

The addresses are named by maskmap.py like every other ("card", "addr-N"); the probes are refused on another kernel than the one whose headers gave the offsets. read-trace.py then prints one line per attempt:
`records of attempt N: station record: entry 1, state none, peer address in the record: the attempt's access point; device record: own address the card's own address, own-MAC index 0, band index 0; BSS record: ... | station entry 1 named the attempt's access point when the frame left`.
A trace recorded before this says "not captured".

**The way back and the baseline.**
- (superseded on 2026-11-30: no connection is brought back) ap-test.sh then waited for the connection that was active before, up to 60 s, and says "the connection active before the run is up again (N s)" or "connection not back (state N) after 60 s".
- It reads its baseline only once NetworkManager has left its in-between states (40 to 90), waiting up to 60 s and saying so otherwise.
- The baseline line says "its connection up", "another connection up" or "no connection", never the connection's identifier. It printed the UUID before, by a shell expansion slip.

**The bench lock's holder.** When the lock is taken, ap-test.sh and peer-join.sh say who holds it and for how long: "held by a job of process N (NAME), running for S s". The process that took it comes from /proc/locks; with `flock(1)` that is a short-lived command, so the name and time otherwise come from the oldest other process that has the lock file open.

**The A10's readings without debugfs.** Its kernel (ours, 7.3.4-stereo3d18-v3) has CONFIG_ATH10K_DEBUGFS, CONFIG_ATH10K_DEBUG, CONFIG_ATH10K_TRACING and CONFIG_CFG80211_DEBUGFS off, as Debian's configuration has them. So it has no fw_stats and no count of frames with a bad checksum. What it has, read-only, run by the main session on the A10 around a mirror on channel C:
```
iw reg get > EVENING/a10-reg.txt                                  # why its no-IR channels moved
python3 -I nl80211probe.py survey wlan0 > EVENING/a10-survey-once.txt
python3 -I nl80211probe.py survey wlan0 600 1 > EVENING/a10-survey.txt &   # start before the mirror, one sample a second
# ... the mirror (ap-channel-test.sh --role mirror on the station) ...
```
plus the access point's own lines, which ap-test.sh --serve already counts ("the card heard (nl80211 RX frame)"). Laid out as asked:
- **Frames from the card that arrived with a bad checksum:** not readable on this kernel.
- **Receive time while the card transmitted:** the survey's busy time per second on the A10's channel at the seconds of the card's tries. The samples carry realtime; the card's tries are in the station's kernel lines. 15 transmissions at 1 Mb/s are about 40 ms of air per try.
- **No energy at all:** busy time at the idle level through the card's tries.
- If the survey's active time does not move between samples, the A10's driver does not update the channel in use, and the line says that the run shows nothing either way. hwsim does this in the guest.

## The acknowledgement itself: the timing registers, the BSS record first, and tests without a restart (row 1019, eighth continuation)

**Read first: c13 changed nothing, and the peer record was right.** With the management queue moved to AC03 (the set acted: w0 = 0x0600003e), the failure was the same. With the shipped modules the station record named the attempt's access point when the frame left. So neither the queue nor a wrong peer decides.

**T1, the timing registers, read only** (timing-read.py, no module load, no restart).
- In v7.3.4 the driver writes SIFS, the slot and the CCK and OFDM acknowledgement timeouts only in `mt792x_mac_set_timeing()` (mt792x_mac.c:35-75).
- That is called from `mt7921_set_channel()`, which mac80211 does not reach for a channel-context driver, and from the coverage-class setter. SIFS is taken from `phy->mt76->chandef`.
- Read what the hardware holds:
```
sudo env MAIN_SESSION_RUNS_THIS=1 python3 -I timing-read.py --iface wlp6s0 --out EVENING/timing-24.txt      # connected on 2.4 GHz
sudo env MAIN_SESSION_RUNS_THIS=1 bash trace-joins.sh --iface wlp6s0 --out EVENING/t5 -- sh -c '
  env MAIN_SESSION_RUNS_THIS=1 python3 -I timing-read.py --iface wlp6s0 --out EVENING/timing-5.txt --watch 90 --every 0.05 &
  env MAIN_SESSION_RUNS_THIS=1 bash measure.sh --iface wlp6s0 --profile HOME --ap 5GHz=BSSID5 --joins 2 --out EVENING/t5/measure; wait'
```
- The watch prints each change with its CLOCK_MONOTONIC stamp, the clock of the trace, so a change at a join's channel switch lines up with it. Each read wakes the chip, so the watch keeps it awake for its 90 s.
- **What a result means:**
  - SIFS 10 µs while the card works on 5 GHz, or acknowledgement timeouts shorter than the driver's (CCK 231 µs, OFDM 60 µs), is turnaround timing nobody set for that band;
  - the driver's values for each band, set at each switch, clear the timing registers.

**T1 and T3 as measured on the station (2026-11-30).**
- Connected on 2412 MHz: CDTR, ODTR, ICR0 and TRCR0 read 0x00000000. TCR0 read 0xc2000011, CTCR0 0x00cf323f, the arbiter showed transmit and receive enabled, and ACR0 read 0x9.
- After the coverage class was set to 0 and then 10 (the driver's own write path), the four still read zero, and 5 GHz joins failed as before.
- So on the MT7922 the driver's timing writes do not land at those offsets, while the same 1 KB window holds live registers:
  - the writes are not under a false condition (`MT76_STATE_RUNNING` was set);
  - they take the same fixed map as the read (0x820e4000 to BAR 0x21000, mt7921/pci.c:72).
- The firmware keeps the chip's interframe timing elsewhere. As a lever, the coverage class changes nothing.

**T2, the set c14-v7.3.4+bss-before-sta** (one module load, no restart): `swap-modules.sh /var/lib/sparky-lanes/mt7922-frames-1019/linux-side/sets/c14-v7.3.4+bss-before-sta`, then the three roles with trace-joins.sh, then `restore-modules.sh`.
- For a client, mt7921 sends the BSS record at station add, before the station record and before the authentication. That is where it sent it until 1b97dd17 ("mt76: mt7921: fix sta_state incorrect implementation", Sean Wang, 2021-06-12), and where mt7925 sends it ("should update bss info before STA add"). The association-time call stays.
- A test, not a fix. In the binary, `mt7921_mac_sta_add` in mt7921-common.ko calls `mt76_connac_mcu_uni_add_bss` once (none in c0).
- **It counts as loaded and acting** when each attempt's records line reads "BSS record: enabled, BSSID the attempt's access point" (an `mt1019_addbss enable=1` before the attempt's `mt1019_starec`).
- **Outcomes:**
  - joins and acknowledgements working: the firmware needs the BSS before the first frame;
  - the same failure: it does not;
  - a new failure: restore.

**T3, the coverage class** (nl80211, no module load, no restart).
- `iw phy PHY set coverage 0` makes the driver write the timing registers now, for the band `phy->mt76->chandef` holds. Read T1 before and after, then a 5 GHz join and the mirror on channel 1.
- `iw phy PHY set coverage 10` lengthens both acknowledgement timeouts by 30 µs.
- Undo: coverage 0 writes the driver's values, not the ones found. The values found come back only with a reload of the shipped driver (`rmmod mt7921e && modprobe mt7921e`, no restart).
- It separates "an acknowledgement arrives after the card stopped waiting" (a longer timeout helps) from "it never arrives at the card" (no change).

**T4, the card's power saving off for one run.**
- `cat` then `echo 0 >` `/sys/kernel/debug/ieee80211/PHY/mt76/deep-sleep`, and the same for `runtime-pm` (mt7921/debugfs.c:283, 289).
- Undo: write back the value read. The kit's cardsnap.py records both before and after.
- It separates a receiver held asleep or late after its own transmission from a timing or front-end fault.

**Already in the kit, not run yet:** WF0 alone (`nl80211probe.py set-antenna wlp6s0 0x1`, radio off and on; undo 0x3). The 5 GHz receive levels of today's c13 run read chain 0 -55 against chain 1 -68 dBm (2.4 GHz: -56 and -55).

**Which frames come back acknowledged** (ack-table.py, traces only). `python3 -I ack-table.py --queue ac TRACE...` counts the status records by rate, kind, queue, power, shared-antenna bit and the time since the previous transmission and reception.
- Across the station's traces, after association on the AC queues: HE-SU data under rate control 87 of 99 acknowledged; legacy fixed-rate frames CCK 1 Mb/s 21 of 319 and OFDM 6 Mb/s 0 of 323.
- The registered responses to HE frames are legacy OFDM, so the card receives an OFDM response in the turnaround after a multi-stream transmission. What fails is the legacy single-stream frame.
- Rerun ack-table.py on every new recording (T1 to T5, c14): a test that changes this split has touched the cause.

**T5, WF0 alone** (already in the kit). Legacy frames leave on one transmit path while HE data use both. The card's 5 GHz receive levels read chain 0 -55 against chain 1 -68 dBm.
- Steps: `nmcli radio wifi off`, `nl80211probe.py set-antenna wlp6s0 0x1`, `nmcli radio wifi on`, the three roles with trace-joins.sh, then ack-table.py.
- Undo: the same with 0x3.
- What it shows: legacy frames acknowledged with WF0 alone point at the other path. No change clears the chain choice.

**Reading T5 and later runs per frame.** ack-table.py's last block prints, per rate, the transmission at which acknowledged frames got through (the firmware's TX_DONE count). On the station, CCK 1 Mb/s acknowledgements came at the first transmission 21 of 24 times, HE ones 26 of 59. A legacy frame gets through at once or not at all. A test that makes legacy frames recover on retries, or raises their share, has touched the cause.

**Not proposed:** an RTS threshold change. No frame was sent with protection (descriptor RTS bit 0 in 7,778 descriptors), the firmware reported no RTS timeout in 1,259 status records, and the threshold set at start is 2347 bytes (mt7921/init.c:80).

## The RTS the chip adds by itself: set c15 (row 1019, tenth continuation)

**c15-v7.3.4+mgmt-as-group** (`/var/lib/sparky-lanes/mt7922-frames-1019/linux-side/sets`, its line in that folder's SHA256SUMS). One change in mt76-connac-lib: every unicast management frame gets `MT_TXD2_MULTICAST` (descriptor word 2, bit 10), so the chip sends it the way group-addressed frames are sent, once and without the RTS protection it adds to unicast frames by itself.
- This is the bit Devin Wittmayer's mt76-next patch of 2026-11-28 sets for injected no-ack frames, after his listener saw an MT7922 send an RTS nobody answered.
- A test, not a fix: the hardware no longer waits for the acknowledgement of these frames, and mac80211's own three tries remain.
- Load: `swap-modules.sh /var/lib/sparky-lanes/mt7922-frames-1019/linux-side/sets/c15-v7.3.4+mgmt-as-group`, then the three roles with trace-joins.sh, then `restore-modules.sh`. No restart.
- **It counts as loaded and acting** when the authentication's descriptor word 2 reads 0x8000240b instead of 0x8000200b. compare-frames.py shows `MULTICAST 1`.
- **Read the result from the peer, not from the card's status record**, which no longer waits for an acknowledgement:
  - the A10's access point lines counting the card's authentications (until now 0);
  - the A10 finding the card's 5 GHz access point by its probe responses;
  - the router's 5 GHz answering;
  - the joins.
- **Outcomes:**
  - the peers now hear the card's management frames and answer: an RTS the chip adds by itself was holding them, and the fix is to stop or address that RTS;
  - nothing changes: the frames are lost on the air for another reason;
  - joins that start but stop later (association, key exchange): the management frames got through and the next unicast frames on the AC queues meet the same wall.

**Without a module, the RTS threshold is no lever.** His notes say changing it, raising the packet threshold to 0xff, or turning protection off left the RTS in place. The one thing worth one run is the threshold at 0 (`NL80211_ATTR_WIPHY_RTS_THRESHOLD` 0: every frame protected by length) to see whether the status record ever reports an RTS timeout. Undo: 2347, the driver's start value, not "off" (which sends 0xffffffff).

## The fixed-rate block as the variable, the chip's own fields, and the peers' protection (row 1019, eleventh continuation)

- **Set c16-v7.3.4+mgmt-rate-control** (candidates/README.md): unicast management frames without the fixed-rate fields, so the firmware picks their rate from the station entry. Load and read it as c13 to c15: `swap-modules.sh /var/lib/sparky-lanes/mt7922-frames-1019/linux-side/sets/c16-v7.3.4+mgmt-rate-control`, the roles run (`ap-channel-test.sh --roles client,ap,mirror --channels 1`), `restore-modules.sh`. Its sign in `trace.txt`: the authentication's w2 0x0000200b and w6 0x00000000; the status record's rate is the firmware's choice (a failed frame shows the last rate of its retry chain).
- **ack-table.py --frames fixed|rate-control --kind KIND**: keeps one side; three more columns, the TX_DONE reason and flag and the time since the last beacon heard on the radio's channel. On the station's 2026-11-30 traces: 574 fixed-rate authentications with a status record, 0 acknowledged, whatever the shared-antenna bit (0 of 74 and 0 of 500), the TX_DONE reason (0 in all 517 with one), the flag (3 in all) or the beacon gap. A management frame that is answered almost never brings an acknowledged status record: of 147 answered authentication tries, 132 had no record, 15 only a TX_DONE "flushed" (status 5, reason 14, flag 1: dropped when the join window ended right after the answer) and 4 an ACK timeout after 15 transmissions (answered all the same); 0 of 40 association requests and 0 of 574 authentications with a record were acknowledged. For these frames the status stream reports failures only, and the peer's answer is the witness of success.
- **nl80211probe.py elements IFACE BSSID [FREQ]** (read only; no scan is started, it reads the kernel's scan results): one access point's rates with the basic ones marked, short preamble and slot, the ERP element's three bits, the HT operation's protection field and its two presence bits, the HE operation's TXOP duration RTS threshold. No address or name is printed. For the main session, on the station while it holds both peers in its scan list (the home router's two BSSIDs, the A10's access point while it runs): `python3 -I kit/nl80211probe.py elements wlp6s0 BSSID [FREQ]`; on the A10 the same for the card as access point, with the A10's interface. Test: tests/test_elements.py.
- **Why a fixed transmit power over nl80211 did not act**: mt7921 has real channel contexts (`add_chanctx`, mt7921/main.c:1602), so mac80211 never sets `hw.conf.power_level` (`ieee80211_calc_hw_conf_chan` returns 0 when `!local->emulate_chanctx`, net/mac80211/main.c:107; `ieee80211_set_tx_power` calls `ieee80211_hw_conf_chan` only for emulated contexts, cfg.c:3840), while mt76 reads only `2 * hw->conf.power_level` and takes 0 as 127, no limit (mt76_connac_mcu.c:2238 and 3043). The user's level lands in `bss_conf.txpower` through `BSS_CHANGED_TXPOWER`, which mt7921 does not handle (mt7996 does, mt7996/main.c:1040). The table: "tmac" (applied) is the "user" row plus 4 half-dB in all 56 snapshots, on every channel and rate, also where "user" is 0.
- **The data check**: rate-controlled data frames whose status shows a legacy rate are 418 in the traces, 412 of them after all 15 transmissions (the tail of a retry chain that began at HT or HE rates); one was acknowledged at its first transmission, at CCK 1 Mb/s on 2.4 GHz to the router (TID 7). No rate-controlled frame began at a legacy rate on 5 GHz, so the traces cannot tell the fixed-rate block from the legacy rate: that is set c16's question.

## Three sets, the records' own bytes and the efuse map (row 1019, eleventh continuation, second part)

- **c16's result read from its raw words.** The 5 GHz authentications under the firmware's rate selection reported t0 0x1c018000 (TX_RATE 0: CCK 1 Mb/s, ACK timeout), t1 0x00290124 (power 36), t2 0x3c0103c0 (LAST_TX_RATE 7, the eighth entry of the rate table; shared antenna; entry 1; delay 960 against about 270 for fifteen OFDM 6 tries). Not an unset field: the firmware's retry chain for the peer ended at CCK 1 Mb/s on channel 44, at the 5 GHz table's CCK row (tmac 36, user N.A). The station record, by the source and the trace's order, carried 5 GHz (the 5220 MHz context assigned before it); the BSS record still described channel 1 from the last disassociation. Set c19 tests whether that record decides the fallback.
- **Sets c17, c18, c19** (candidates/README.md): the fixed-rate power offset with a run-time parameter (0 is the control in the same load), the read-only efuse file, c14 plus c16.
- **The records' own bytes** (probe `mt1019_mcusend` on `mt76_mcu_skb_send_and_get_msg`): every station record that begins with the basic TLV and every BSS record that begins with the basic or RLM TLV; a key or a beacon's content is never captured (the filter reads each message's first TLV tag). maskmap.py rewrites each message into its decoded fields before anything is written. The records line then adds "station record's bytes: PHY type, basic rates, legacy rates, state" and "BSS record's bytes: PHY mode, non-HT basic PHY; BSS channel and band". Traces from before 2026-11-30 evening have none of this ("not captured").
- **The efuse map**: `efuse-read.py DUMP [--compare REF]` names 31 places from mt7921's own map and the siblings' (mt7615 with its MT7663 part, mt7915) as leads, never printing an address field, finds runs shaped like power tables and rate deltas by shape alone, and lists the blocks that differ from a reference. `efuse-reference-from-page.py PAGE.html` turns a page's hex table into a reference with its addresses blanked. A public MT7961 (MT7921) default map is in evidence/references/ (Ezurio's Sona MT320 tutorial, `wifitest -H 1`, read 2026-11-30); no MT7922 map is public as far as the search went, and linux-firmware (firmware-mediatek 20261019-1) carries default eeprom files for mt7915, mt7916, mt7981, mt7986 and mt799x only.
- Tests: tests/test_records.py (the records' bytes, raw and rewritten, no address), tests/test_efuse_read.py, tests/test_efuse_reference.py; tools/efuse-blank-test.sh compiles c18's own function against stubs.

## The Wi-Fi baseline is disconnected; a shared channel, measured from the chip's side (row 1019, continuation 12)

- **Rule (Daniel, 2026-11-30): the home network is not to be, or stay, connected on Wi-Fi on the station or the A10; both use cable.** No script of the kit brings a connection back after a run: ap-test.sh, peer-join.sh, measure.sh, return-card.sh, restore-all.sh and airwatch.py each take their own activation down, put the autoconnect flag and the radio switch back as found, and leave the interface disconnected; a connection found active when a run starts is named once as not brought back. `baseline: NOT as found` now means a Wi-Fi connection is up after the run (or the radio switch or autoconnect flag differs); nothing waits for NetworkManager's state 100. lib.sh's `nm_reconnect` and `nm_wait_back` are gone; `nm_leave_disconnected` says the line.
- **The client role against the home router is retired.** measure.sh refuses with a plain line unless `--test-network` says the profile is a throwaway or named test network (a profile named `mt1019-*` counts as one); ap-channel-test.sh's `client` role needs `--test-network` too. A shared channel is measured with the card as access point on it (`--role ap`) and the A10 and the phone as peers.
- **channel-view.py** (read only): once a second, the card's own survey of the channel in use (busy, rx with other networks, own-BSS rx, tx), the driver's ethtool counters, and three MIB words mt792x never reads (0x820ed048 primary CCA busy; 0x820ed04c and 0x820ed050, mt7915's secondary CCA busy and primary energy-detect time, leads on this chip), control word first and last. For the main session: with the card as access point (`ap-test.sh --serve`, or the per-channel test) on 149, 44 and 11 in turn, `MAIN_SESSION_RUNS_THIS=1 python3 -I kit/channel-view.py --iface wlp6s0 --seconds 60 --out view-ch<N>.txt` while it serves. Read: on a shared channel, "other networks" rises; if "busy" does not rise with it (the summary's "busy time is below the other networks' airtime received in them" line), the chip does not count others' frames as busy and transmits into them.
- **The retry spacing, from the traces** (TX_DONE's delay in microseconds, the status record's TX_DELAY in 32-microsecond units, measured: their ratio is 32.0): a failed authentication's 15 tries on the management queue (ALTX0) take 8.7 ms at OFDM 6 on 5 GHz (p10 8.4, p90 about 10, every run alike) and about 50 to 70 ms at CCK 1 on 2.4 GHz; on an AC queue (set c13) the same tries took 127 ms, and failed the same.

## The channel view read: what each column is on this chip, and the enables (row 1019, continuation 13)

- **`channel-view.py --enables`** (read only): the registers mt792x_mac_init_band() writes to switch the counters on, read at the start and the end on both bands (MIB SCR1's TXDUR_EN and RXDUR_EN, RMAC MIB_TIME0's and MIB_AIRTIME0's RXTIME_EN), with TMAC CTCR0 as the witness that a write of the same function landed; and, each second, two raw anchors (0x820ed010, mt7915's beacon transmit count; 0x820ed020, mt7915's channel idle count) that say which MIB layout this chip follows. For the main session, with the card as access point on 149 and on 6: `MAIN_SESSION_RUNS_THIS=1 python3 -I kit/channel-view.py --iface wlp6s0 --seconds 30 --enables --out view-enables-ch<N>.txt`.
- **What the six runs of 2026-11-30 say, column by column:** the survey's busy (SDR9, 0x02c), rx (0x058 plus the OBSS airtime) and own-BSS rx are zero everywhere; its "tx" (0x054) is zero on 5 GHz and erratic on 2.4 GHz, up to 11 s in one second, so not a transmit time (mt7915's layout puts the CCK demodulator's ready time there); 0x048 counts the card's own transmissions (4.0 ms a second on 149, 36 and 44 alike, the beacons' airtime, plus 4 ms in each second with a probe exchange) and not the other networks' 30 frames a second on 44; 0x04c stays near 0xFFFFFF (not read-clear here); ethtool's tx_mpdu counters never moved because no data was sent (the view prints a counter only when it moves).
- **The card's probe responses on 2.4 GHz** do not explain the large "tx": 186 of 245 in our traces went without acknowledgement (hostapd's way for a broadcast probe request: once, no retries), 48 failed all 15 tries, 0.1 a second overall.

## The MIB block as a map (row 1019, continuation 14)

- **`mib-map.py`** (read only): the whole band 0 WF_MIB window of the fixed map (0x820ed000-0x820ed7fc, 512 words) and the RMAC airtime words (0x820e5380-0x820e53c8), raw, every 0.5 s, with ethtool's rx_mpdu_cnt beside each sample; control word first and last; regidx put back; any address outside those two windows refused before the first read. Its header names the words the driver itself reads and clears (their counts since the driver's last read go to the file for the run). For the main session, with the card as access point on 149, 44, 6 and 1 in turn: `MAIN_SESSION_RUNS_THIS=1 python3 -I kit/mib-map.py --iface wlp6s0 --seconds 30 --out map-ch<N>.tsv`; then `python3 -I kit/mib-map-read.py map-ch149.tsv map-ch44.tsv map-ch6.tsv map-ch1.tsv`.
- **`mib-map-read.py`**: per word and run, constant, counting (a wrap allowed) or read-clear; the rate per second; the correlation with the frames received in the same interval; the runs side by side with each run's ratio to the first. A word that moves with the other networks' traffic rises from 149 to 44 (and from 6 to 1) and follows the frames received.
- **Why RMAC MIB_TIME0's enable does not stay:** the register at RMAC 0x3c4 with RXTIME_EN in bit 30 is mt7615's (connac1) definition (mt7615/regs.h:376-378, init.c:168), carried into mt792x_regs.h:253-255; mt7915, the connac2 generation these chips belong to, has no such register and switches receive time on through AIRTIME0 at 0x380 only (mt7915/regs.h:566-567, init.c:569), which on the MT7922 does stay (0x400a0000). So the most likely reading is a wrong address for connac2, not a bit that clears itself.

## The words named, and the tests that remain (row 1019, continuation 15)

- **The words, named by behaviour** (evidence/station/mib-map, four 30 s maps; per 0.52 s sample; microseconds where a time): 0x820ed024 is the channel busy time including the card's own transmissions (2,016 a sample on 149, about the card's beacons; 11,258 on 44; 72,007 on 6; 98,346 on 1); 0x820ed7fc and 0x820ed030 are the busy time without the card's own transmissions, the others' airtime as the chip senses it (on every channel 0x024 minus the card's own time, within 3 to 5 percent: 44 gives 9,303 against 9,181); 0x820ed040 is the card's own transmit time (1,955 a sample on 5 GHz, its beacons), 0x820ed048 the same in 16 bits (it stops at 0xFFFF on 2.4 GHz); 0x820e5398 (RMAC, AIRTIME0 + 0x18) a receive airtime (387; 10,478; 37,696; 57,888); 0x820ed5b0 a receive time of the 5 GHz wide-channel traffic (8,301 on 44, about 650 on 2.4 GHz); 0x820ed7d8 two 16-bit counts, the high half following the frames received; 0x820ed020 far above any time (millions a sample): a count of something faster than microseconds; 0x820ed04c saturated. The driver's survey reads 0x02c and 0x058, constant zero on this chip, and 0x054, which is not a transmit time here.
- **What it says:** the chip senses the other networks, and on 44 it counts the channel busy for about 18 ms of each second by others (1.8 percent), about four networks' beacons. A frame sent at a random moment there finds the channel free 98 times in 100; 15 failures in 15 tries are not chance collisions. What the presence of other networks changes, beyond airtime, is the question.
- **The tests, cheapest first (the main session; the A10 and the phone):**
  1. A second network on a clean channel, under control: the card's access point on 149 with the phone watching (known: seen 4 of 4); then the A10 raises its anchor access point on 149 and listens, `MAIN_SESSION_RUNS_THIS=1 python3 -I kit/airwatch.py --iface wlan0 --freq 5745 --seconds 60 --card CARD --peer A10 --anchor` on the A10, while the phone keeps reading. If the phone stops seeing the card's network once another network is up on 149, the trigger is the other network's presence, not its airtime; airwatch counts the card's beacons on the air meanwhile (about 9.8 a second expected).
  2. The same on 44 (airwatch on 5220): are the card's beacons on the air on a shared channel at all? On the air and not listed by the watchers points at the receivers; absent points at the card not transmitting there.
  3. 2.4 GHz: the card's access point on 6 (no other network) against 1 and 11, joins counted with the A10 (`ap-channel-test.sh --role ap --channels "6 1 11"`).
  4. A peer next to the card on 44, joins counted: if distance changes nothing, the card's frames are not merely weaker than the others' at the receiver.

## Which networks the card fails beside (row 1019, continuation 16)

- **`nl80211probe.py elements-all IFACE [FREQ ...]`** (read only, a dump of the scan results, nothing scanned): every network numbered, never named or addressed, with its level, rates, HT, VHT and HE operation, BSS colour, spatial-reuse parameters, HE capabilities and the BSS load's station count (its clients). **`nl80211probe.py iface IFACE`**: the interface's own frequency, channel width and centre frequencies (the card while it serves). For the main session: on the A10 after `nmcli device wifi rescan`, `python3 -I -B kit/nl80211probe.py elements-all wlan0 2412 2462 5200 5220 5240 5745` (the networks on the failing channels, and the card's own network on 149 where the A10 sees it); on the station while the card serves on 44 and on 149, `python3 -I -B kit/nl80211probe.py iface wlp6s0`.
- **What we hold:** the home router's networks are 802.11ax (5 GHz: primary 44, 80 MHz centred on 42, BSS colour 42; 2.4 GHz: channel 1, 20 MHz, BSS colour 34); the A10's network is 802.11ac (no HE operation, no colour, no spatial-reuse element). The card fails where another network's beacons are on its primary (44, 40, 1, 11, 13), works beside the A10's network on 149 even at 9 percent busy, and on 36 (inside the router's block, where the router has no beacons).
- **0x7fc and 0x030** rose by only 2.7 ms a second under the A10's flood of broadcast frames at a basic rate, while 0x024 rose by 87: they count a kind of frame, most likely non-legacy (HT, VHT, HE) receive time; 0x024 is the general busy time.

## HE off for the access point, and what wpa_supplicant can switch (row 1019, continuation 17)

- **Sets c20 and c21** (candidates/README.md): the access point without HE capabilities, and the access point's BSS record without its HE and colour TLVs. Each is read through `nl80211probe.py elements-all` on the A10 (the card's beacon on 149) and by the phone's and the A10's lists on 44, 40 and 1.
- **No module-free control for HE:** the installed wpa_supplicant (2.11-7) knows `disable_ht`, `disable_ht40`, `disable_vht`, `disable_eht` and `max_oper_chwidth` among its network fields but not `disable_he` (built without HE overrides), so neither an access point nor a client join can be brought up without HE by a setting; NetworkManager exposes none of these.

## Proof without the card

Scenarios: ap-back and survey (seventh continuation), chan-green, chan-red, chan-mirror, chan-both (the access-point test per channel and its mirror, fourth continuation), measure-green, measure-red, ap-green, ap-red, ap-nm (the peer through NetworkManager, as the A10), restore (the way back to a machine's own network after `--anchor` and after peer-join.sh, green and red), air-green (`--anchor`), air-red (`--release`), swap, sets (every candidate set loads and unloads), vis (the visibility step, continuation 18), bringup (the bring-up counter, continuation 19), listen (the direct listener, continuation 20), calm (the calm step, continuation 22). hwsim puts no acknowledgement frames on its medium, so airwatch's acknowledgement count is proven only on real radios.
Card runs under other kernels: `tools/guest-build.sh SCRATCH debian:unstable guest-debian-unstable` (and `debian:stable guest-debian-stable`) builds an image with Debian's own kernel and firmware-mediatek in the same userland; the guest side is `guest/card-test.sh` (the access point on 5 GHz channel 36 and 2.4 GHz channel 11 through ap-test.sh, then the client through measure.sh if the card folder names a network). Proofs: `card-hwsim` (the guest side under each Debian image, a hwsim radio in the card's place) and `pass` (pass-card.sh and return-card.sh on an emulated e1000e behind an emulated IOMMU, with `guest/vfio-stub.py` standing in for QEMU).
`guest/` holds the proof run in a KVM guest booted from the published 7.3.4-stereo3d18 kernel with `mac80211_hwsim` radios: `hwsim_medium.py` plays the air (all frames passed, or the card's authentication frames dropped and reported unacknowledged), `proof.sh` runs one scenario per boot. Results and the red and green tables are in the lane's report.

`airwatch.py` and the station reading per chain build on the main session's `airwatch.py` and `nlsta.py` of 2026-11-30.

## A visibility step that cannot lie (row 1019, continuation 18)

- **`visibility.py`** (station side, root, `MAIN_SESSION_RUNS_THIS=1`): for each channel a new network name (never printed), an open, volatile access point on the card, then READS reads by each watcher: the phone (`--phone-scan 'adb shell cmd wifi start-scan' --phone-list 'adb shell cmd wifi list-scan-results'`, 20 s between them) and the A10 (`--a10 "ssh A10 'nmcli device wifi rescan ifname wlan0; sleep 8; python3 -I -B KIT/nl80211probe.py ssid-seen wlan0 {ssid}'"`; `{ssid}` and `{freq}` are filled in). Example: `MAIN_SESSION_RUNS_THIS=1 python3 -I -B kit/visibility.py --iface wlp6s0 --channels "149 36 44 40 48 1 6 11" --reads 3 --phone-scan ... --phone-list ... --a10 ... --out evidence/station/visibility-step/run.txt`.
- **Each read, per watcher:** "seen (level, age)" only for an entry of the run's name at the channel's own frequency younger than `--max-age` (25 s); an older entry "stale, not counted"; an entry at another frequency said so; "no verdict" when the watcher listed no fresh entry of any network (not alive in that read), never "not seen"; "not seen (watcher alive: N fresh entries)" otherwise. Ages are read with either decimal mark.
- **Beside every read, the card's own count:** 0x820ed040 (read-clear, through channel-view.py's reader, inside mib-map's windows) as milliseconds of transmit time a second; on 5 GHz also as beacons a second at 0.40 ms each (OFDM 6, 3.9 ms a second at 9.77 a second measured on this card in continuation 15; probe answers to the watchers' scans count in it too); "sent nothing in this read" below a fifth of one beacon's worth; on 2.4 GHz milliseconds only (a beacon's airtime there was never measured). Where mt76's debugfs is missing the output says so and carries no card line. Do not run channel-view.py or mib-map.py at the same time.
- **NetworkManager:** the kit's own lib.sh: the baseline read, the device's autoconnect held off for the run, each channel's profile brought up over the previous one (no disconnected gap), and at the end the card disconnected, the profiles deleted, the autoconnect flag and radio switch put back as found and the baseline reported (exit 5 when not as found). The output names no network and no address.
- **`nl80211probe.py ssid-seen IFACE SSID [MAX_AGE_MS]`** (the A10's side, read only): the entries of one network (matched, never printed) with frequency, level and age, and the count of fresh entries of any network.
- **Proof:** tests/test_visibility.py (20 checks: stale, other-frequency, empty and nothing-fresh watchers; comma ages; the card line on 5 and 2.4 GHz and at zero; a missing counter said; profiles swapped without a gap; exit 5); guest scenario `vis` (7 checks on hwsim: a watcher sees the run's network on 36 and 1; nothing private printed; hwsim's missing counter said; the baseline from lib.sh; the card left disconnected with no profile; autoconnect as found; a watcher that lists nothing gives no verdict).

## The bring-up as the unit to count (row 1019, continuation 19)

- **visibility.py, fixed:** a caller's command is filled by replacing `{ssid}` and `{freq}` only, so an awk program's braces stay as written (str.format had raised KeyError on them). Any exception or termination signal (TERM, HUP, INT) still runs the end step (card disconnected, profiles deleted, baseline reported); the output says why the step stopped, and the exit code is 6.
- **`bringup-count.py`** (station side, root, `MAIN_SESSION_RUNS_THIS=1`): COUNT bring-ups per channel and mode, each with a new network name. `cold` disconnects the card first and waits GAP seconds. `hop` brings a helper network up on another channel first (157, or 149 for 157; on 2.4 GHz 6, or 1 for 6), then the network over it without a gap. With `--trace` the activation alone runs inside trace-joins.sh for TRACE_SECONDS, and `bringup-records.py` reduces the trace to `bringup-NNN/record.txt`. Then SETTLE seconds and READS reads by the watchers, judged as visibility.py judges them, with the card's own transmit time. A bring-up is seen (any read saw it), unseen (no read saw it, every read had a live watcher) or no verdict. `summary.txt`: one line per bring-up, the counts per channel and mode, and the first difference between the first seen and the first unseen record in each. Example, about 75 s a bring-up: `MAIN_SESSION_RUNS_THIS=1 python3 -I -B kit/bringup-count.py --iface wlp6s0 --channels "149 44 36" --modes "cold hop" --count 10 --trace --phone-scan ... --phone-list ... --a10 ... --out evidence/station/bringups/run1`.
- **`bringup-records.py reduce TRACE / compare A B`:** one bring-up's steps in order, with times: every firmware command (name, length, first TLV tag, waits or not), the decoded BSS and station records, the record calls, every firmware event (a unified RESULT with its command and whole status, "REFUSED" when not 0), remain-on-channel and scan calls, power ownership, status records, hostapd's frames and mac80211's driver calls. Frames from the air are counted, not sequenced. compare gives the first step where two records part; times and run lengths are left out of the comparison.
- **trace-joins.sh, two additions:** probe `mt1019_mcucmd` (every firmware command: id, length, waits, first TLV tags; no byte of a message) and, on `mt1019_mcurx`, the unified answer's command id, sequence and 32-bit status. In 7.3.4 mt7921's parse_response returns that status unchanged, so a refusal other than 0xc0000001 reads as success to the caller (Felix Fietkau's "connac: return a negative error for a firmware status", mt76-next 2026-11-17, changes that). 25 probes in all.
- **Proof:** tests/test_bringup.py (23 checks), tests/test_visibility.py (23); guest `bringup` (8 checks: four traced bring-ups on hwsim, two cold and two hop, with a stand-in watcher seeing every other one and holding an awk program in its command; counts, records, the comparison, nothing private, the way back), and guest `vis`, `trace-ap` (25 probes accepted) and `chan-green` again.

## The direct listener, the reference watcher (row 1019, continuation 20)

- **`nl80211probe.py listen IFACE SSID FREQ CONTROL_FREQ [BUSY_WAIT_S]`** (the peer's side, root): one flushed scan (NL80211_SCAN_FLAG_FLUSH: the kernel's list emptied first) that only listens (no SSID given, so no probe request is sent), on the test frequency and one control frequency, retried every 0.5 s while the device is busy (NetworkManager's own scan included, up to BUSY_WAIT_S, default 15). It waits for its own result on nl80211's "scan" group (NEW_SCAN_RESULTS or SCAN_ABORTED for that interface), then reads the list. Lines, with no network name and no address:
  - `listen: passive and flushed on F and C MHz; started after N busy retries; results in T ms`
  - `test F MHz: heard in this scan (L dBm, from a beacon, last seen X ms after the start)` or `... not heard in this scan`. "Heard in this scan" means last seen (CLOCK_BOOTTIME) at or after the scan's start. "From a probe answer" when the entry carries NL80211_BSS_PRESP_DATA.
  - `the network heard at another frequency: M MHz (...)` when it is.
  - `control C MHz: K networks heard in this scan`: the liveness.
  - `verdict: heard`, `verdict: not heard (listener alive: K networks on the control frequency)`, or `verdict: no verdict (...)` (the control heard nothing, the scan could not start, was aborted, or gave no result).
- **The counter's A10 watcher:** `bringup-count.py --a10 "ssh A10 'sudo python3 -I -B KIT/nl80211probe.py listen wlan0 {ssid} {freq} 5220'" --listens 6` runs it six times per start after the settle. It reports, per start, the share heard ("A10 heard 4 of 6", listens with a live control), and per channel and mode the shares and their total. NetworkManager's rescan (`ssid-seen` after `nmcli device wifi rescan`) still works as the A10 command; it is the weak one, since it under-counts. The phone stays a second watcher (`--reads`, default 2) only where its list is shown alive on that band.
- **Why not `iw`:** `iw dev wlan0 scan freq F` without `flush` prints the whole old list, so an entry from an earlier scan looks heard. The step reads each entry's last-seen time against its own scan's start instead of parsing `iw`'s text.
- **Proof:** tests/test_listen.py (12 checks: a beacon heard now, a probe answer, an entry from before the scan, the network at another frequency, a live control, nothing heard anywhere giving no verdict, visibility's judge reading a listen, the counter's shares). Guest `listen` (6 checks: hostapd's control network on 5220 MHz, wlan2 listening; an absent network on a live control is "not heard"; the scan flushed, passive, on both frequencies; the counter's shares 3/3 and 3/3 with every listen "from a beacon"; nothing private; red: the control stopped gives no verdict).

## U-APSD and the WMM element (row 1019, continuation 21)

- **`nl80211probe.py elements` and `elements-all`** now print the WMM element from its own bytes: `WMM parameter element: QoS Info 0xNN (U-APSD 0|1, parameter set count N)`, where bit 7 of an access point's QoS Info is U-APSD. To read the card's beacon on the A10 after a flushed listen on 5745 MHz: `python3 -I -B KIT/nl80211probe.py elements-all wlan0 5745`.
- **What the sources say** (mt76 and mac80211 v7.3.4, wpa_supplicant 2.11): the card's access point under NetworkManager announces no U-APSD, and the card as a client asks for none. The WMM element's U-APSD bit and both roles are in the drivers page of the skills.

## The calm step, the verdict step (row 1019, continuation 22)

- **`calm-step.py`** (station side, root, `MAIN_SESSION_RUNS_THIS=1`): one run of the card's hotspot as a person uses it, with the loaded driver never changed. It replaces ap-channel-test's quick joins for verdicts. `--profile NAME` is the saved hotspot the phone knows; its name and passphrase are read as root and never printed (a passphrase kept in a person's wallet is not readable: the step stops before changing anything). The parts, each under its own heading in one file:
  1. the card's own scan of 36-48 and 149-165 (`elements-all`) and `occupancy`;
  2. the network up once on `--channel` or on the channel the occupancy reading chooses;
  3. a minute of the channel view;
  4. the listener for `--listen-seconds` (share heard);
  5. one join by the A10 through NetworkManager: `--a10-join "ssh A10 'sudo KIT/peer-join.sh --iface wlan0 --joins 3 --hold 300 --ip dhcp --deadline 900'"`, given name, passphrase, the card's address and the frequency on its standard input, with an iperf3 server on the access point's address while it runs;
  6. the network left up `--phone-minutes` (10), with every minute the phone's list (`--phone-list`, the `cmd wifi list-scan-results` table), its state (`--phone-state`: only whether it names this network and says connected) and the card's own count of joined devices.

  At the end the card is disconnected and the volatile profile deleted, with lib.sh's baseline (also on an error or a signal, exit 6). About 20 minutes. No network name, passphrase or address in the file.
- **`nl80211probe.py occupancy IFACE [CHANNEL ...]`:** per candidate channel, the networks of the scan results whose primary, 40 MHz pair or 80/160 MHz block covers it, with levels, and the channel row 1016's rule chooses. The rule, after Daniel's "keep the channels as high as possible": the highest channel no other network covers, 165 first; otherwise the weakest overlap, then the fewest networks, then the highest. A channel the radio's table marks disabled, no-IR or radar is not a candidate.
- **`peer-join.sh --hold S`** (with `--ip dhcp`): `--joins N` becomes up to N calm tries, `--calm-pause` (30 s) apart after a failed one. The first that connects is held S seconds with a ping to the access point every second, TCP both ways (20 s each) and a steady 20 Mbit/s UDP stream (60 s) when iperf3 is on both ends. Each missing tool is said, and the link is still held. No address is printed.
- **Proof:** tests/test_calm.py (15 checks: coverage of a 20 MHz, 40 MHz and 80 MHz network; the occupancy lines; the highest free channel, 165 first; a no-IR channel not a candidate; the weakest overlap; old entries not counted; a whole run with a stand-in station; an unreadable secret stops before anything). Guest `calm` (9 checks: the six parts; the highest free channel chosen; the network up once; the listener's share; one join held 15 s by the clock; nothing private; the saved profile untouched and no volatile profile left; the way back; peer-join.sh refusing `--hold` without `--ip dhcp`). The guest image has neither ping nor iperf3, so their summaries are proved only on real machines.
