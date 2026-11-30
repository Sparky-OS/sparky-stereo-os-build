#!/bin/bash
# trace-joins.sh --iface IF --out DIR [--buffer-kb N] [--no-probes] [--no-printk] -- COMMAND [ARG...]
# Records what tracefs already offers on the running kernel while COMMAND runs (measure.sh, which joins N times, or
# ap-test.sh, which lets a peer join the card's access point), then lays each join attempt out as one line
# (read-trace.py). No module is loaded or rebuilt, no restart, the radio's settings are not touched.
#
# What it changes, and how it is undone (also by restore-all.sh if this script is killed: see the journal lines):
#   - a tracefs instance of its own, instances/mt1019: its own buffer, clock and event switches; the global buffer,
#     its events and its clock are never touched. Undo: the instance is removed ("trace" in the journal).
#   - dynamic probe definitions in the group mt1019 (kprobe_events is one file for the whole system): on mt76's own
#     functions, each one only if the module that holds it is loaded and the kernel accepts it; enabled in the
#     instance only. Undo: every mt1019 definition is removed ("probes" in the journal).
#   - two marker lines in the kernel log, "mt1019-trace: start" and "... stop", to put the kernel's lines and the
#     trace on one clock. Nothing to undo.
# Events are taken from the running kernel's available_events (read, never assumed); a wanted event it does not
# offer, and a probe it refuses (with the kernel's own reason from error_log), are listed in DIR.
# Output, addresses replaced by stable names (the card's own "card", every other "addr-1", "addr-2" ... in the order
# first seen; the mapping is never written): trace.txt, kernel.txt, attempts.txt (the reader's lines), events.txt,
# events-missing.txt, probes.txt, probes-refused.txt, clock.txt.
source "$(dirname -- "$0")/lib.sh"
kit_gate
kit_need_root

iface="" out="" buffer_kb=4096 probes=yes with_printk=yes
while [ $# -gt 0 ]; do
	case $1 in
	--iface) iface=$2; shift 2 ;;
	--out) out=$2; shift 2 ;;
	--buffer-kb) buffer_kb=$2; shift 2 ;;
	--no-probes) probes=no; shift ;;
	--no-printk) with_printk=no; shift ;;
	--) shift; break ;;
	*) die "unknown argument $1 (the command to run goes after --)" ;;
	esac
done
[ -n "$iface" ] && [ -n "$out" ] || die "--iface and --out are needed"
[ $# -gt 0 ] || die "no command after --"
[ -e "/sys/class/net/$iface" ] || die "no interface $iface"
case $buffer_kb in '' | *[!0-9]*) die "--buffer-kb wants a number" ;; esac

tracefs=""
for d in /sys/kernel/tracing /sys/kernel/debug/tracing; do
	[ -e "$d/instances" ] && { tracefs=$d; break; }
done
if [ -z "$tracefs" ] && mount -t tracefs nodev /sys/kernel/tracing 2>/dev/null; then tracefs=/sys/kernel/tracing; fi
[ -n "$tracefs" ] || die "tracefs is not mounted and could not be mounted at /sys/kernel/tracing"
inst=$tracefs/instances/mt1019
[ -e "$inst" ] && die "$inst exists already (a run still going, or one killed: restore-all.sh removes it)"
grep -q '^[pr]:mt1019/' "$tracefs/kprobe_events" 2>/dev/null &&
	die "mt1019 probe definitions exist already (a run killed: restore-all.sh removes them)"

mkdir -p -- "$out"
raw=$(mktemp -d /run/mt1019-trace.XXXXXX)
defined=()
cleanup() {
	if [ -d "$inst" ]; then
		echo 0 >"$inst/tracing_on" 2>/dev/null || true
		echo 0 >"$inst/events/enable" 2>/dev/null || true
	fi
	if [ ${#defined[@]} -gt 0 ]; then
		local n left=0
		for n in "${defined[@]}"; do
			echo "-:mt1019/$n" >>"$tracefs/kprobe_events" 2>/dev/null || left=1
		done
		if [ "$left" = 0 ]; then kit_journal "undo probes mt1019"; else
			say "NOT RESTORED: some mt1019 probe definitions remain; run: grep mt1019 $tracefs/kprobe_events"
		fi
	fi
	if [ -d "$inst" ]; then
		if rmdir -- "$inst" 2>/dev/null; then kit_journal "undo trace mt1019"; else
			say "NOT RESTORED: could not remove $inst; run: rmdir $inst"
		fi
	fi
	rm -rf -- "$raw"
}
trap cleanup EXIT

# The events that place an attempt. mac80211's driver API tracer is always built in 7.3 (trace.o is always linked),
# cfg80211 has its own system, mt76 and mt792x theirs; printk:console carries every kernel message on the trace's own
# clock (printk_sprint(), kernel/printk/printk.c:2241 in 7.3.4), so mac80211's "authenticate with" and "send auth"
# lines need no clock alignment; --no-printk leaves it out (the reader then aligns kernel.txt by the markers).
wanted=(
	mac80211:drv_mgd_prepare_tx mac80211:drv_mgd_complete_tx mac80211:drv_return_void mac80211:drv_return_int
	mac80211:drv_hw_scan mac80211:drv_cancel_hw_scan mac80211:api_scan_completed mac80211:drv_sw_scan_start
	mac80211:drv_sw_scan_complete
	mac80211:drv_sched_scan_start mac80211:drv_sched_scan_stop mac80211:api_sched_scan_stopped
	mac80211:drv_remain_on_channel mac80211:drv_cancel_remain_on_channel mac80211:api_ready_on_channel
	mac80211:api_remain_on_channel_expired
	mac80211:drv_sta_state mac80211:drv_add_chanctx mac80211:drv_remove_chanctx mac80211:drv_change_chanctx
	mac80211:drv_assign_vif_chanctx mac80211:drv_unassign_vif_chanctx mac80211:drv_link_info_changed
	mac80211:drv_config mac80211:drv_flush mac80211:drv_start_ap mac80211:api_connection_loss
	cfg80211:rdev_auth cfg80211:rdev_assoc cfg80211:rdev_deauth cfg80211:rdev_disassoc cfg80211:rdev_connect
	cfg80211:rdev_disconnect cfg80211:rdev_scan cfg80211:rdev_abort_scan cfg80211:cfg80211_scan_done
	cfg80211:rdev_sched_scan_start cfg80211:rdev_sched_scan_stop cfg80211:cfg80211_sched_scan_stopped
	cfg80211:rdev_remain_on_channel cfg80211:rdev_cancel_remain_on_channel cfg80211:cfg80211_ready_on_channel
	cfg80211:cfg80211_ready_on_channel_expired cfg80211:rdev_mgmt_tx cfg80211:cfg80211_mgmt_tx_status
	cfg80211:cfg80211_rx_mgmt cfg80211:cfg80211_rx_mlme_mgmt cfg80211:cfg80211_tx_mlme_mgmt
	cfg80211:cfg80211_send_auth_timeout cfg80211:cfg80211_send_rx_assoc cfg80211:cfg80211_send_assoc_failure
	cfg80211:rdev_return_int cfg80211:rdev_return_int_cookie cfg80211:rdev_set_power_mgmt
	cfg80211:rdev_tx_control_port cfg80211:cfg80211_control_port_tx_status cfg80211:cfg80211_rx_control_port
	mt76:mac_txdone mt792x:lp_event
)
[ "$with_printk" = yes ] && wanted+=(printk:console)

# Dynamic probes on mt76 (v7.3.4 offsets; each one checked by the kernel when written):
#   txd     every frame's descriptor as written (mt7921e_tx_prepare_skb hands txd + MT_TXD_SIZE (32) to
#           mt76_connac_write_hw_txp, mt7921/pci_mac.c:44-49): words 0-3 and 5-7
#   txs     every transmit-status record (mt7921_mac_add_txs, mt7921/mac.c:447): words 0-4 (ACK, RTS and queue
#           timeout, rate, power, shared-antenna bit, delay, PID, antenna, timestamp; mt76_connac2_mac.h:141-174)
#   mcurx   every event from the firmware (mt7921_mcu_rx_event, mt7921/mcu.c): the header's length, eid, option and
#           extended id (struct mt76_connac2_mcu_rxd: len at 24, eid 28, option 30, ext_eid 32), and the
#           ROC grant's fields at its place (struct mt76_connac2_mcu_rxd, mt76_connac_mcu.h:123-137, TLVs at 36,
#           grant at 40: struct mt7921_roc_grant_tlv, mt7921/mt7921.h:71-87)
#   setroc  each ROC request (mt7921_mcu_set_roc: channel, length, type, token); setroc_ret mt7921_set_roc's result
#   abortroc, roctimer, rocwork, rocabortsync: the ROC's ends; hwscan, cancelscan, schedscan: scans in the firmware;
#   addbss, adddev, staupdate: the BSS, device and station records; drvown, fwown: low-power hand-overs
#   txdone  the firmware's TX_DONE event's own fields (pid, status, tx count, rate, power, reason, delay): for a
#           frame that succeeded the record words passed to mt7921_mac_add_txs can be all zero (row 1019, second
#           continuation), so the result is read here
#   rx      every received beacon and probe response: frequency, band, signal and the two chains' levels
#   efuse   the firmware's answer to the driver's efuse read (MCU_EXT_QUERY(EFUSE_ACCESS), 0x101ed, at
#           mt7921_mcu_parse_response()'s entry: the payload after the 36-byte struct mt76_connac2_mcu_rxd is
#           struct mt7921_mcu_eeprom_info, mt7921/mcu.h:41-45): block address, the valid flag v7.3.4 ignores
#           (openwrt/mt76 1152058a, Felix Fietkau, 2026-10-28) and the block's 16 bytes. It fires only while the
#           firmware starts (mt7921_load_clc reads the hardware type): record a reload of mt7921e alone
#           (rmmod mt7921e; modprobe mt7921e) to see whether this card's efuse block is written
# and two on cfg80211, for any driver (the access-point role: what the host's supplicant sends and hears):
#   mgmttx  each management frame sent through nl80211 (cfg80211_mlme_mgmt_tx, net/wireless/mlme.c:895): its frame
#           control (the kind: authentication, association response ...), its length, its cookie (the key of
#           cfg80211_mgmt_tx_status), the radio's and the interface's names (BTF fields fetched as strings: a char
#           array as "wdev->netdev->name:string", the wiphy's name through "dev.kobj.name"; "+0(...)" of the array
#           reads its bytes as a pointer and gives "(fault)"; a P2P device has no netdev and gives "(fault)")
#   mgmtrx  each management frame handed to user space (cfg80211_rx_mgmt_ext, mlme.c:1010): frame control,
#           frequency (kHz), signal, interface
probe_defs=(
	"mt76_connac_lib|p:mt1019/mt1019_txd mt76_connac_write_hw_txp w0=-32(\$arg3):x32 w1=-28(\$arg3):x32 w2=-24(\$arg3):x32 w3=-20(\$arg3):x32 w5=-12(\$arg3):x32 w6=-8(\$arg3):x32 w7=-4(\$arg3):x32"
	"mt7921_common|p:mt1019/mt1019_txs mt7921_mac_add_txs t0=+0(\$arg2):x32 t1=+4(\$arg2):x32 t2=+8(\$arg2):x32 t3=+12(\$arg2):x32 t4=+16(\$arg2):x32"
	"mt7921_common|p:mt1019/mt1019_mcurx mt7921_mcu_rx_event len=+24(skb->data):u16 eid=+28(skb->data):u8 seq=+29(skb->data):u8 option=+30(skb->data):u8 ext=+32(skb->data):u8 cid=+36(skb->data):u8 st=+40(skb->data):u32 tag=+40(skb->data):u16 bss=+44(skb->data):u8 token=+45(skb->data):u8 status=+46(skb->data):u8 chan=+47(skb->data):u8 band=+49(skb->data):u8 bw=+50(skb->data):u8 reqtype=+53(skb->data):u8 dbdc=+54(skb->data):u8 maxint=+56(skb->data):u32"
	"mt7921_common|p:mt1019/mt1019_setroc mt7921_mcu_set_roc freq=+4(chan):u32 duration=duration:s32 type=type:u32 token=token_id:u8"
	"mt7921_common|r:mt1019/mt1019_setroc_ret mt7921_set_roc ret=\$retval:s32"
	"mt7921_common|p:mt1019/mt1019_abortroc mt7921_mcu_abort_roc token=token_id:u8"
	"mt7921_common|p:mt1019/mt1019_rocwork mt7921_roc_work"
	"mt7921_common|p:mt1019/mt1019_rocabortsync mt7921_roc_abort_sync"
	"mt7921_common|p:mt1019/mt1019_staupdate mt7921_mcu_sta_update enable=enable:u8 state=state:u32"
	"mt792x_lib|p:mt1019/mt1019_roctimer mt792x_roc_timer"
	"mt792x_lib|p:mt1019/mt1019_drvown __mt792xe_mcu_drv_pmctrl"
	"mt792x_lib|p:mt1019/mt1019_fwown mt792xe_mcu_fw_pmctrl"
	"mt76_connac_lib|p:mt1019/mt1019_hwscan mt76_connac_mcu_hw_scan"
	"mt76_connac_lib|p:mt1019/mt1019_cancelscan mt76_connac_mcu_cancel_hw_scan"
	"mt76_connac_lib|p:mt1019/mt1019_schedscan mt76_connac_mcu_sched_scan_enable enable=enable:u8"
	"mt76_connac_lib|p:mt1019/mt1019_addbss mt76_connac_mcu_uni_add_bss enable=enable:u8 wcid=wcid->idx:u16 vtype=vif->type:u32 bssid=+0(vif->bss_conf.bssid):x8[6] ctxfreq=ctx->def.chan->center_freq:u32 phyfreq=phy->chandef.chan->center_freq:u32"
	"mt76_connac_lib|p:mt1019/mt1019_adddev mt76_connac_mcu_uni_add_dev enable=enable:u8 omac=mvif->omac_idx:u8 bandidx=mvif->band_idx:u8 wcid=wcid->idx:u16 own=+28(bss_conf):x8[6]"
	"mt76_connac_lib|p:mt1019/mt1019_starec mt76_connac_mcu_sta_cmd idx=info->wcid->idx:u16 enable=info->enable:u8 state=info->state:u8 newly=info->newly:u8 peer=+0(info->sta):x8[6]"
	"mt7921_common|p:mt1019/mt1019_txdone mt7921_mcu_rx_event eid=+28(skb->data):u8 pid=+36(skb->data):u8 status=+37(skb->data):u8 seq=+38(skb->data):u16 wlan=+40(skb->data):u8 txcnt=+41(skb->data):u8 txrate=+42(skb->data):u16 flag=+44(skb->data):u8 tid=+45(skb->data):u8 rsprate=+46(skb->data):u8 mcs=+47(skb->data):u8 bw=+48(skb->data):u8 txpwr=+49(skb->data):u8 reason=+50(skb->data):u8 delay=+52(skb->data):u32 ts=+56(skb->data):u32 applied=+60(skb->data):u32"
	"cfg80211|p:mt1019/mt1019_mgmttx cfg80211_mlme_mgmt_tx fc=+0(params->buf):u16 len=params->len:u32 cookie=cookie:u64 phy=wdev->wiphy->dev.kobj.name:string dev=wdev->netdev->name:string"
	"cfg80211|p:mt1019/mt1019_mgmtrx cfg80211_rx_mgmt_ext fc=+0(info->buf):u16 freq=info->freq:s32 sig=info->sig_dbm:s32 phy=wdev->wiphy->dev.kobj.name:string dev=wdev->netdev->name:string"
	"mt7921_common|p:mt1019/mt1019_efuse mt7921_mcu_parse_response cmd=cmd:s32 addr=+36(skb->data):x32 valid=+40(skb->data):u32 d0=+44(skb->data):x64 d1=+52(skb->data):x64"
	"mt76|p:mt1019/mt1019_mcucmd mt76_mcu_skb_send_and_get_msg cmd=cmd:s32 len=skb->len:u32 wait=wait_resp:u8 btag=+4(skb->data):u16 stag=+8(skb->data):u16"
	"mt76|p:mt1019/mt1019_mcusend mt76_mcu_skb_send_and_get_msg cmd=cmd:s32 len=skb->len:u32 stag=+8(skb->data):u16 btag=+4(skb->data):u16 b0=+0(skb->data):x8[64] b1=+64(skb->data):x8[64] b2=+128(skb->data):x8[64] b3=+192(skb->data):x8[64]"
	"mac80211|p:mt1019/mt1019_rx ieee80211_rx_list freq=+68(\$arg3):u16 band=+76(\$arg3):u8 signal=+78(\$arg3):s8 chains=+79(\$arg3):u8 c0=+80(\$arg3):s8 c1=+81(\$arg3):s8 fc=+0(+208(\$arg3)):u16"
)
# Filters, so a probe on a busy path records only what the reader needs: the firmware's TX_DONE events (id 0x0f,
# struct mt7921_mcu_tx_done_event, mt7921/mcu.h:9-34), and received beacons (0x0080) and probe responses (0x0050)
probe_filter() {
	case $1 in
	mt1019_txdone) echo 'eid == 15' ;;
	mt1019_rx) echo 'fc == 128 || fc == 80' ;;
	mt1019_efuse) echo 'cmd == 66029' ;;
	mt1019_mcusend) echo '(cmd == 131075 && stag == 0) || (cmd == 131074 && (btag == 0 || btag == 2))' ;;
	esac
}
# The records the driver sends the firmware about the peer, with their content (row 1019, continuation 7):
#   starec  every station record (mt76_connac_mcu_sta_cmd, mt76_connac_mcu.c:1094): the station entry's index, enable,
#           the state (0 none, 1 auth, 2 assoc, 3 port secure: enum mt76_sta_info_state), newly, and the peer's
#           address from struct ieee80211_sta (addr at offset 0; mt7921 passes the sta itself, mt7921/mcu.c:1080-1095;
#           a record of the interface's own entry has no sta and prints "(fault)")
#   adddev  the device record (mt76_connac_mcu_uni_add_dev, :1194): enable, the own-MAC index, the band index, the
#           entry index, and the own address the firmware is given (bss_conf->addr, offset 28, :1281)
#   addbss  the BSS record (mt76_connac_mcu_uni_add_bss, :1612): enable (conn_state is !enable), the entry index, the
#           interface type (2 station, 3 access point), the BSSID (vif->bss_conf.bssid, :1692) and the channel's
#           frequency from the channel context (ctxfreq; 0 when there is none) and the radio's (phyfreq)
#   The addresses print as {0x2,0x0,...}: maskmap.py names them like every other address ("card", "addr-N").
#   mcusend the records' own bytes as the firmware gets them (continuation 11): every unified BSS_INFO_UPDATE
#           (0x20002) and STA_REC_UPDATE (0x20003) message entering mt76_mcu_skb_send_and_get_msg (mt76/mcu.c:72), its
#           length and its first 256 bytes; read-trace.py decodes the station record's PHY, rate and state TLVs and the
#           BSS record's basic and RLM TLVs (PHY type, basic rates, legacy rates, PHY mode, non-HT basic PHY, band,
#           channel) and never prints the address bytes inside them. The filter keeps only a station record that
#           begins with the basic TLV (mt76_connac_mcu_sta_cmd's) and a BSS record that begins with the basic or RLM
#           TLV, so a key (mt76_connac_mcu_add_key: the key TLV first) or a beacon's content is never captured; and
#           maskmap.py rewrites each captured message into its decoded fields before anything is written, so no raw
#           byte of it reaches an output
#   mcucmd  every command the driver sends the firmware (row 1019, continuation 19), the same function as mcusend but
#           without a filter and without a byte of the message: its id (cmd), length, whether the driver waits for an
#           answer, and the two words where a unified BSS record (offset 4) or station record (offset 8) has its first
#           TLV tag, so a beacon template upload (BSS_INFO_UPDATE, tag 7) shows as a tag and its content is never
#           captured. mcurx carries each unified answer's command id (cid, offset 36), sequence (offset 29) and its
#           whole 32-bit status (st, offset 40; struct mt76_connac_mcu_uni_event), which mt7921's parse_response
#           hands back unchanged in 7.3.4 (a firmware failure other than 0xc0000001 reads as success; fixed in
#           mt76-next by Felix Fietkau, "connac: return a negative error for a firmware status", 2026-11-17)
# mt1019_rx reads struct ieee80211_rx_status inside skb->cb by offsets computed with this build's headers
# (skb->cb 40, skb->data 208; freq 28 (13 bits), band 36, signal 38, chains 39, chain_signal 40; tools/offsets.c):
# defined only on that build
rx_offsets_release=7.3.4-stereo3d18

avail=$(cat "$tracefs/available_events")
: >"$out/events.txt"
: >"$out/events-missing.txt"
: >"$out/probes.txt"
: >"$out/probes-refused.txt"
mkdir -- "$inst"
kit_journal "do trace mt1019"
echo 0 >"$inst/tracing_on"
echo "$buffer_kb" >"$inst/buffer_size_kb"
# the instance's clock: "mono" (CLOCK_MONOTONIC) when offered; the start marker measures what is left between it and
# the kernel log's own stamps
clock=""
for c in mono global local; do
	if tr ' ' '\n' <"$inst/trace_clock" | tr -d '[]' | grep -qx "$c"; then clock=$c; break; fi
done
[ -z "$clock" ] || echo "$clock" >"$inst/trace_clock"
for ev in "${wanted[@]}"; do
	if grep -qxF -- "$ev" <<<"$avail"; then
		echo "$ev" >>"$inst/set_event"
		echo "$ev" >>"$out/events.txt"
	else
		echo "$ev" >>"$out/events-missing.txt"
	fi
done

if [ "$probes" = yes ]; then
	kit_journal "do probes mt1019"
	for spec in "${probe_defs[@]}"; do
		mod=${spec%%|*} def=${spec#*|}
		name=${def%% *}; name=${name#*/}
		if [ ! -d "/sys/module/$mod" ]; then
			printf '%s\tmodule %s not loaded\n' "$name" "$mod" >>"$out/probes-refused.txt"
			continue
		fi
		if case $name in mt1019_rx|mt1019_adddev|mt1019_starec) true ;; *) false ;; esac &&
			[ "$(uname -r)" != "$rx_offsets_release" ]; then
			printf '%s\toffsets computed for %s, this kernel is %s: recompute with tools/offsets.c\n' "$name" \
				"$rx_offsets_release" "$(uname -r)" >>"$out/probes-refused.txt"
			continue
		fi
		: >"$tracefs/error_log" 2>/dev/null || true
		if echo "$def" >>"$tracefs/kprobe_events" 2>/dev/null; then
			defined+=("$name")
			f=$(probe_filter "$name")
			[ -z "$f" ] || echo "$f" >"$inst/events/mt1019/$name/filter"
			echo "mt1019:$name" >>"$inst/set_event"
			echo "$def" >>"$out/probes.txt"
		else
			printf '%s\t%s\n' "$name" "$(tr '\n' ' ' <"$tracefs/error_log" 2>/dev/null)" >>"$out/probes-refused.txt"
		fi
	done
	[ ${#defined[@]} -gt 0 ] || kit_journal "undo probes mt1019"
fi
[ -s "$out/events.txt" ] || [ ${#defined[@]} -gt 0 ] || die "the running kernel offers none of the wanted events"
{
	echo "kernel $(uname -r)"
	echo "tracefs $tracefs, instance clock: $(cat "$inst/trace_clock")"
	echo "events enabled: $(wc -l <"$out/events.txt"), missing: $(wc -l <"$out/events-missing.txt")"
	echo "probes defined: ${#defined[@]}, refused or skipped: $(wc -l <"$out/probes-refused.txt")"
} >"$out/clock.txt"

start_epoch=$(date +%s)
echo 1 >"$inst/tracing_on"
echo "mt1019-trace: start" >"$inst/trace_marker"
echo "mt1019-trace: start" >/dev/kmsg
# the command's name only: its arguments can name the home network's profile and access points
cmdname=$(for a in "$@"; do case $a in *.sh | *.py) basename -- "$a"; break ;; esac; done)
say "recording; running: ${cmdname:-$(basename -- "$1")} (its arguments are not echoed)"
rc=0
"$@" || rc=$?
echo "mt1019-trace: stop" >"$inst/trace_marker"
echo "mt1019-trace: stop" >/dev/kmsg
echo 0 >"$inst/tracing_on"
say "the command ended with status $rc; saving the trace"

cat -- "$inst/trace" >"$raw/trace.raw"
for st in "$inst"/per_cpu/cpu*/stats; do
	o=$(awk '/^overrun:/ {print $2}' "$st" 2>/dev/null || echo 0)
	[ "${o:-0}" = 0 ] || echo "$(basename -- "$(dirname -- "$st")") overrun $o: events were lost; rerun with a larger --buffer-kb" >>"$out/clock.txt"
done
journalctl -k -o short-monotonic --no-pager --since "@$start_epoch" >"$raw/kernel.raw" 2>/dev/null ||
	dmesg >"$raw/kernel.raw"

# addresses -> stable names; the card's own addresses are "card"
own=$(cat "/sys/class/net/$iface/address" 2>/dev/null || true)
perm=$(cat "/sys/class/net/$iface/phy80211/macaddress" 2>/dev/null || true)
python3 -I "$KIT_DIR/maskmap.py" --own "$own" --own "$perm" \
	"$raw/trace.raw" "$out/trace.txt" "$raw/kernel.raw" "$out/kernel.txt"
phy=$(cat "/sys/class/net/$iface/phy80211/name" 2>/dev/null || true)
python3 -I "$KIT_DIR/read-trace.py" "$out/trace.txt" --kernel "$out/kernel.txt" ${phy:+--phy "$phy"} --netdev "$iface" \
	>"$out/attempts.txt" ||
	say "the reader failed on this trace; trace.txt and kernel.txt are kept as they are"
say "results in $out"
cat -- "$out/clock.txt" "$out/attempts.txt" 2>/dev/null || true
exit "$rc"
