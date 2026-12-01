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
pub fn widthFor(table: []const Channel, nets: []const Network, channel: u32, card_max: u32) u32 {
    if (!is5GHz(channel)) return 20;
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

// Every usable candidate, best first; `band5` limits them to 5 GHz (true) or 2.4 GHz (false); `exclude` holds the
// channels where no device could join during this session (each move takes the next)
pub fn rank(out: []Ranked, table: []const Channel, nets: []const Network, band5: bool, exclude: []const u32) []Ranked {
    var n: usize = 0;
    outer: for (table) |c| {
        if (!c.usable or is5GHz(c.number) != band5) continue;
        if (!band5 and c.number != 1 and c.number != 6 and c.number != 11) continue;
        for (exclude) |e| if (e == c.number) continue :outer;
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
    var buf: [64]Ranked = undefined;
    const r = rank(&buf, table, nets, band5, exclude);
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

test "a network on 165: 161, as wide as 149-161 is free (80 MHz)" {
    const t = table5();
    const c = choose(&t, &.{.{ .freq = 5825, .width = 20, .strength = 40 }}, true, &.{}, 80).?;
    try std.testing.expectEqual(@as(u32, 161), c.channel);
    try std.testing.expectEqual(@as(u32, 80), c.width);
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
    const one = [_]Network{.{ .freq = 5825, .width = 20, .strength = 40 }};
    try std.testing.expectEqual(@as(u32, 40), choose(&t, &one, true, &.{}, 40).?.width);
    const two = [_]Network{ .{ .freq = 5825, .width = 20, .strength = 40 }, .{ .freq = 5765, .width = 20, .strength = 40 } };
    // 161: 149-161 holds 153's network, its pair 157/161 is free
    try std.testing.expectEqual(@as(u32, 161), choose(&t, &two, true, &.{}, 80).?.channel);
    try std.testing.expectEqual(@as(u32, 40), choose(&t, &two, true, &.{}, 80).?.width);
}

test "a frequency outside 2.4 and 5 GHz is no channel" {
    try std.testing.expectEqual(@as(u32, 0), channelOf(902));
    try std.testing.expectEqual(@as(u32, 0), channelOf(5955));
    try std.testing.expect(!covers(.{ .freq = 902, .width = 20, .strength = 1 }, 165));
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
