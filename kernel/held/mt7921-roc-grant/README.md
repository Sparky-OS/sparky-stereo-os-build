# Held: mt7921, the ROC channel-grant handshake (row 1019, second part)

Not in any series, and not proposed for the station's card.
The record of row 1019 (`tools/wifi-frames-kit`, run on the station on 2026-11-30) showed the handshake healthy there: every request got the grant of its own token, status 0, the right channel and band, and `mt7921_set_roc` returned -EBUSY only for tries 2 and 3 of one attempt while that attempt's grant was running.
It stays as the mt7921 form of MediaTek's mt7925 fix, for review against upstream when mt7921 gets one.

## What it changes

mt7921 joins inside a firmware remain-on-channel (ROC): with the CNM capability, assigning the channel context sends the firmware nothing (`mt792x_assign_vif_chanctx()`, `mt792x_core.c:463-479` in v7.3.4), and the authentication frame is sent after `mt7921_mgd_prepare_tx()` has asked for the channel and waited for the firmware's grant (`mt7921/main.c:1430-1442` and `421-449`).
In v7.3.4 that handshake has three faults that MediaTek fixed for mt7925 only:
- the grant event is taken whatever its token (`mt7921_mcu_uni_roc_event()`, `mt7921/mcu.c:139-160`; `tokenid`, `status` and `primarychannel` of `struct mt7921_roc_grant_tlv`, `mt7921/mt7921.h:71-87`, are never read), so a late grant for an aborted request wakes the waiter of a newer one and arms its timer;
- `mt7921_set_roc()` returns `-EBUSY` while a ROC whose timer has already expired is still marked, and `mt7921_mgd_prepare_tx()` ignores the result, so the frame is sent with no join ROC;
- `mt7921_roc_work()` reports an expiry to mac80211 for a join ROC too, which can end the next mac80211 ROC.

The patch applies openwrt/mt76 ac8e907c ("wifi: mt76: mt7925: harden the ROC channel-grant handshake", james-ly huang, MediaTek, merged by Felix Fietkau, https://github.com/openwrt/mt76/commit/ac8e907cbaed4189f762d709eda57288c12eab0a) to mt7921, line for line where the code matches, with one difference stated in its message.

## Files

- `0001-...patch`: on v7.3.4 as the edition's 7.3.4-stereo3d18 carries it (mt76 has no edition patch before group 49).
- `on-group49/0001-...patch`: the same on top of series group 49 (MediaTek's spe_idx fix and Mark Anthony Agarro's join-ROC hold), as the next build would carry it; the conflict in `mt7921_mgd_complete_tx()` is resolved in mt7925's upstream order (the `was_assoc` return first, then the hold).

## Status

Built as module sets against linux-headers-7.3.4-stereo3d18 and loaded and unloaded in a KVM guest on the published kernel (no card there): five modules each, taint OE, no kernel warning.
Not run on an MT7922. Not proven to change the station's failures.
Related work in flight on linux-wireless, read 2026-11-30: Devin Wittmayer's "[PATCH mt76-next v3] wifi: mt76: mt792x: tell mac80211 when a disconnect cancels its ROC" (2026-11-18, tested by its author on an MT7922; sets the same `roc_notify` in `mt7921_set_roc()`), and Emery Hsin's "[mt76-next 0/2] wifi: mt76: mt7921: use the BSS chandef for ROC" (MediaTek, 2026-11-29).
When upstream takes an mt7921 form of ac8e907c, that commit replaces this one.
