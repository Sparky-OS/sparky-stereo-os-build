// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later
//
// What the kernel says about the Wi-Fi card (nl80211, generic netlink): the channels it may serve an access point on,
// its widest channel, the interface's mode and channel, and the stations that come and go while the hotspot runs.
// Read only: nothing here changes the card. Numbers are those of include/uapi/linux/nl80211.h of Linux 7.3 (userspace
// ABI, stable); the station events are the "mlme" multicast group's NEW_STATION and DEL_STATION, which mac80211 sends
// when a station is added at its first authentication request and when it is removed (measured on mac80211_hwsim and
// NetworkManager's access point, row 1016).

const std = @import("std");
const sys = @import("sys.zig");
const rule = @import("rule.zig");
const Allocator = std.mem.Allocator;

const NLMSG_ERROR: u16 = 2;
const NLMSG_DONE: u16 = 3;
const NLM_F_REQUEST: u16 = 1;
const NLM_F_ACK: u16 = 4;
const NLM_F_DUMP: u16 = 0x300;
const GENL_ID_CTRL: u16 = 16;
const CTRL_CMD_GETFAMILY: u8 = 3;
const CTRL_ATTR_FAMILY_ID: u16 = 1;
const CTRL_ATTR_FAMILY_NAME: u16 = 2;
const CTRL_ATTR_MCAST_GROUPS: u16 = 7;
const CTRL_ATTR_MCAST_GRP_NAME: u16 = 1;
const CTRL_ATTR_MCAST_GRP_ID: u16 = 2;

const CMD_GET_WIPHY: u8 = 1;
const CMD_GET_INTERFACE: u8 = 5;
const CMD_GET_STATION: u8 = 17;
pub const CMD_NEW_STATION: u8 = 19;
pub const CMD_DEL_STATION: u8 = 20;
const ATTR_WIPHY: u16 = 1;
const ATTR_IFINDEX: u16 = 3;
const ATTR_IFTYPE: u16 = 5;
const ATTR_MAC: u16 = 6;
const ATTR_STA_INFO: u16 = 21;
const ATTR_WIPHY_BANDS: u16 = 22;
const ATTR_WIPHY_FREQ: u16 = 38;
const ATTR_CHANNEL_WIDTH: u16 = 159;
const ATTR_SPLIT_WIPHY_DUMP: u16 = 174;
const BAND_ATTR_FREQS: u16 = 1;
const BAND_ATTR_HT_CAPA: u16 = 4;
const BAND_ATTR_VHT_CAPA: u16 = 8;
const BAND_ATTR_IFTYPE_DATA: u16 = 9; // per interface type: HE capabilities (802.11ax), nl80211.h
const BAND_IFTYPE_ATTR_IFTYPES: u16 = 1;
const BAND_IFTYPE_ATTR_HE_CAP_PHY: u16 = 3;
const FREQ_ATTR_FREQ: u16 = 1;
const FREQ_ATTR_DISABLED: u16 = 2;
const FREQ_ATTR_NO_IR: u16 = 3;
const FREQ_ATTR_RADAR: u16 = 5;
const FREQ_ATTR_NO_HT40_MINUS: u16 = 9;
const FREQ_ATTR_NO_HT40_PLUS: u16 = 10;
const FREQ_ATTR_NO_80MHZ: u16 = 11;
const STA_INFO_STA_FLAGS: u16 = 17;
pub const IFTYPE_AP: u32 = 3;
pub const FLAG_AUTHORIZED: u32 = 1 << 1;
pub const FLAG_AUTHENTICATED: u32 = 1 << 5;
pub const FLAG_ASSOCIATED: u32 = 1 << 7;
const HT_CAP_SUP_WIDTH_20_40: u16 = 0x0002; // IEEE 802.11-2020 9.4.2.55.2, HT Capability Information

pub const Error = error{ Netlink, NoFamily, OutOfMemory };

fn put(list: *std.ArrayList(u8), a: Allocator, kind: u16, data: []const u8) !void {
    const n: u16 = @intCast(4 + data.len);
    try list.appendSlice(a, std.mem.asBytes(&n));
    try list.appendSlice(a, std.mem.asBytes(&kind));
    try list.appendSlice(a, data);
    while (list.items.len % 4 != 0) try list.append(a, 0);
}

fn u32le(d: []const u8) u32 {
    if (d.len < 4) return 0;
    return std.mem.readInt(u32, d[0..4], .little);
}

pub const Attrs = struct {
    buf: []const u8,
    i: usize = 0,
    pub fn next(self: *Attrs) ?struct { kind: u16, data: []const u8 } {
        if (self.i + 4 > self.buf.len) return null;
        const n = std.mem.readInt(u16, self.buf[self.i..][0..2], .little);
        const t = std.mem.readInt(u16, self.buf[self.i + 2 ..][0..2], .little) & 0x3FFF;
        if (n < 4 or self.i + n > self.buf.len) return null;
        const d = self.buf[self.i + 4 .. self.i + n];
        self.i += (@as(usize, n) + 3) & ~@as(usize, 3);
        return .{ .kind = t, .data = d };
    }
};

fn find(buf: []const u8, kind: u16) ?[]const u8 {
    var it = Attrs{ .buf = buf };
    while (it.next()) |x| if (x.kind == kind) return x.data;
    return null;
}

pub const Nl = struct {
    fd: c_int,
    fam: u16 = 0,
    mlme: u32 = 0,
    seq: u32 = 1,
    rx: []u8,

    pub fn open(a: Allocator) Error!Nl {
        const fd = sys.socket(sys.AF_NETLINK, sys.SOCK_RAW | sys.SOCK_CLOEXEC, sys.NETLINK_GENERIC);
        if (fd < 0) return error.Netlink;
        const addr = sys.SockaddrNl{};
        if (sys.bind(fd, &addr, @sizeOf(sys.SockaddrNl)) != 0) {
            _ = sys.close(fd);
            return error.Netlink;
        }
        var self = Nl{ .fd = fd, .rx = try a.alloc(u8, 1 << 18) };
        var p: std.ArrayList(u8) = .empty;
        try put(&p, a, CTRL_ATTR_FAMILY_NAME, "nl80211\x00");
        const msgs = try self.request(a, GENL_ID_CTRL, CTRL_CMD_GETFAMILY, p.items, false);
        for (msgs) |m| {
            if (find(m, CTRL_ATTR_FAMILY_ID)) |d| self.fam = std.mem.readInt(u16, d[0..2], .little);
            if (find(m, CTRL_ATTR_MCAST_GROUPS)) |groups| {
                var it = Attrs{ .buf = groups };
                while (it.next()) |g| {
                    const name = find(g.data, CTRL_ATTR_MCAST_GRP_NAME) orelse continue;
                    if (std.mem.eql(u8, std.mem.sliceTo(name, 0), "mlme")) self.mlme = u32le(find(g.data, CTRL_ATTR_MCAST_GRP_ID) orelse continue);
                }
            }
        }
        if (self.fam == 0) return error.NoFamily;
        return self;
    }

    pub fn close(self: *Nl) void {
        _ = sys.close(self.fd);
    }

    // One request; the answers' generic netlink payloads (attributes after the 4-byte genl header)
    pub fn request(self: *Nl, a: Allocator, ftype: u16, cmd: u8, payload: []const u8, dump: bool) Error![][]const u8 {
        var msg: std.ArrayList(u8) = .empty;
        const total: u32 = @intCast(16 + 4 + payload.len);
        const flags: u16 = NLM_F_REQUEST | (if (dump) NLM_F_DUMP else NLM_F_ACK);
        self.seq += 1;
        try msg.appendSlice(a, std.mem.asBytes(&total));
        try msg.appendSlice(a, std.mem.asBytes(&ftype));
        try msg.appendSlice(a, std.mem.asBytes(&flags));
        try msg.appendSlice(a, std.mem.asBytes(&self.seq));
        try msg.appendSlice(a, &[_]u8{ 0, 0, 0, 0 });
        try msg.appendSlice(a, &[_]u8{ cmd, 1, 0, 0 });
        try msg.appendSlice(a, payload);
        if (sys.send(self.fd, msg.items.ptr, msg.items.len, 0) < 0) return error.Netlink;
        var out: std.ArrayList([]const u8) = .empty;
        while (true) {
            const n = sys.recv(self.fd, self.rx.ptr, self.rx.len, 0);
            if (n < 0) {
                if (sys.errno() == sys.EINTR) continue;
                return error.Netlink;
            }
            var i: usize = 0;
            const data = self.rx[0..@intCast(n)];
            while (i + 16 <= data.len) {
                const len = std.mem.readInt(u32, data[i..][0..4], .little);
                const t = std.mem.readInt(u16, data[i + 4 ..][0..2], .little);
                const s = std.mem.readInt(u32, data[i + 8 ..][0..4], .little);
                if (len < 16 or i + len > data.len) break;
                const body = data[i + 16 .. i + len];
                i += (@as(usize, len) + 3) & ~@as(usize, 3);
                if (s != self.seq) continue; // an event on this socket: not the answer
                if (t == NLMSG_ERROR) {
                    const e = std.mem.readInt(i32, body[0..4], .little);
                    if (e != 0) return error.Netlink;
                    return out.items;
                }
                if (t == NLMSG_DONE) return out.items;
                if (body.len >= 4) try out.append(a, try a.dupe(u8, body[4..]));
            }
        }
    }
};

pub const IfInfo = struct { wiphy: u32, iftype: u32, freq: u32, width: u32 };

// NL80211_CHAN_WIDTH_* to MHz (20_NOHT and 20 are 20)
fn widthMHz(v: u32) u32 {
    return switch (v) {
        0, 1 => 20,
        2 => 40,
        3 => 80,
        4, 5 => 160,
        else => 20,
    };
}

pub fn ifaceInfo(nl: *Nl, a: Allocator, ifindex: u32) Error!IfInfo {
    var p: std.ArrayList(u8) = .empty;
    try put(&p, a, ATTR_IFINDEX, std.mem.asBytes(&ifindex));
    const msgs = try nl.request(a, nl.fam, CMD_GET_INTERFACE, p.items, false);
    if (msgs.len == 0) return error.Netlink;
    const m = msgs[0];
    return .{
        .wiphy = u32le(find(m, ATTR_WIPHY) orelse return error.Netlink),
        .iftype = u32le(find(m, ATTR_IFTYPE) orelse &[_]u8{ 0, 0, 0, 0 }),
        .freq = u32le(find(m, ATTR_WIPHY_FREQ) orelse &[_]u8{ 0, 0, 0, 0 }),
        .width = widthMHz(u32le(find(m, ATTR_CHANNEL_WIDTH) orelse &[_]u8{ 1, 0, 0, 0 })),
    };
}

pub const Table = struct {
    channels: []rule.Channel,
    reasons: [][]const u8, // per channel: "" when usable, else what forbids it (disabled, no-IR, radar)
    card_max: u32, // 20, 40 or 80: what the card's bands announce (HT 20/40, VHT)
    standards: u8 = 0, // what the card announces it can serve: STD_N (HT), STD_AC (VHT), STD_AX (HE for an access point)
};

pub const STD_N: u8 = 1;
pub const STD_AC: u8 = 2;
pub const STD_AX: u8 = 4;

// HE capabilities announced for the access point interface type in a band's IFTYPE_DATA
fn heForAp(data: []const u8) bool {
    var it = Attrs{ .buf = data };
    while (it.next()) |entry| {
        const types = find(entry.data, BAND_IFTYPE_ATTR_IFTYPES) orelse continue;
        if (find(types, @intCast(IFTYPE_AP)) == null) continue;
        if (find(entry.data, BAND_IFTYPE_ATTR_HE_CAP_PHY) != null) return true;
    }
    return false;
}

// The card's channels (one entry per 20 MHz channel), merged over the split dump's messages
pub fn channelTable(nl: *Nl, a: Allocator, wiphy: u32) Error!Table {
    var p: std.ArrayList(u8) = .empty;
    try put(&p, a, ATTR_WIPHY, std.mem.asBytes(&wiphy));
    try put(&p, a, ATTR_SPLIT_WIPHY_DUMP, "");
    const msgs = try nl.request(a, nl.fam, CMD_GET_WIPHY, p.items, true);
    var chans: std.ArrayList(rule.Channel) = .empty;
    var why: std.ArrayList([]const u8) = .empty;
    var ht40_5 = false;
    var vht_5 = false;
    var standards: u8 = 0;
    for (msgs) |m| {
        if (find(m, ATTR_WIPHY)) |w| if (u32le(w) != wiphy) continue;
        const bands = find(m, ATTR_WIPHY_BANDS) orelse continue;
        var bi = Attrs{ .buf = bands };
        while (bi.next()) |band| {
            var is5 = false;
            var fi = Attrs{ .buf = band.data };
            while (fi.next()) |x| {
                if (x.kind == BAND_ATTR_FREQS) {
                    var it = Attrs{ .buf = x.data };
                    while (it.next()) |f| {
                        const mhz = u32le(find(f.data, FREQ_ATTR_FREQ) orelse continue);
                        if (mhz >= 5000 and mhz < 5950) is5 = true;
                        const ch = rule.channelOf(mhz);
                        if (ch == 0) continue; // a sub-1 GHz or 6 GHz channel: not a hotspot candidate here
                        var reason: []const u8 = "";
                        if (find(f.data, FREQ_ATTR_DISABLED) != null) reason = "disabled" else if (find(f.data, FREQ_ATTR_RADAR) != null) reason = "radar" else if (find(f.data, FREQ_ATTR_NO_IR) != null) reason = "no-IR";
                        const no_minus = find(f.data, FREQ_ATTR_NO_HT40_MINUS) != null;
                        const no_plus = find(f.data, FREQ_ATTR_NO_HT40_PLUS) != null;
                        var dup = false;
                        for (chans.items) |c| if (c.number == ch) {
                            dup = true;
                        };
                        if (dup) continue;
                        try chans.append(a, .{ .number = ch, .usable = reason.len == 0, .ht40 = !(no_minus and no_plus), .vht80 = find(f.data, FREQ_ATTR_NO_80MHZ) == null });
                        try why.append(a, reason);
                    }
                }
            }
            if (find(band.data, BAND_ATTR_HT_CAPA) != null) standards |= STD_N;
            if (find(band.data, BAND_ATTR_VHT_CAPA) != null) standards |= STD_AC;
            if (find(band.data, BAND_ATTR_IFTYPE_DATA)) |d| if (heForAp(d)) {
                standards |= STD_AX;
            };
            if (find(band.data, BAND_ATTR_HT_CAPA)) |h| {
                if (h.len >= 2 and std.mem.readInt(u16, h[0..2], .little) & HT_CAP_SUP_WIDTH_20_40 != 0) {
                    if (is5 or bandHas5(band.data)) ht40_5 = true;
                }
            }
            if (find(band.data, BAND_ATTR_VHT_CAPA) != null) vht_5 = true;
        }
    }
    return .{ .channels = chans.items, .reasons = why.items, .card_max = if (vht_5) 80 else if (ht40_5) 40 else 20, .standards = standards };
}

fn bandHas5(band: []const u8) bool {
    const freqs = find(band, BAND_ATTR_FREQS) orelse return false;
    var it = Attrs{ .buf = freqs };
    while (it.next()) |f| {
        const mhz = u32le(find(f.data, FREQ_ATTR_FREQ) orelse continue);
        if (mhz >= 5000 and mhz < 5950) return true;
    }
    return false;
}

pub fn joinMlme(nl: *Nl) Error!void {
    if (nl.mlme == 0) return error.Netlink;
    if (sys.setsockopt(nl.fd, sys.SOL_NETLINK, sys.NETLINK_ADD_MEMBERSHIP, &nl.mlme, 4) != 0) return error.Netlink;
}

pub const Event = struct { cmd: u8, ifindex: u32, mac: [6]u8 };

// The station events waiting on an events socket (call after poll says it is readable)
pub fn readEvents(nl: *Nl, a: Allocator) Error![]const Event {
    const n = sys.recv(nl.fd, nl.rx.ptr, nl.rx.len, 0);
    if (n < 0) return if (sys.errno() == sys.EINTR) &.{} else error.Netlink;
    var out: std.ArrayList(Event) = .empty;
    const data = nl.rx[0..@intCast(n)];
    var i: usize = 0;
    while (i + 20 <= data.len) {
        const len = std.mem.readInt(u32, data[i..][0..4], .little);
        const t = std.mem.readInt(u16, data[i + 4 ..][0..2], .little);
        if (len < 16 or i + len > data.len) break;
        const body = data[i + 16 .. i + len];
        i += (@as(usize, len) + 3) & ~@as(usize, 3);
        if (t != nl.fam or body.len < 4) continue;
        const cmd = body[0];
        if (cmd != CMD_NEW_STATION and cmd != CMD_DEL_STATION) continue;
        const ifi = find(body[4..], ATTR_IFINDEX) orelse continue;
        const mac = find(body[4..], ATTR_MAC) orelse continue;
        if (mac.len < 6) continue;
        try out.append(a, .{ .cmd = cmd, .ifindex = u32le(ifi), .mac = mac[0..6].* });
    }
    return out.items;
}

// A station's flags (FLAG_*), or null when the kernel no longer has it
pub fn stationFlags(nl: *Nl, a: Allocator, ifindex: u32, mac: [6]u8) ?u32 {
    var p: std.ArrayList(u8) = .empty;
    put(&p, a, ATTR_IFINDEX, std.mem.asBytes(&ifindex)) catch return null;
    put(&p, a, ATTR_MAC, &mac) catch return null;
    const msgs = nl.request(a, nl.fam, CMD_GET_STATION, p.items, false) catch return null;
    for (msgs) |m| {
        const si = find(m, ATTR_STA_INFO) orelse continue;
        const f = find(si, STA_INFO_STA_FLAGS) orelse return 0;
        if (f.len >= 8) return std.mem.readInt(u32, f[4..8], .little);
    }
    return null;
}
