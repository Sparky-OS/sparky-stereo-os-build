// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later
//
// The channel rule of the edition's hotspot (row 1016), with no system calls, so `zig test rule.zig` proves it.
//
// Daniel, 2026-11-30: "I would ask to keep the channels as high as possible". Measured on the station the same day
// (row 1019): on a 5 GHz channel inside another network's 40 or 80 MHz block, or another network's primary, devices
// saw the card and their requests to join went unanswered; on 165, which no wide block can cover, they joined at once.
// So: the highest channel no other network covers, 165 first; when every channel is covered, the one whose strongest
// overlapping network is weakest, then the fewest networks, then the highest (row 1019's kit, nl80211probe.py
// occupancy, continuation 22). The width is the widest block around the chosen channel whose every 20 MHz channel is
// free and allowed (Daniel, 2026-11-29: "the best connection the card can provide in a compatible form to the phone").
//
// Channels above 165 (169, 173 and 177: the 5.9 GHz block, U-NII-4) are a second group. Many devices cannot use them:
// a phone of 2019 with 802.11ac does not scan above 165, so a hotspot there is one it cannot see. Decided in review
// (row 1016, 2026-12-01, after the station's MT7922 listed 169 to 177 as free and the first rule chose 177): 165 first,
// then 161 down to 149, then 48 down to 36; a channel above 165 is ranked only when every channel of the first group
// has failed this session (its join check, or its start), or when the person chose it (that path does not rank).
//
// A network covers the 20 MHz channels of its block: 5 GHz blocks are fixed by the band plan (IEEE 802.11-2020
// Annex E, the 40, 80 and 160 MHz channel sets), so a network's primary channel and its width (NetworkManager's
// AccessPoint Frequency and Bandwidth, read from its HT and VHT operation elements) give the block.

const std = @import("std");

pub const Network = struct {
    freq: u32, // the primary channel's frequency, MHz
    width: u32, // MHz: 20, 40, 80 or 160
    strength: u8, // NetworkManager's 0..100
};

pub const Channel = struct {
    number: u32,
    usable: bool, // the card may serve an access point there (not disabled, not no-IR, not radar)
    ht40: bool = true, // a 40 MHz block around it is allowed (no NO_HT40 flag toward its pair)
    vht80: bool = true, // an 80 MHz block is allowed (no NO_80MHZ flag)
};

pub const Kind = enum { free, covered, chosen_by_person };

pub const Choice = struct {
    channel: u32,
    width: u32,
    kind: Kind,
    strongest: u8 = 0, // for .covered: the strongest overlapping network's strength
    count: u32 = 0, // for .covered: how many networks cover it
};

// 0 for a frequency outside 2.4 GHz and 5 GHz (a radio may list a sub-1 GHz or a 6 GHz band too)
pub fn channelOf(freq: u32) u32 {
    if (freq < 2412 or (freq > 2484 and freq < 5000) or freq >= 5950) return 0;
    if (freq == 2484) return 14;
    if (freq < 2484) return (freq - 2407) / 5;
    return (freq - 5000) / 5;
}

pub fn freqOf(channel: u32) u32 {
    if (channel == 14) return 2484;
    if (channel <= 13) return 2407 + 5 * channel;
    return 5000 + 5 * channel;
}

pub fn is5GHz(channel: u32) bool {
    return channel >= 32;
}

// The second group: above 165, where many devices cannot see a hotspot
pub fn aboveMain(channel: u32) bool {
    return channel > 165;
}

// The first channel of the block of `width` MHz that holds `channel` (5 GHz band plan), or null when none
pub fn blockStart(channel: u32, width: u32) ?u32 {
    const starts: []const u32 = switch (width) {
        20 => return channel,
        40 => &.{ 36, 44, 52, 60, 100, 108, 116, 124, 132, 140, 149, 157, 165, 173 },
        80 => &.{ 36, 52, 100, 116, 132, 149, 165 },
        160 => &.{ 36, 100, 149 },
        else => return null,
    };
    const span = width / 5;
    for (starts) |s| if (channel >= s and channel < s + span and (channel - s) % 4 == 0) return s;
    return null;
}

// Does a network cover a 20 MHz channel? On 2.4 GHz a 20 MHz transmission spreads over its neighbours: channels
// closer than 5 apart overlap (1, 6, 11 do not).
pub fn covers(n: Network, channel: u32) bool {
    const p = channelOf(n.freq);
    if (p == 0) return false;
    if (!is5GHz(p) or !is5GHz(channel)) {
        if (is5GHz(p) != is5GHz(channel)) return false;
        // a 40 MHz network's second channel may lie on either side of its primary (NetworkManager gives no side)
        const reach: u32 = if (n.width >= 40) 9 else 5;
        const d = if (p > channel) p - channel else channel - p;
        return d < reach;
    }
    const w = if (n.width > 160) 160 else n.width;
    const s = blockStart(p, w) orelse return channel == p;
    return channel >= s and channel < s + w / 5 and (channel - s) % 4 == 0;
}

fn findChannel(table: []const Channel, number: u32) ?Channel {
    for (table) |c| if (c.number == number) return c;
    return null;
}

// Is every 20 MHz channel of the block free of other networks and usable by the card?
fn blockFree(table: []const Channel, nets: []const Network, start: u32, width: u32) bool {
    var c = start;
    while (c < start + width / 5) : (c += 4) {
        const ch = findChannel(table, c) orelse return false;
        if (!ch.usable) return false;
        for (nets) |n| if (covers(n, c)) return false;
    }
    return true;
}

// The widest block around `channel` that is free and allowed, capped by what the card can do
// NetworkManager 1.58 (`get_ap_params()`, src/core/supplicant/nm-supplicant-config.c, unchanged on main 2026-12-01)
// gives wpa_supplicant `ht40` 1 for 40 and 80 MHz, never -1, and wpa_supplicant 2.11 (`wpas_conf_ap()`, ap.c) makes that
// the secondary channel ABOVE the primary; hostapd refuses a pair such as (161, 165) and silently serves 20 MHz (measured
// in the Plasma guest: 161 asked at 80 MHz, served at 20). So a channel that is the upper member of its 40 MHz pair
// (40, 48, 153, 161, ...) is started at 20 MHz, which is what the card would serve anyway.
pub fn secondaryAboveOnly(channel: u32) bool {
    const s = blockStart(channel, 40) orelse return false;
    return s != channel;
}

// NetworkManager asks wpa_supplicant for the secondary channel below where the primary is the upper member of its pair
// (the edition's network-manager, row 1016's ap-secondary-channel-below.patch); Debian's 1.58 asks above only, so there
// such a channel starts at 20 MHz (set by the program from the installed network-manager)
pub var nm_secondary_below: bool = false;

pub fn widthFor(table: []const Channel, nets: []const Network, channel: u32, card_max: u32) u32 {
    if (!is5GHz(channel)) return 20;
    if (!nm_secondary_below and secondaryAboveOnly(channel)) return 20;
    const ch = findChannel(table, channel) orelse return 20;
    if (card_max >= 80 and ch.vht80) {
        if (blockStart(channel, 80)) |s| if (s != 165 and blockFree(table, nets, s, 80)) return 80;
    }
    if (card_max >= 40 and ch.ht40) {
        if (blockStart(channel, 40)) |s| if (s != 165 and s != 173 and blockFree(table, nets, s, 40)) return 40;
    }
    return 20;
}

pub const Ranked = struct { channel: u32, covered_by: u32, strongest: u8 };

fn lessThan(_: void, a: Ranked, b: Ranked) bool {
    const af = a.covered_by == 0;
    const bf = b.covered_by == 0;
    if (af != bf) return af;
    if (!af) {
        if (a.strongest != b.strongest) return a.strongest < b.strongest;
        if (a.covered_by != b.covered_by) return a.covered_by < b.covered_by;
    }
    return a.channel > b.channel;
}

fn candidate(c: Channel, band5: bool, exclude: []const u32, allowed: ?[]const u32) bool {
    if (!c.usable or is5GHz(c.number) != band5) return false;
    if (!band5 and c.number != 1 and c.number != 6 and c.number != 11) return false;
    for (exclude) |e| if (e == c.number) return false;
    if (allowed) |set| {
        for (set) |s| if (s == c.number) return true;
        return false;
    }
    return true;
}

// Every usable candidate, best first; `band5` limits them to 5 GHz (true) or 2.4 GHz (false); `exclude` holds the
// channels where no device could join during this session (each move takes the next). With no device asking
// (`allowed` null), channels above 165 are left out while a channel up to 165 is still a candidate. When devices asked
// (Daniel, 2026-12-01: "the channel deppends on the phone as well, so, our programs negotiate, not the link"),
// `allowed` holds the channels every asking device named that this card may serve: only those are candidates, and
// the highest free one of them is first, above 165 included when every device named it.
pub fn rank(out: []Ranked, table: []const Channel, nets: []const Network, band5: bool, exclude: []const u32, allowed: ?[]const u32) []Ranked {
    var main_left = false;
    if (allowed == null) {
        for (table) |c| if (candidate(c, band5, exclude, null) and !aboveMain(c.number)) {
            main_left = true;
        };
    }
    var n: usize = 0;
    for (table) |c| {
        if (!candidate(c, band5, exclude, allowed)) continue;
        if (main_left and aboveMain(c.number)) continue;
        if (n == out.len) break;
        var count: u32 = 0;
        var strongest: u8 = 0;
        for (nets) |net| if (covers(net, c.number)) {
            count += 1;
            strongest = @max(strongest, net.strength);
        };
        out[n] = .{ .channel = c.number, .covered_by = count, .strongest = strongest };
        n += 1;
    }
    std.mem.sort(Ranked, out[0..n], {}, lessThan);
    return out[0..n];
}

pub fn choose(table: []const Channel, nets: []const Network, band5: bool, exclude: []const u32, card_max: u32) ?Choice {
    return chooseFor(table, nets, band5, exclude, card_max, null);
}

// The choice among the channels the asking devices named (null: no device asked)
pub fn chooseFor(table: []const Channel, nets: []const Network, band5: bool, exclude: []const u32, card_max: u32, allowed: ?[]const u32) ?Choice {
    var buf: [64]Ranked = undefined;
    const r = rank(&buf, table, nets, band5, exclude, allowed);
    if (r.len == 0) return null;
    const best = r[0];
    if (best.covered_by == 0) return .{ .channel = best.channel, .width = widthFor(table, nets, best.channel, card_max), .kind = .free };
    return .{ .channel = best.channel, .width = 20, .kind = .covered, .strongest = best.strongest, .count = best.covered_by };
}

// ---- tests: the rule against the cases measured on the station and the band plan

fn table5() [9]Channel {
    var t: [9]Channel = undefined;
    for ([_]u32{ 36, 40, 44, 48, 149, 153, 157, 161, 165 }, 0..) |c, i| t[i] = .{ .number = c, .usable = true };
    return t;
}

test "nothing around: 165 first, 20 MHz (no 40 or 80 MHz block holds 165)" {
    const t = table5();
    const c = choose(&t, &.{}, true, &.{}, 80).?;
    try std.testing.expectEqual(@as(u32, 165), c.channel);
    try std.testing.expectEqual(@as(u32, 20), c.width);
    try std.testing.expectEqual(Kind.free, c.kind);
}

test "a network on 165: 161, at 20 MHz (NetworkManager can only ask for the secondary channel above it)" {
    const t = table5();
    const c = choose(&t, &.{.{ .freq = 5825, .width = 20, .strength = 40 }}, true, &.{}, 80).?;
    try std.testing.expectEqual(@as(u32, 161), c.channel);
    try std.testing.expectEqual(@as(u32, 20), c.width);
    // the lower member of a pair keeps its width: 157 with 149-161 free is 80 MHz
    try std.testing.expectEqual(@as(u32, 80), widthFor(&t, &.{}, 157, 80));
    try std.testing.expectEqual(@as(u32, 80), widthFor(&t, &.{}, 36, 80));
    for ([_]u32{ 40, 48, 153, 161 }) |upper| try std.testing.expectEqual(@as(u32, 20), widthFor(&t, &.{}, upper, 80));
}

test "the router's 80 MHz block centred on 42 covers 36-48; 165 is still first" {
    const t = table5();
    const nets = [_]Network{.{ .freq = 5220, .width = 80, .strength = 70 }};
    for ([_]u32{ 36, 40, 44, 48 }) |ch| try std.testing.expect(covers(nets[0], ch));
    try std.testing.expect(!covers(nets[0], 149));
    try std.testing.expectEqual(@as(u32, 165), choose(&t, &nets, true, &.{}, 80).?.channel);
}

test "an 80 MHz network on 157 covers 149-161 and not 165" {
    const n = Network{ .freq = 5785, .width = 80, .strength = 50 };
    for ([_]u32{ 149, 153, 157, 161 }) |ch| try std.testing.expect(covers(n, ch));
    try std.testing.expect(!covers(n, 165));
}

test "a 40 MHz network on 36 covers 36 and 40 only" {
    const n = Network{ .freq = 5180, .width = 40, .strength = 50 };
    try std.testing.expect(covers(n, 36) and covers(n, 40));
    try std.testing.expect(!covers(n, 44));
}

test "each candidate covered in turn: the highest other channel wins" {
    const t = table5();
    for ([_]u32{ 36, 40, 44, 48, 149, 153, 157, 161, 165 }) |busy| {
        const c = choose(&t, &.{.{ .freq = freqOf(busy), .width = 20, .strength = 60 }}, true, &.{}, 80).?;
        try std.testing.expectEqual(@as(u32, if (busy == 165) 161 else 165), c.channel);
        try std.testing.expectEqual(Kind.free, c.kind);
    }
}

test "all covered: the weakest overlap, then the fewest networks, then the highest" {
    const t = table5();
    const nets = [_]Network{
        .{ .freq = 5220, .width = 80, .strength = 70 }, // 36-48
        .{ .freq = 5785, .width = 80, .strength = 30 }, // 149-161
        .{ .freq = 5825, .width = 20, .strength = 55 }, // 165
    };
    const c = choose(&t, &nets, true, &.{}, 80).?;
    try std.testing.expectEqual(@as(u32, 161), c.channel);
    try std.testing.expectEqual(Kind.covered, c.kind);
    try std.testing.expectEqual(@as(u8, 30), c.strongest);
    try std.testing.expectEqual(@as(u32, 20), c.width);
}

test "a channel the card may not serve is never a candidate" {
    var t = table5();
    t[8].usable = false; // 165 no-IR
    try std.testing.expectEqual(@as(u32, 161), choose(&t, &.{}, true, &.{}, 80).?.channel);
}

test "a move takes the next measured channel" {
    const t = table5();
    try std.testing.expectEqual(@as(u32, 161), choose(&t, &.{}, true, &.{165}, 80).?.channel);
    try std.testing.expectEqual(@as(u32, 157), choose(&t, &.{}, true, &.{ 165, 161 }, 80).?.channel);
    try std.testing.expect(choose(&t, &.{}, true, &.{ 36, 40, 44, 48, 149, 153, 157, 161, 165 }, 80) == null);
}

test "a card limited to 40 MHz, or a block not wholly free, narrows the width" {
    const t = table5();
    try std.testing.expectEqual(@as(u32, 40), widthFor(&t, &.{}, 157, 40));
    // 157: 149-161 holds 153's network, its pair 157/161 is free: 40 MHz
    const one = [_]Network{.{ .freq = 5765, .width = 20, .strength = 40 }};
    try std.testing.expectEqual(@as(u32, 40), widthFor(&t, &one, 157, 80));
}

test "with the edition's NetworkManager the upper member of a pair is as wide as its block" {
    var t: [9]Channel = undefined;
    for ([_]u32{ 36, 40, 44, 48, 149, 153, 157, 161, 165 }, 0..) |c, i| t[i] = .{ .number = c, .usable = true };
    nm_secondary_below = true;
    defer nm_secondary_below = false;
    try std.testing.expectEqual(@as(u32, 80), widthFor(&t, &.{}, 161, 80));
    try std.testing.expectEqual(@as(u32, 80), widthFor(&t, &.{}, 48, 80));
    try std.testing.expectEqual(@as(u32, 40), widthFor(&t, &.{}, 161, 40));
    // 165 has no block of 40 MHz the card offers here (169 not offered): 20 either way
    try std.testing.expectEqual(@as(u32, 20), widthFor(&t, &.{}, 165, 80));
    nm_secondary_below = false;
    try std.testing.expectEqual(@as(u32, 20), widthFor(&t, &.{}, 161, 80));
    try std.testing.expectEqual(@as(u32, 20), widthFor(&t, &.{}, 48, 80));
}

test "a frequency outside 2.4 and 5 GHz is no channel" {
    try std.testing.expectEqual(@as(u32, 0), channelOf(902));
    try std.testing.expectEqual(@as(u32, 0), channelOf(5955));
    try std.testing.expect(!covers(.{ .freq = 902, .width = 20, .strength = 1 }, 165));
}

// The station's real table, from the dry run's own lines: "channel N: covered by K networks, the strongest at signal S
// of 100" gives K networks of 20 MHz on N at signal S (the counts and the strongest are what the rule reads); "the
// card may not serve a hotspot there (...)" an unusable channel; "no other network covers it" a free one.
const Fixture = struct { table: [40]Channel, nt: usize, nets: [64]Network, nn: usize };

fn stationFixture() !Fixture {
    var f: Fixture = .{ .table = undefined, .nt = 0, .nets = undefined, .nn = 0 };
    var lines = std.mem.splitScalar(u8, @embedFile("testdata/station-mt7922-2026-12-01.txt"), '\n');
    while (lines.next()) |line| {
        if (!std.mem.startsWith(u8, line, "channel ")) continue;
        const colon = std.mem.indexOfScalar(u8, line, ':') orelse return error.BadFixture;
        const number = try std.fmt.parseInt(u32, line["channel ".len..colon], 10);
        const rest = line[colon + 2 ..];
        f.table[f.nt] = .{ .number = number, .usable = !std.mem.startsWith(u8, rest, "the card may not serve") };
        f.nt += 1;
        if (std.mem.startsWith(u8, rest, "covered by ")) {
            var words = std.mem.tokenizeScalar(u8, rest, ' ');
            _ = words.next(); // covered
            _ = words.next(); // by
            const count = try std.fmt.parseInt(u32, words.next().?, 10);
            var signal: u8 = 0;
            while (words.next()) |w| if (std.mem.eql(u8, w, "signal")) {
                signal = try std.fmt.parseInt(u8, words.next().?, 10);
            };
            for (0..count) |_| {
                f.nets[f.nn] = .{ .freq = freqOf(number), .width = 20, .strength = signal };
                f.nn += 1;
            }
        }
    }
    return f;
}

test "the station's MT7922 table (149 to 177 free, 36 to 48 covered): 165 first, never 177" {
    const f = try stationFixture();
    const t = f.table[0..f.nt];
    const nets = f.nets[0..f.nn];
    try std.testing.expectEqual(@as(usize, 31), f.nt);
    // the table really holds 169, 173 and 177 as free: the case the simulated radio never had
    for ([_]u32{ 169, 173, 177 }) |ch| try std.testing.expect(findChannel(t, ch).?.usable);
    const c = choose(t, nets, true, &.{}, 80).?;
    try std.testing.expectEqual(@as(u32, 165), c.channel);
    try std.testing.expectEqual(@as(u32, 20), c.width);
    try std.testing.expectEqual(Kind.free, c.kind);
}

test "the station's table, each move: 161 down to 149, then 48 down to 36, and only then above 165" {
    const f = try stationFixture();
    const t = f.table[0..f.nt];
    const nets = f.nets[0..f.nn];
    const order = [_]u32{ 165, 161, 157, 153, 149, 48, 44, 40, 36, 177, 173, 169 };
    var failed: [order.len]u32 = undefined;
    for (order, 0..) |want, i| {
        const c = choose(t, nets, true, failed[0..i], 80).?;
        try std.testing.expectEqual(want, c.channel);
        // 36 to 48 are covered (9 networks at signal 72): said as covered, even though 169 to 177 are free
        try std.testing.expectEqual(if (want <= 48) Kind.covered else Kind.free, c.kind);
        failed[i] = c.channel;
    }
    try std.testing.expect(choose(t, nets, true, &failed, 80) == null);
    // 161 is the upper member of its pair: 20 MHz; 157 with 149 to 161 free: 80 MHz; 177 alone at 20 MHz
    try std.testing.expectEqual(@as(u32, 20), choose(t, nets, true, &.{165}, 80).?.width);
    try std.testing.expectEqual(@as(u32, 80), choose(t, nets, true, &.{ 165, 161 }, 80).?.width);
    try std.testing.expectEqual(@as(u32, 20), choose(t, nets, true, failed[0..9], 80).?.width);
}

test "above 165 waits for every channel up to 165, covered ones included" {
    var t: [12]Channel = undefined;
    for ([_]u32{ 36, 40, 44, 48, 149, 153, 157, 161, 165, 169, 173, 177 }, 0..) |c, i| t[i] = .{ .number = c, .usable = true };
    const nets = [_]Network{
        .{ .freq = 5220, .width = 80, .strength = 70 }, // 36-48
        .{ .freq = 5785, .width = 80, .strength = 40 }, // 149-161
        .{ .freq = 5825, .width = 20, .strength = 60 }, // 165
    };
    const c = choose(&t, &nets, true, &.{}, 80).?;
    try std.testing.expectEqual(@as(u32, 161), c.channel);
    try std.testing.expectEqual(Kind.covered, c.kind);
    try std.testing.expect(aboveMain(choose(&t, &nets, true, &.{ 36, 40, 44, 48, 149, 153, 157, 161, 165 }, 80).?.channel));
}

test "devices that asked: the highest free channel every one of them named" {
    const f = try stationFixture();
    const t = f.table[0..f.nt];
    const nets = f.nets[0..f.nn];
    // a phone that names 36 to 165 (an 802.11ac phone of 2019): 165
    const old_phone = [_]u32{ 36, 40, 44, 48, 52, 56, 60, 64, 100, 104, 108, 112, 116, 120, 124, 128, 132, 136, 140, 144, 149, 153, 157, 161, 165 };
    try std.testing.expectEqual(@as(u32, 165), chooseFor(t, nets, true, &.{}, 80, &old_phone).?.channel);
    // a phone that names 169 to 177 too: the highest free channel it named, 177 (it said it can use it)
    const new_phone = [_]u32{ 36, 40, 44, 48, 149, 153, 157, 161, 165, 169, 173, 177 };
    try std.testing.expectEqual(@as(u32, 177), chooseFor(t, nets, true, &.{}, 80, &new_phone).?.channel);
    // a phone that names only 36 to 48: 48, covered, and said as covered (never a channel it did not name)
    const low = [_]u32{ 36, 40, 44, 48 };
    const c = chooseFor(t, nets, true, &.{}, 80, &low).?;
    try std.testing.expectEqual(@as(u32, 48), c.channel);
    try std.testing.expectEqual(Kind.covered, c.kind);
    // every channel it named failed: nothing, never another channel
    try std.testing.expect(chooseFor(t, nets, true, &low, 80, &low) == null);
    // nothing in common with the card: nothing
    try std.testing.expect(chooseFor(t, nets, true, &.{}, 80, &[_]u32{ 52, 56 }) == null);
    // a move stays inside the named channels: 165 failed, then 161
    try std.testing.expectEqual(@as(u32, 161), chooseFor(t, nets, true, &.{165}, 80, &old_phone).?.channel);
}

// The A10's QCA9377: an offer with holes (40 and 44 without 36 and 48, 157 and 165 without 149, 153 and 161). The
// fixture states 157 at 17 and 165 at 100; 40 and 44 were covered at a signal not kept, so every value it could have
// had (18 to 100) is tried.
test "the A10's QCA9377 offer: 157, at 20 MHz, whatever covered 40 and 44" {
    const fixture = @embedFile("testdata/a10-qca9377-2026-12-01.txt");
    try std.testing.expect(std.mem.indexOf(u8, fixture, "channel 157: covered by 1 networks, the strongest at signal 17 of 100") != null);
    try std.testing.expect(std.mem.indexOf(u8, fixture, "channel 165: covered by 1 networks, the strongest at signal 100 of 100") != null);
    var t: [15]Channel = undefined;
    for (0..11) |i| t[i] = .{ .number = @intCast(i + 1), .usable = true };
    for ([_]u32{ 40, 44, 157, 165 }, 11..) |c, i| t[i] = .{ .number = c, .usable = true };
    var s40: u8 = 18;
    while (s40 <= 100) : (s40 += 1) {
        var s44: u8 = 18;
        while (s44 <= 100) : (s44 += 1) {
            const nets = [_]Network{
                .{ .freq = freqOf(40), .width = 20, .strength = s40 },
                .{ .freq = freqOf(44), .width = 20, .strength = s44 },
                .{ .freq = freqOf(157), .width = 20, .strength = 17 },
                .{ .freq = freqOf(165), .width = 20, .strength = 100 },
            };
            const c = choose(&t, &nets, true, &.{}, 80).?;
            try std.testing.expectEqual(@as(u32, 157), c.channel);
            try std.testing.expectEqual(Kind.covered, c.kind);
            try std.testing.expectEqual(@as(u8, 17), c.strongest);
            // 153 is not offered, so 157 has no 40 MHz pair: 20 MHz, as the card served it
            try std.testing.expectEqual(@as(u32, 20), c.width);
        }
    }
    // with nothing around, the same offer: 165, then 157, 44, 40, each at 20 MHz (no block is whole on this card)
    const order = [_]u32{ 165, 157, 44, 40 };
    var failed: [order.len]u32 = undefined;
    for (order, 0..) |want, i| {
        const c = choose(&t, &.{}, true, failed[0..i], 80).?;
        try std.testing.expectEqual(want, c.channel);
        try std.testing.expectEqual(@as(u32, 20), c.width);
        failed[i] = c.channel;
    }
    try std.testing.expect(choose(&t, &.{}, true, &failed, 80) == null);
}

test "2.4 GHz: 1, 6 and 11 only, a neighbour within 4 channels covers" {
    var t: [13]Channel = undefined;
    for (0..13) |i| t[i] = .{ .number = @intCast(i + 1), .usable = true };
    const nets = [_]Network{.{ .freq = 2462, .width = 20, .strength = 80 }}; // 11
    const c = choose(&t, &nets, false, &.{}, 80).?;
    try std.testing.expectEqual(@as(u32, 6), c.channel);
    try std.testing.expect(covers(.{ .freq = 2452, .width = 20, .strength = 1 }, 11)); // 9 covers 11
    try std.testing.expect(!covers(.{ .freq = 2437, .width = 20, .strength = 1 }, 11)); // 6 does not
}
