// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later
//
// sparky-stereo-hotspot (row 1016): the edition's hotspot comes up where devices can join it, shares the internet,
// and tells the person when it cannot.
//
// Daniel, 2026-11-29: "the idea here is that is shares the internet and also connect the pc to the android/iphone for
// sharing the screen with flatheaset or the VR versions"; "see why it must be saved?" (a start must never wait for a
// password window); 2026-11-30: "keep the channels as high as possible"; power saving off only while the hotspot is up
// (in the kernel's driver, not here). The rule and its measurements: rule.zig; the card: nl.zig; NetworkManager: nm.zig.
//
//   start [--iface IF]      the name, password and the person's channel (0: automatic) come on standard input as
//                           ssid=, psk=, channel= lines; each device that asked for the hotspot adds one line,
//                           device-channels= (the channels it can use, read on the device) or device-bands= (2.4, 5:
//                           only its bands), empty when it cannot say; prints channel=, width=, band=, standards=,
//                           active=, then say= lines; exit 3: no Wi-Fi both sides can use (said: connect the USB cable)
//   channels [--iface IF]   what this card may serve here, read from the card: channels=, widths=, standards=
//   stop [--iface IF]       the hotspot this program started on IF stops
//   choose [--iface IF]     the dry run: what a start would choose now, from the card's own scan; changes nothing
//   status [--iface IF]     what the card serves now: another program's hotspot, this program's with its choice and
//                           reason, or the last start of this boot (or none)
//   life IF                 the hotspot's life (sparky-stereo-hotspot@IF.service): Docker's chain, the firewall told,
//                           the join check, the move to the next measured channel, the sentence at the end
//   firewall up|down IF     the two DOCKER-USER rules alone (the unit's ExecStopPost; down also gives the internet's
//                           device back the forwarding it had)
//   is-ap IF                exit 0 when IF serves an access point
//   nm-up IF UUID           NetworkManager's dispatcher, an access point up: exit 0 when IF serves one, after recording
//                           its profile and NetworkManager's process at this activation
//   nm-down IF UUID         NetworkManager's dispatcher, an access point gone down: exit 0 when NetworkManager itself
//                           is going away (a restart, its upgrade) or the computer is going to sleep with it up, so
//                           it comes back; else it was a stop, never undone, and this program's profile is forgotten
//   forget IF               deletes this program's profile on IF when it is not up (its password leaves
//                           NetworkManager)
//   return IF               after NetworkManager restarted, the computer woke, or NetworkManager was restarted after a
//                           crash (sparky-stereo-hotspot-return@IF.service): the hotspot that was up comes back with
//                           the same choice and says so, or the person is told why not
//   nm-stopped              NetworkManager's ExecStopPost: after a crash (no dispatcher "down") a hotspot that was up
//                           comes back once NetworkManager is there again
//   sleep-pre, sleep-post   systemd-sleep's hook: before the kernel sleeps a hotspot that is up is marked to come
//                           back; after the wake its return starts
//   settings                the person's settings that live with this program (return=on|off, wake=on|off)
//   set-return on|off       whether a hotspot comes back after NetworkManager restarts or crashed (default on)
//   set-wake on|off         whether a hotspot comes back after the computer wakes from sleep (default on)

const std = @import("std");
const sys = @import("sys.zig");
const rule = @import("rule.zig");
const nl = @import("nl.zig");
const nm = @import("nm.zig");
const Allocator = std.mem.Allocator;

const PACKAGE = "sparky-stereo-hotspot";
const RUN = "/run/sparky-stereo-hotspot";
const IPTABLES = "/usr/sbin/iptables";
// A device that tried for this long without its join completing, and nobody joined: the hotspot moves (measured in the
// guest: a phone whose authentication is never answered retries five times in 35 s, then pauses)
const TRY_WINDOW_MS: i64 = 20_000;
const restricted_entry = if (@hasDecl(@import("root"), "pkexec_entry")) @import("root").pkexec_entry else false;

var stop_requested: bool = false;

fn onSignal(_: c_int) callconv(.c) void {
    @atomicStore(bool, &stop_requested, true, .seq_cst);
}

fn writeAll(fd: c_int, bytes: []const u8) void {
    var rest = bytes;
    while (rest.len > 0) {
        const n = sys.write(fd, rest.ptr, rest.len);
        if (n < 0) {
            if (sys.errno() == sys.EINTR) continue;
            return;
        }
        rest = rest[@intCast(n)..];
    }
}

fn out(a: Allocator, comptime fmt: []const u8, args: anytype) void {
    writeAll(1, std.fmt.allocPrint(a, fmt, args) catch return);
}

fn errOut(a: Allocator, comptime fmt: []const u8, args: anytype) void {
    writeAll(2, std.fmt.allocPrint(a, fmt, args) catch return);
}

fn nowMs(clock: c_int) i64 {
    var ts: sys.Timespec = undefined;
    _ = sys.clock_gettime(clock, &ts);
    return ts.sec * 1000 + @divTrunc(ts.nsec, 1_000_000);
}

fn sleepMs(ms: u32) void {
    _ = sys.usleep(ms * 1000);
}

// ---- messages: the package's own, in the person's language, through the problems engine's library

fn cArgs(a: Allocator, args: []const []const u8) ![]const [*:0]const u8 {
    var list = try a.alloc([*:0]const u8, args.len);
    for (args, 0..) |x, i| list[i] = (try a.dupeZ(u8, x)).ptr;
    return list;
}

fn render(a: Allocator, key: [*:0]const u8, args: []const []const u8) []const u8 {
    const ca = cArgs(a, args) catch return "";
    const raw = sys.ssp_render(PACKAGE, key, if (ca.len > 0) ca.ptr else null, @intCast(ca.len), null) orelse return std.mem.span(key);
    defer sys.ssp_free(raw);
    const v = std.json.parseFromSliceLeaky(std.json.Value, a, std.mem.span(raw), .{}) catch return "";
    if (v != .object) return "";
    const t = v.object.get("text") orelse return "";
    return if (t == .string) t.string else "";
}

// The last sentence said by a start, kept so a refused start can be told later ("Last start:" in the network settings)
var last_key: []const u8 = "";
var last_args: []const []const u8 = &.{};

// A sentence for whoever started the hotspot (the network applet shows the say= lines)
fn say(a: Allocator, key: [*:0]const u8, args: []const []const u8) void {
    last_key = std.mem.span(key);
    // the callers' argument lists are literals on their own stack: kept as a copy
    last_args = a.dupe([]const u8, args) catch &.{};
    out(a, "say={s}\n", .{render(a, key, args)});
}

fn refusedPath(a: Allocator, iface: []const u8) []const u8 {
    return std.fmt.allocPrint(a, "{s}/{s}.refused", .{ RUN, iface }) catch "";
}

// A refused start, recorded (its sentence's key and arguments, no secret) until the next start that works
fn recordRefusal(a: Allocator, iface: []const u8) void {
    if (last_key.len == 0 or !validIface(iface)) return;
    var b: std.ArrayList(u8) = .empty;
    b.print(a, "key={s}\n", .{last_key}) catch return;
    for (last_args) |x| {
        if (std.mem.indexOfScalar(u8, x, '\n') != null) continue;
        b.print(a, "arg={s}\n", .{x}) catch return;
    }
    _ = writeFileAtomic(a, refusedPath(a, iface), b.items);
}

fn keep(a: Allocator, key: [*:0]const u8, message: [*:0]const u8, args: []const []const u8, details: []const u8) void {
    const ca = cArgs(a, args) catch return;
    const d = a.dupeZ(u8, details) catch return;
    if (sys.ssp_keep(sys.SSP_BOOT, PACKAGE, key, message, if (ca.len > 0) ca.ptr else null, @intCast(ca.len), d.ptr) != 0)
        errOut(a, "sparky-stereo-hotspot: the problems engine did not keep {s}: {s}\n", .{ key, if (sys.ssp_error_en()) |e| std.mem.span(e) else "" });
    // the journal gets the sentence too (standard output of the unit)
    out(a, "{s}\n", .{render(a, message, args)});
}

fn clear(key: [*:0]const u8) void {
    _ = sys.ssp_clear(sys.SSP_BOOT, PACKAGE, key);
}

// ---- small helpers

fn uuidFor(a: Allocator, iface: []const u8) ![]const u8 {
    // RFC 9562 version 5 in the URL namespace, as the problems engine names its messages: one stable profile UUID per
    // interface, so the network applet finds the hotspot again after a move
    const ns = [16]u8{ 0x6b, 0xa7, 0xb8, 0x11, 0x9d, 0xad, 0x11, 0xd1, 0x80, 0xb4, 0x00, 0xc0, 0x4f, 0xd4, 0x30, 0xc8 };
    var h = std.crypto.hash.Sha1.init(.{});
    h.update(&ns);
    h.update("https://sparkylinux.org/hotspot/");
    h.update(iface);
    var d: [20]u8 = undefined;
    h.final(&d);
    d[6] = (d[6] & 0x0f) | 0x50;
    d[8] = (d[8] & 0x3f) | 0x80;
    const x = std.fmt.bytesToHex(d[0..16].*, .lower);
    return std.fmt.allocPrint(a, "{s}-{s}-{s}-{s}-{s}", .{ x[0..8], x[8..12], x[12..16], x[16..20], x[20..32] });
}

fn validIface(s: []const u8) bool {
    if (s.len == 0 or s.len > 15) return false;
    for (s) |c| if (!(std.ascii.isAlphanumeric(c) or c == '-' or c == '_' or c == '.')) return false;
    return true;
}

fn readFile(a: Allocator, path: []const u8, max: usize) ?[]const u8 {
    const p = a.dupeZ(u8, path) catch return null;
    const fd = sys.open(p.ptr, sys.O_RDONLY | sys.O_CLOEXEC | sys.O_NOFOLLOW);
    if (fd < 0) return null;
    defer _ = sys.close(fd);
    const buf = a.alloc(u8, max) catch return null;
    var n: usize = 0;
    while (n < max) {
        const r = sys.read(fd, buf[n..].ptr, max - n);
        if (r <= 0) break;
        n += @intCast(r);
    }
    return buf[0..n];
}

fn writeFileAtomic(a: Allocator, path: []const u8, data: []const u8) bool {
    _ = sys.mkdir(RUN, 0o755);
    const tmp = std.fmt.allocPrintSentinel(a, "{s}.new", .{path}, 0) catch return false;
    const fin = a.dupeZ(u8, path) catch return false;
    const fd = sys.open(tmp.ptr, sys.O_WRONLY | sys.O_CREAT | sys.O_TRUNC | sys.O_CLOEXEC | sys.O_NOFOLLOW, @as(c_uint, 0o644));
    if (fd < 0) return false;
    writeAll(fd, data);
    _ = sys.fsync(fd);
    _ = sys.close(fd);
    return sys.rename(tmp.ptr, fin.ptr) == 0;
}

fn field(text: []const u8, key: []const u8) ?[]const u8 {
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |line| {
        if (line.len > key.len and std.mem.startsWith(u8, line, key) and line[key.len] == '=') return line[key.len + 1 ..];
    }
    return null;
}

fn statePath(a: Allocator, iface: []const u8) []const u8 {
    return std.fmt.allocPrint(a, RUN ++ "/{s}", .{iface}) catch "";
}

fn markerPath(a: Allocator, iface: []const u8) [:0]const u8 {
    return std.fmt.allocPrintSentinel(a, RUN ++ "/{s}.moving", .{iface}, 0) catch "";
}

// ---- a program run with its arguments (never a shell line), its exit status
fn run(a: Allocator, argv: []const []const u8, quiet: bool) c_int {
    var list = a.alloc(?[*:0]const u8, argv.len + 1) catch return -1;
    for (argv, 0..) |x, i| list[i] = (a.dupeZ(u8, x) catch return -1).ptr;
    list[argv.len] = null;
    var fa = sys.SpawnFileActions{};
    _ = sys.posix_spawn_file_actions_init(&fa);
    defer _ = sys.posix_spawn_file_actions_destroy(&fa);
    if (quiet) {
        _ = sys.posix_spawn_file_actions_addopen(&fa, 1, "/dev/null", sys.O_WRONLY, 0);
        _ = sys.posix_spawn_file_actions_addopen(&fa, 2, "/dev/null", sys.O_WRONLY, 0);
    }
    var pid: c_int = 0;
    if (sys.posix_spawn(&pid, list[0].?, &fa, null, @ptrCast(list.ptr), @ptrCast(sys.environ)) != 0) return -1;
    var status: c_int = 0;
    while (sys.waitpid(pid, &status, 0) < 0) {
        if (sys.errno() != sys.EINTR) return -1;
    }
    if (status & 0x7f != 0) return -1;
    return (status >> 8) & 0xff;
}

// ---- Docker's chain: the two accept rules for exactly the time the hotspot is up, only where Docker made its chain.
// Docker's documentation ("Packet filtering and firewalls", Docker on a router): Docker sets the FORWARD policy to DROP,
// and rules a person adds go in DOCKER-USER, which Docker never changes. Measured in the guest: without the rules a
// device on the hotspot reaches nothing beyond the computer; with them it does.

fn ruleIn(a: Allocator, op: []const u8, iface: []const u8) []const []const u8 {
    const tag = std.fmt.allocPrint(a, "sparky-stereo-hotspot {s}", .{iface}) catch "";
    return a.dupe([]const u8, &.{ IPTABLES, "-w", op, "DOCKER-USER", "-i", iface, "-m", "comment", "--comment", tag, "-j", "ACCEPT" }) catch &.{};
}

fn ruleOut(a: Allocator, op: []const u8, iface: []const u8) []const []const u8 {
    const tag = std.fmt.allocPrint(a, "sparky-stereo-hotspot {s}", .{iface}) catch "";
    return a.dupe([]const u8, &.{ IPTABLES, "-w", op, "DOCKER-USER", "-o", iface, "-m", "conntrack", "--ctstate", "RELATED,ESTABLISHED", "-m", "comment", "--comment", tag, "-j", "ACCEPT" }) catch &.{};
}

fn dockerChain(a: Allocator) bool {
    if (sys.access(IPTABLES, 1) != 0) return false;
    return run(a, &.{ IPTABLES, "-w", "-n", "-L", "DOCKER-USER" }, true) == 0;
}

fn firewallUp(a: Allocator, iface: []const u8) bool {
    if (!dockerChain(a)) return false;
    if (run(a, ruleIn(a, "-C", iface), true) != 0) _ = run(a, ruleIn(a, "-I", iface), false);
    if (run(a, ruleOut(a, "-C", iface), true) != 0) _ = run(a, ruleOut(a, "-I", iface), false);
    out(a, "Docker's DOCKER-USER chain: forwarding from and back to {s} accepted while the hotspot is up\n", .{iface});
    return true;
}

fn firewallDown(a: Allocator, iface: []const u8) void {
    if (!dockerChain(a)) return;
    var n: usize = 0;
    while (n < 16 and run(a, ruleIn(a, "-C", iface), true) == 0) : (n += 1) _ = run(a, ruleIn(a, "-D", iface), false);
    n = 0;
    while (n < 16 and run(a, ruleOut(a, "-C", iface), true) == 0) : (n += 1) _ = run(a, ruleOut(a, "-D", iface), false);
    out(a, "Docker's DOCKER-USER chain: the hotspot's rules for {s} removed\n", .{iface});
}

// A firewall of the person's: read, told, never changed
fn personsFirewall(a: Allocator, bus: *nm.Bus) ?[]const u8 {
    if (std.mem.eql(u8, bus.unitState("firewalld.service"), "active")) return "firewalld";
    if (std.mem.eql(u8, bus.unitState("ufw.service"), "active")) {
        if (readFile(a, "/etc/ufw/ufw.conf", 8192)) |conf| {
            if (field(conf, "ENABLED")) |v| if (std.mem.eql(u8, std.mem.trim(u8, v, " \"'"), "yes")) return "ufw";
        }
    }
    // iptables rules a person saved with iptables-persistent (decided in review, 2026-12-01: read and told the same way)
    if (std.mem.eql(u8, bus.unitState("netfilter-persistent.service"), "active")) return "iptables, netfilter-persistent";
    if (std.mem.eql(u8, bus.unitState("nftables.service"), "active")) return "nftables";
    return null;
}

// ---- measuring: the card's own scan through NetworkManager, the card's own channel table through nl80211

const Measure = struct {
    table: nl.Table,
    nets: []rule.Network,
};

const MeasureError = error{ NoScan, Netlink, Bus, OutOfMemory };

fn measure(a: Allocator, bus: *nm.Bus, dev: []const u8, ifindex: u32) MeasureError!Measure {
    var link = nl.Nl.open(a) catch return error.Netlink;
    defer link.close();
    const info = nl.ifaceInfo(&link, a, ifindex) catch return error.Netlink;
    const table = nl.channelTable(&link, a, info.wiphy) catch return error.Netlink;
    const before = bus.getI64(dev, "org.freedesktop.NetworkManager.Device.Wireless", "LastScan") catch -1;
    const asked = nowMs(sys.CLOCK_BOOTTIME);
    var fresh_since: i64 = asked;
    // a scan that starts after this request; NetworkManager refuses one while it scans or right after a scan, so ask
    // again every 2 s; only when none can start within 20 s, a scan under 30 s old is the measurement (said)
    var accepted = false;
    var waited: u32 = 0;
    while (waited < 20_000) : (waited += 250) {
        if (!accepted and waited % 2000 == 0) {
            accepted = scan: {
                bus.requestScan(dev) catch break :scan false;
                break :scan true;
            };
        }
        const last = bus.getI64(dev, "org.freedesktop.NetworkManager.Device.Wireless", "LastScan") catch -1;
        if (last > before and last > asked) break;
        sleepMs(250);
    } else {
        if (before > 0 and asked - before < 30_000) {
            fresh_since = before - 15_000;
            out(a, "no new scan could start within 20 s: the scan of {d} s ago is the measurement\n", .{@divTrunc(asked - before, 1000)});
        } else return error.NoScan;
    }
    const heard = try bus.heard(dev);
    var nets: std.ArrayList(rule.Network) = .empty;
    for (heard) |h| {
        // LastSeen is in whole seconds of the boot clock: an entry from before this scan is not counted
        if (h.last_seen_s < 0 or @as(i64, h.last_seen_s) * 1000 + 1000 < fresh_since) continue;
        try nets.append(a, h.net);
    }
    return .{ .table = table, .nets = nets.items };
}

// ---- start

// A device that asked for the hotspot (Daniel, 2026-12-01: "the channel deppends on the phone as well, so, our programs
// negotiate, not the link"): the channels it can use, or only its bands, as its own platform reads them; `said` false
// when it could not tell (then nothing is started on a guess: "no compatible wifi, please connect usb cable")
const Device = struct { channels: ?[]const u32 = null, band24: bool = false, band5: bool = false, said: bool = false };

const Request = struct {
    ssid: []const u8 = "",
    psk: []const u8 = "",
    // a move and the return after NetworkManager restarted: the password NetworkManager holds stays, unread
    keep_secret: bool = false,
    channel: u32 = 0,
    same_card: bool = false,
    devices: []const Device = &.{},
    allowed: ?[]const u32 = null, // a move keeps the set the start computed (the state file's allowed= line)
};

// A band given as a device's whole report covers the band's channels up to 165: a 5 GHz flag does not tell that a
// device can use 169 to 177 (the block many devices cannot use, see rule.zig)
fn deviceAccepts(d: Device, ch: u32) bool {
    if (d.channels) |list| {
        for (list) |c| if (c == ch) return true;
        return false;
    }
    if (!rule.is5GHz(ch)) return d.band24;
    return d.band5 and !rule.aboveMain(ch);
}

fn parseChannels(a: Allocator, text: []const u8) ?[]const u32 {
    var list: std.ArrayList(u32) = .empty;
    var it = std.mem.tokenizeAny(u8, text, " ,");
    while (it.next()) |tok| {
        const c = std.fmt.parseInt(u32, tok, 10) catch continue;
        if (c == 0 or c > 233) continue;
        list.append(a, c) catch return null;
    }
    return if (list.items.len == 0) null else list.items;
}

// set when a start ends because no Wi-Fi both sides can use was found (exit 3)
var no_compatible = false;

fn readRequest(a: Allocator) ?Request {
    const buf = a.alloc(u8, 4096) catch return null;
    var n: usize = 0;
    while (n < buf.len) {
        const r = sys.read(0, buf[n..].ptr, buf.len - n);
        if (r <= 0) break;
        n += @intCast(r);
    }
    var req = Request{};
    var devices: std.ArrayList(Device) = .empty;
    var it = std.mem.splitScalar(u8, buf[0..n], '\n');
    while (it.next()) |line| {
        if (std.mem.startsWith(u8, line, "ssid=")) req.ssid = line[5..];
        if (std.mem.startsWith(u8, line, "psk=")) req.psk = line[4..];
        if (std.mem.startsWith(u8, line, "channel=")) req.channel = std.fmt.parseInt(u32, line[8..], 10) catch 0;
        if (devices.items.len >= 8) continue;
        if (std.mem.startsWith(u8, line, "device-channels=")) {
            const list = parseChannels(a, line[16..]);
            devices.append(a, .{ .channels = list, .said = list != null }) catch return null;
        }
        if (std.mem.startsWith(u8, line, "device-bands=")) {
            var d = Device{};
            var bt = std.mem.tokenizeAny(u8, line[13..], " ,");
            while (bt.next()) |b| {
                if (std.mem.eql(u8, b, "2.4")) d.band24 = true;
                if (std.mem.eql(u8, b, "5")) d.band5 = true;
            }
            d.said = d.band24 or d.band5;
            devices.append(a, d) catch return null;
        }
    }
    req.devices = devices.items;
    return req;
}

fn validPsk(p: []const u8) bool {
    if (p.len == 64) {
        for (p) |c| if (!std.ascii.isHex(c)) return false;
        return true;
    }
    if (p.len < 8 or p.len > 63) return false;
    for (p) |c| if (c < 0x20 or c > 0x7e) return false;
    return true;
}

fn channelList(a: Allocator, chans: []const u32) []const u8 {
    var s: std.ArrayList(u8) = .empty;
    for (chans, 0..) |c, i| {
        if (i > 0) s.appendSlice(a, ", ") catch {};
        s.appendSlice(a, std.fmt.allocPrint(a, "{d}", .{c}) catch "") catch {};
    }
    return s.items;
}

const Wifi = struct { iface: []const u8, dev: []const u8 };

fn findWifi(a: Allocator, bus: *nm.Bus, wanted: []const u8) ?Wifi {
    if (wanted.len > 0) {
        const dev = bus.deviceByIface(wanted) catch return null;
        return .{ .iface = wanted, .dev = dev };
    }
    const devs = bus.getPaths("/org/freedesktop/NetworkManager", nm.NM, "Devices") catch return null;
    var pick: ?Wifi = null;
    for (devs) |d| {
        const kind = bus.getU32(d, "org.freedesktop.NetworkManager.Device", "DeviceType") catch continue;
        if (kind != 2) continue; // NM_DEVICE_TYPE_WIFI
        const caps = bus.getU32(d, "org.freedesktop.NetworkManager.Device.Wireless", "WirelessCapabilities") catch 0;
        if (caps & nm.CAP_AP == 0) continue;
        const name = bus.getString(nm.NM, d, "org.freedesktop.NetworkManager.Device", "Interface") catch continue;
        const busy = bus.activeOnDevice(d) != null;
        if (pick == null or !busy) pick = .{ .iface = a.dupe(u8, name) catch continue, .dev = d };
        if (!busy) break;
    }
    return pick;
}

// the channel whose start failed last (a move goes on to the next channel), 0 when none
var last_failed_channel: u32 = 0;

// NMDeviceStateReason names for the reasons an access point's start meets (nm-dbus-interface.h)
fn reasonName(r: u32) []const u8 {
    return switch (r) {
        0 => "none",
        5 => "ip-config-unavailable",
        7 => "no-secrets",
        8 => "supplicant-disconnect",
        9 => "supplicant-config-failed",
        10 => "supplicant-failed",
        11 => "supplicant-timeout",
        36 => "removed",
        38 => "connection-removed",
        39 => "user-requested",
        else => "other",
    };
}

// One activation of the access point; its active connection, or null with the failed device's reason
fn activate(a: Allocator, bus: *nm.Bus, iface: []const u8, dev: []const u8, req: Request, channel: u32, width: u32, reason: *u32) ?[]const u8 {
    reason.* = 0;
    // the device's StateChanged signal carries the reason of a failure (the FAILED state lasts too short for a read)
    var watch = nm.DeviceWatch{};
    bus.watchDevice(dev, &watch) catch errOut(a, "sparky-stereo-hotspot: no watch of the device's state: {s}\n", .{bus.last_error});
    defer watch.stop();
    const active = bus.startAp(dev, .{ .iface = iface, .ssid = req.ssid, .psk = req.psk, .keep_secret = req.keep_secret, .uuid = uuidFor(a, iface) catch "", .channel = channel, .width = width }) catch {
        say(a, "LOCAL14", &.{bus.last_error});
        return null;
    };
    var waited: u32 = 0;
    while (waited < 45_000) : (waited += 250) {
        const state = bus.activeState(active);
        if (state == nm.STATE_ACTIVATED) return active;
        bus.pump(if (state == nm.STATE_DEACTIVATED) 0 else 250);
        if (watch.failed) reason.* = watch.failed_reason;
        if (reason.* == 0) {
            const dr = bus.deviceStateAndReason(dev);
            if (dr.state == 120) reason.* = dr.reason;
        }
        if (state == nm.STATE_DEACTIVATED) return null;
    }
    bus.deactivate(active) catch {};
    return null;
}

const StartResult = struct { channel: u32, width: u32, kind: rule.Kind, active: []const u8 };

// Chooses and starts; `exclude` holds the channels this session already tried. Says why it stops, never silently.
// Is the installed network-manager the edition's (its version carries +stereo3d), which asks for the secondary channel
// below where the primary is the upper member of its 40 MHz pair? Debian's 1.58 asks above only (row 1016)
fn nmAsksSecondaryBelow(a: Allocator) bool {
    const st = readFile(a, "/var/lib/dpkg/status", 64 << 20) orelse return false;
    const at = std.mem.indexOf(u8, st, "\nPackage: network-manager\n") orelse return false;
    const end = std.mem.indexOfPos(u8, st, at + 1, "\n\n") orelse st.len;
    const stanza = st[at..end];
    if (std.mem.indexOf(u8, stanza, "\nStatus: install ok installed") == null) return false;
    const v = std.mem.indexOf(u8, stanza, "\nVersion: ") orelse return false;
    const line_end = std.mem.indexOfScalarPos(u8, stanza, v + 1, '\n') orelse stanza.len;
    return std.mem.indexOf(u8, stanza[v..line_end], "+stereo3d") != null;
}

fn startOnce(a: Allocator, bus: *nm.Bus, iface: []const u8, dev: []const u8, req: Request, exclude: []const u32, quiet: bool) ?StartResult {
    rule.nm_secondary_below = nmAsksSecondaryBelow(a);
    out(a, "network-manager={s}\n", .{if (rule.nm_secondary_below) "secondary-below" else "secondary-above-only"});
    const ifz = a.dupeZ(u8, iface) catch return null;
    const ifindex = sys.if_nametoindex(ifz.ptr);
    if (ifindex == 0) {
        say(a, "LOCAL15", &.{});
        return null;
    }
    const m = measure(a, bus, dev, ifindex) catch |e| {
        say(a, "LOCAL23", &.{if (e == error.NoScan) "the scan did not finish" else if (e == error.Netlink) "nl80211" else bus.last_error});
        return null;
    };
    var choice: rule.Choice = undefined;
    var allowed: ?[]const u32 = null;
    if (req.channel != 0) {
        // the person's channel must be one this card may serve here (its table, read from the card); else said
        const served = for (m.table.channels) |c| {
            if (c.number == req.channel) break c.usable;
        } else false;
        if (!served) {
            say(a, "LOCAL32", &.{num(a, req.channel)});
            return null;
        }
        // a device that asked must be able to use the person's channel too: never a channel it did not name
        for (req.devices) |d| if (!d.said or !deviceAccepts(d, req.channel)) {
            no_compatible = true;
            say(a, "LOCAL35", &.{num(a, req.channel)});
            keep(a, "no-compatible", "LOCAL35", &.{num(a, req.channel)}, "{\"severity\":\"failed\"}");
            sayCable(a);
            return null;
        };
        var count: u32 = 0;
        var strongest: u8 = 0;
        for (m.nets) |n| if (rule.covers(n, req.channel)) {
            count += 1;
            strongest = @max(strongest, n.strength);
        };
        choice = .{ .channel = req.channel, .width = if (count == 0) rule.widthFor(m.table.channels, m.nets, req.channel, m.table.card_max) else 20, .kind = .chosen_by_person, .strongest = strongest, .count = count };
    } else {
        const caps = bus.getU32(dev, "org.freedesktop.NetworkManager.Device.Wireless", "WirelessCapabilities") catch 0;
        // the asking devices' set: the card's channels every one of them can use (none asked: null, the review's order)
        allowed = req.allowed;
        if (allowed == null and req.devices.len > 0) {
            for (req.devices) |d| if (!d.said) {
                no_compatible = true;
                say(a, "LOCAL34", &.{});
                keep(a, "no-compatible", "LOCAL34", &.{}, "{\"severity\":\"failed\"}");
                sayCable(a);
                return null;
            };
            var set: std.ArrayList(u32) = .empty;
            for (m.table.channels) |c| {
                if (!c.usable) continue;
                const every = for (req.devices) |d| {
                    if (!deviceAccepts(d, c.number)) break false;
                } else true;
                if (every) set.append(a, c.number) catch return null;
            }
            allowed = set.items;
        }
        var five = caps & nm.CAP_5GHZ != 0;
        if (five and rule.chooseFor(m.table.channels, m.nets, true, exclude, m.table.card_max, allowed) == null and exclude.len == 0) five = false;
        choice = rule.chooseFor(m.table.channels, m.nets, five, exclude, m.table.card_max, allowed) orelse {
            if (allowed != null and exclude.len == 0) {
                no_compatible = true;
                say(a, "LOCAL33", &.{});
                keep(a, "no-compatible", "LOCAL33", &.{}, "{\"severity\":\"failed\"}");
                sayCable(a);
            } else say(a, "LOCAL22", &.{});
            return null;
        };
    }
    const kind_s = switch (choice.kind) {
        .free => "free",
        .covered => "covered",
        .chosen_by_person => "person",
    };
    var active: []const u8 = "";
    var reason: u32 = 0;
    // the widest start first; a card that does not start the access point that wide gets the same channel at 20 MHz,
    // said (measured in the guest: 48 at 80 MHz timed out in wpa_supplicant, 40 at 80 MHz came up)
    var try_width = choice.width;
    while (true) {
        // written before the access point starts: NetworkManager's dispatcher starts the hotspot's life as soon as it is up
        const allowed_line = if (allowed) |set| std.fmt.allocPrint(a, "allowed={s}\n", .{channelList(a, set)}) catch "" else "";
        const state_text = std.fmt.allocPrint(a, "channel={d}\nwidth={d}\nkind={s}\nstrongest={d}\ncount={d}\nband={s}\nuuid={s}\nexclude={s}\nfirst={d}\n{s}{s}", .{ choice.channel, try_width, kind_s, choice.strongest, choice.count, if (rule.is5GHz(choice.channel)) "a" else "bg", uuidFor(a, iface) catch "", channelList(a, exclude), if (exclude.len > 0) exclude[0] else choice.channel, if (req.same_card) "uplink=same\n" else "", allowed_line }) catch "";
        _ = writeFileAtomic(a, statePath(a, iface), state_text);
        if (activate(a, bus, iface, dev, req, choice.channel, try_width, &reason)) |ac| {
            active = ac;
            break;
        }
        if (try_width == 20) {
            const why = std.fmt.allocPrint(a, "NetworkManager's reason {d} ({s}) on channel {d}", .{ reason, reasonName(reason), choice.channel }) catch "";
            say(a, "LOCAL14", &.{why});
            last_failed_channel = choice.channel;
            return null;
        }
        out(a, "the card did not start the access point {d} MHz wide on channel {d} (NetworkManager's reason {d}, {s}): 20 MHz\n", .{ try_width, choice.channel, reason, reasonName(reason) });
        try_width = 20;
    }
    choice.width = try_width;
    // the width the card really serves (a refused 40 MHz pair falls back to 20 MHz without an error): said and reported
    served: {
        var link = nl.Nl.open(a) catch break :served;
        defer link.close();
        const info = nl.ifaceInfo(&link, a, ifindex) catch break :served;
        if (info.iftype != nl.IFTYPE_AP or info.width == 0 or info.width == choice.width) break :served;
        out(a, "the card serves channel {d} {d} MHz wide, not the {d} MHz asked\n", .{ choice.channel, info.width, choice.width });
        choice.width = info.width;
        const fixed = std.mem.replaceOwned(u8, a, readFile(a, statePath(a, iface), 4096) orelse "", std.fmt.allocPrint(a, "width={d}\n", .{try_width}) catch "", std.fmt.allocPrint(a, "width={d}\n", .{info.width}) catch "") catch "";
        if (fixed.len > 0) _ = writeFileAtomic(a, statePath(a, iface), fixed);
    }
    if (!quiet) {
        out(a, "channel={d}\nwidth={d}\nband={s}\nstandards={s}\nuuid={s}\nactive={s}\naddress={s}\n", .{ choice.channel, choice.width, if (rule.is5GHz(choice.channel)) "a" else "bg", standardsText(a, m.table.standards, rule.is5GHz(choice.channel)), uuidFor(a, iface) catch "", active, bus.addressOf(dev) });
        sayChoice(a, choice);
    }
    return .{ .channel = choice.channel, .width = choice.width, .kind = choice.kind, .active = active };
}

fn num(a: Allocator, v: anytype) []const u8 {
    return std.fmt.allocPrint(a, "{d}", .{v}) catch "";
}

fn sayChoice(a: Allocator, c: rule.Choice) void {
    switch (c.kind) {
        .free => if (rule.is5GHz(c.channel)) say(a, "LOCAL1", &.{ num(a, c.channel), num(a, c.width) }) else say(a, "LOCAL5", &.{num(a, c.channel)}),
        .covered => say(a, "LOCAL2", &.{ num(a, c.channel), num(a, c.strongest), num(a, c.count) }),
        .chosen_by_person => if (c.count == 0) say(a, "LOCAL3", &.{num(a, c.channel)}) else say(a, "LOCAL4", &.{ num(a, c.channel), num(a, c.count) }),
    }
    // nothing new is said unless a channel above 165 is used (many devices cannot see it there)
    if (rule.aboveMain(c.channel)) say(a, "LOCAL29", &.{num(a, c.channel)});
}

// What the card offers, as words: n (HT), ac (VHT, 5 GHz only), ax (HE for an access point)
fn standardsText(a: Allocator, s: u8, five: bool) []const u8 {
    var b: std.ArrayList(u8) = .empty;
    if (s & nl.STD_N != 0) b.appendSlice(a, "n") catch {};
    if (five and s & nl.STD_AC != 0) b.appendSlice(a, if (b.items.len > 0) " ac" else "ac") catch {};
    if (s & nl.STD_AX != 0) b.appendSlice(a, if (b.items.len > 0) " ax" else "ax") catch {};
    return b.items;
}

// The PC's side of the negotiation (Daniel, 2026-12-01: "the pc also might have different harware - see why it must be
// negotiated?"): what this card may serve here, read from the card; no list of channels is written into the program
fn cmdChannels(a: Allocator, wanted: []const u8) u8 {
    var bus = nm.Bus.open(a) catch {
        errOut(a, "sparky-stereo-hotspot: NetworkManager is not reachable\n", .{});
        return 1;
    };
    defer bus.close();
    const w = findWifi(a, &bus, wanted) orelse {
        say(a, "LOCAL15", &.{});
        return 1;
    };
    if (!validIface(w.iface)) return 1;
    const ifz = a.dupeZ(u8, w.iface) catch return 1;
    const idx = sys.if_nametoindex(ifz.ptr);
    if (idx == 0) return 1;
    var link = nl.Nl.open(a) catch return 1;
    defer link.close();
    const info = nl.ifaceInfo(&link, a, idx) catch return 1;
    const table = nl.channelTable(&link, a, info.wiphy) catch return 1;
    var nums: std.ArrayList(u32) = .empty;
    for (table.channels) |c| if (c.usable) nums.append(a, c.number) catch return 1;
    std.mem.sort(u32, nums.items, {}, std.sort.asc(u32));
    var line: std.ArrayList(u8) = .empty;
    for (nums.items, 0..) |c, i| line.print(a, "{s}{d}", .{ if (i > 0) " " else "", c }) catch return 1;
    const widths = switch (table.card_max) {
        80 => "20 40 80",
        40 => "20 40",
        else => "20",
    };
    var any5 = false;
    for (nums.items) |c| if (rule.is5GHz(c)) {
        any5 = true;
    };
    out(a, "channels={s}\nwidths={s}\nstandards={s}\n", .{ line.items, widths, standardsText(a, table.standards, any5) });
    return 0;
}

// the interface a start is for, once known (the request's --iface, then the card found), for its refusal record
var start_iface: []const u8 = "";

fn cmdStart(a: Allocator, wanted: []const u8) u8 {
    start_iface = wanted;
    const rc = startCommand(a, wanted);
    if (start_iface.len > 0 and validIface(start_iface)) {
        if (rc == 0) {
            const z = a.dupeZ(u8, refusedPath(a, start_iface)) catch return rc;
            _ = sys.unlink(z.ptr);
        } else {
            recordRefusal(a, start_iface);
            // a start that did not come up leaves no profile, and so no password, in NetworkManager
            var bus = nm.Bus.open(a) catch return rc;
            defer bus.close();
            forget(a, &bus, start_iface);
        }
    }
    return rc;
}

// ---- the profile's life in NetworkManager (continuation 6). The profile is kept in NetworkManager's memory, so that a
// restart of NetworkManager keeps it and its password (nm.zig, startAp); whenever the hotspot ends otherwise (a stop by
// the person, the network applet or the device that asked; a start that failed) it is deleted, as NetworkManager
// deleted the volatile profile of 0.1.4 at its end.
fn forget(a: Allocator, bus: *nm.Bus, iface: []const u8) void {
    const uuid = uuidFor(a, iface) catch return;
    const conn = bus.profileByUuid(uuid) orelse return;
    if (bus.activeByUuid(uuid)) |ac| {
        const st = bus.activeState(ac);
        if (st == 1 or st == nm.STATE_ACTIVATED) return; // up or coming up: not this program's to forget now
    }
    bus.deleteProfile(conn) catch {
        errOut(a, "sparky-stereo-hotspot: NetworkManager did not delete the hotspot's profile on {s}: {s}\n", .{ iface, bus.last_error });
        return;
    };
    out(a, "the hotspot's profile on {s} is deleted: NetworkManager holds its password no longer\n", .{iface});
}

fn cmdForget(a: Allocator, iface: []const u8) u8 {
    if (!validIface(iface)) return 2;
    var bus = nm.Bus.open(a) catch return 1;
    defer bus.close();
    forget(a, &bus, iface);
    return 0;
}

fn startCommand(a: Allocator, wanted: []const u8) u8 {
    const req = readRequest(a) orelse return 2;
    if (req.ssid.len == 0 or req.ssid.len > 32) {
        say(a, "LOCAL16", &.{render(a, "LOCAL24", &.{})});
        return 2;
    }
    // an empty password is an open hotspot, as KDE's hotspot settings allow ("Hotspot password must either be empty or ...")
    if (req.psk.len > 0 and !validPsk(req.psk)) {
        say(a, "LOCAL16", &.{render(a, "LOCAL25", &.{})});
        return 2;
    }
    if (req.channel != 0 and !((req.channel >= 1 and req.channel <= 13) or (req.channel >= 36 and req.channel <= 177))) {
        say(a, "LOCAL16", &.{num(a, req.channel)});
        return 2;
    }
    var bus = nm.Bus.open(a) catch {
        say(a, "LOCAL14", &.{"NetworkManager is not reachable"});
        return 1;
    };
    defer bus.close();
    if (!(bus.getBool("/org/freedesktop/NetworkManager", nm.NM, "WirelessHardwareEnabled") catch true)) {
        say(a, "LOCAL7", &.{});
        return 1;
    }
    if (!(bus.getBool("/org/freedesktop/NetworkManager", nm.NM, "WirelessEnabled") catch true)) {
        bus.setWirelessEnabled() catch {
            say(a, "LOCAL14", &.{bus.last_error});
            return 1;
        };
        say(a, "LOCAL6", &.{});
        sleepMs(3000);
    }
    const w = findWifi(a, &bus, wanted) orelse {
        say(a, "LOCAL15", &.{});
        return 1;
    };
    if (!validIface(w.iface)) return 2;
    start_iface = w.iface;
    // already up: the same hotspot is not started twice
    if (bus.activeByUuid(uuidFor(a, w.iface) catch "")) |ac| {
        if (bus.activeState(ac) == nm.STATE_ACTIVATED) {
            if (readFile(a, statePath(a, w.iface), 4096)) |st| out(a, "{s}", .{st});
            out(a, "active={s}\naddress={s}\n", .{ ac, bus.addressOf(w.dev) });
            return 0;
        }
    }
    var waited: u32 = 0;
    while (waited < 15_000) : (waited += 250) {
        const st = bus.getU32(w.dev, "org.freedesktop.NetworkManager.Device", "State") catch 0;
        if (st >= 30) break; // NM_DEVICE_STATE_DISCONNECTED or further: NetworkManager can use the card
        sleepMs(250);
    }
    // the internet this computer reaches through the same card is gone once the card serves: said before, kept after
    var r = req;
    r.same_card = bus.uplinkUses(w.dev);
    _ = startOnce(a, &bus, w.iface, w.dev, r, &.{}, false) orelse return if (no_compatible) 3 else 1;
    clear("no-compatible");
    if (r.same_card) say(a, "LOCAL8", &.{});
    return 0;
}

fn cmdStop(a: Allocator, wanted: []const u8) u8 {
    var bus = nm.Bus.open(a) catch return 1;
    defer bus.close();
    const w = findWifi(a, &bus, wanted) orelse return 1;
    const uuid = uuidFor(a, w.iface) catch "";
    // a stop by the person or by the device that asked: never undone; the profile goes with it (NetworkManager stops
    // the hotspot first), and with it the password
    const conn = bus.profileByUuid(uuid) orelse return 0;
    if (validIface(w.iface)) {
        const z = a.dupeZ(u8, returnPath(a, w.iface)) catch "";
        if (z.len > 0) _ = sys.unlink(z.ptr);
    }
    bus.deleteProfile(conn) catch {
        say(a, "LOCAL14", &.{bus.last_error});
        return 1;
    };
    return 0;
}

// ---- the dry run

fn cmdChoose(a: Allocator, wanted: []const u8) u8 {
    var bus = nm.Bus.open(a) catch return 1;
    defer bus.close();
    const w = findWifi(a, &bus, wanted) orelse {
        say(a, "LOCAL15", &.{});
        return 1;
    };
    const ifz = a.dupeZ(u8, w.iface) catch return 1;
    const m = measure(a, &bus, w.dev, sys.if_nametoindex(ifz.ptr)) catch |e| {
        say(a, "LOCAL23", &.{if (e == error.NoScan) "the scan did not finish" else @errorName(e)});
        return 1;
    };
    rule.nm_secondary_below = nmAsksSecondaryBelow(a);
    out(a, "{s}: {d} networks heard in this scan; network-manager={s}\n", .{ w.iface, m.nets.len, if (rule.nm_secondary_below) "secondary-below" else "secondary-above-only" });
    for (m.table.channels, 0..) |c, i| {
        // the channels a hotspot could take: 1, 6 and 11, and the 5 GHz band plan's 20 MHz channels (36 to 177)
        if (!rule.is5GHz(c.number) and c.number != 1 and c.number != 6 and c.number != 11) continue;
        if (rule.is5GHz(c.number) and (c.number < 36 or c.number > 177 or (c.number < 149 and (c.number - 36) % 4 != 0) or (c.number >= 149 and (c.number - 149) % 4 != 0))) continue;
        if (!c.usable) {
            out(a, "{s}\n", .{render(a, "LOCAL20", &.{ num(a, c.number), m.table.reasons[i] })});
            continue;
        }
        var count: u32 = 0;
        var strongest: u8 = 0;
        for (m.nets) |n| if (rule.covers(n, c.number)) {
            count += 1;
            strongest = @max(strongest, n.strength);
        };
        if (count == 0) out(a, "{s}\n", .{render(a, "LOCAL18", &.{num(a, c.number)})}) else out(a, "{s}\n", .{render(a, "LOCAL19", &.{ num(a, c.number), num(a, count), num(a, strongest) })});
    }
    const caps = bus.getU32(w.dev, "org.freedesktop.NetworkManager.Device.Wireless", "WirelessCapabilities") catch 0;
    const c = rule.choose(m.table.channels, m.nets, caps & nm.CAP_5GHZ != 0, &.{}, m.table.card_max) orelse rule.choose(m.table.channels, m.nets, false, &.{}, m.table.card_max) orelse {
        out(a, "{s}\n", .{render(a, "LOCAL22", &.{})});
        return 1;
    };
    out(a, "{s}\n", .{render(a, "LOCAL21", &.{ num(a, c.channel), num(a, c.width) })});
    sayChoice(a, c);
    return 0;
}

// Says what the card serves now: another program's hotspot (NetworkManager's saved profile brought up by itself, for
// one), this program's (its choice and reason), or, when nothing serves, the last start of this program since the
// computer started, or that there was none. Exit 0 whenever it could say; 1 only when it could not ask.
fn cmdStatus(a: Allocator, wanted: []const u8) u8 {
    var bus = nm.Bus.open(a) catch {
        errOut(a, "sparky-stereo-hotspot: NetworkManager is not reachable: {s}\n", .{"no system bus"});
        return 1;
    };
    defer bus.close();
    const w = findWifi(a, &bus, wanted) orelse {
        say(a, "LOCAL15", &.{});
        return 1;
    };
    if (!validIface(w.iface)) return 1;
    var ap_channel: u32 = 0;
    ap: {
        const ifz = a.dupeZ(u8, w.iface) catch break :ap;
        const idx = sys.if_nametoindex(ifz.ptr);
        if (idx == 0) break :ap;
        var link = nl.Nl.open(a) catch break :ap;
        defer link.close();
        const info = nl.ifaceInfo(&link, a, idx) catch break :ap;
        if (info.iftype == nl.IFTYPE_AP) ap_channel = rule.channelOf(info.freq);
    }
    const ours = if (bus.activeByUuid(uuidFor(a, w.iface) catch "")) |ac| bus.activeState(ac) == nm.STATE_ACTIVATED else false;
    if (ap_channel != 0 and !ours) {
        out(a, "state=other\nchannel={d}\nstarted-by=another-program\n", .{ap_channel});
        say(a, "LOCAL30", &.{num(a, ap_channel)});
        if (rule.aboveMain(ap_channel)) say(a, "LOCAL29", &.{num(a, ap_channel)});
        return 0;
    }
    const up = ap_channel != 0 and ours;
    if (!up) {
        // a start refused since the last one that worked: that refusal is the last start
        if (readFile(a, refusedPath(a, w.iface), 4096)) |rf| {
            var key: []const u8 = "";
            var args: std.ArrayList([]const u8) = .empty;
            var it = std.mem.splitScalar(u8, rf, '\n');
            while (it.next()) |line| {
                if (std.mem.startsWith(u8, line, "key=")) key = line[4..];
                if (std.mem.startsWith(u8, line, "arg=")) args.append(a, line[4..]) catch {};
            }
            if (key.len > 0 and std.mem.startsWith(u8, key, "LOCAL")) {
                out(a, "state=refused\n", .{});
                const kz = a.dupeZ(u8, key) catch return 1;
                say(a, kz.ptr, args.items);
                return 0;
            }
        }
    }
    const st = readFile(a, statePath(a, w.iface), 4096) orelse {
        out(a, "state=none\n", .{});
        say(a, "LOCAL31", &.{w.iface});
        return 0;
    };
    if (!up) {
        // stopped: said so, and the last start apart
        out(a, "state=stopped\n{s}", .{st});
        say(a, "LOCAL37", &.{ field(st, "channel") orelse "?", field(st, "width") orelse "20" });
        return 0;
    }
    out(a, "state=up\n{s}", .{st});
    const ch = std.fmt.parseInt(u32, field(st, "channel") orelse "0", 10) catch 0;
    const kind = field(st, "kind") orelse "";
    const c = rule.Choice{
        .channel = ch,
        .width = std.fmt.parseInt(u32, field(st, "width") orelse "20", 10) catch 20,
        .kind = if (std.mem.eql(u8, kind, "covered")) .covered else if (std.mem.eql(u8, kind, "person")) .chosen_by_person else .free,
        .strongest = std.fmt.parseInt(u8, field(st, "strongest") orelse "0", 10) catch 0,
        .count = std.fmt.parseInt(u32, field(st, "count") orelse "0", 10) catch 0,
    };
    sayChoice(a, c);
    return 0;
}

// ---- the hotspot's life

const Peer = struct { mac: [6]u8, first: i64, flags: u32 = 0, gone: bool = false, failed_radio: bool = false };

fn cmdLife(base: Allocator, iface: []const u8) u8 {
    if (!validIface(iface)) return 2;
    _ = sys.signal(sys.SIGTERM, onSignal);
    _ = sys.signal(sys.SIGINT, onSignal);
    var bus = nm.Bus.open(base) catch return 1;
    defer bus.close();
    const ifz = base.dupeZ(u8, iface) catch return 1;
    const ifindex = sys.if_nametoindex(ifz.ptr);
    if (ifindex == 0) return 1;
    const dev = bus.deviceByIface(iface) catch return 1;
    var events = nl.Nl.open(base) catch return 1;
    defer events.close();
    nl.joinMlme(&events) catch return 1;
    var query = nl.Nl.open(base) catch return 1;
    defer query.close();

    clear("no-join");
    // a hotspot is up again: what said that one could not come back after NetworkManager restarted is over
    clear("not-back");
    clear("stays-off");
    // NetworkManager's process now: its dispatcher's "down" is told from a stop by it (nm-down)
    _ = writeFileAtomic(base, nmPidPath(base, iface), std.fmt.allocPrint(base, "{d}\n", .{bus.unitMainPid("NetworkManager.service")}) catch "");
    // which profile is up (its UUID, no secret): when NetworkManager is killed no dispatcher "down" comes, and
    // nm-stopped (NetworkManager's ExecStopPost) brings this one back
    if (bus.activeOnDevice(dev)) |ac| {
        const u = bus.activeUuid(ac);
        if (u.len > 0) _ = writeFileAtomic(base, apPath(base, iface), std.fmt.allocPrint(base, "uuid={s}\n", .{u}) catch "");
    }
    // Docker's nftables backend (experimental since Docker 29.0.0) has no DOCKER-USER chain and, Docker's documentation
    // says, neither enables forwarding nor drops another interface's: nothing to add there
    const docker_rules = firewallUp(base, iface);
    if (!docker_rules and std.mem.eql(u8, bus.unitState("docker.service"), "active"))
        out(base, "Docker runs without its DOCKER-USER chain (its nftables backend): it drops nothing of {s}, no rule added\n", .{iface});
    // ufw keeps its rules in iptables' own FORWARD chain, after Docker's jump to DOCKER-USER: the two rules there pass
    // the hotspot's traffic before ufw's forward policy sees it (measured in the guest: forward policy DROP, the phone
    // reached the internet); firewalld and a person's nftables table are base chains of their own, where a drop stays
    // final, so the plain notice is true for them
    if (personsFirewall(base, &bus)) |name| {
        // netfilter-persistent's saved rules live in the same iptables chains as ufw's
        if (docker_rules and (std.mem.eql(u8, name, "ufw") or std.mem.indexOf(u8, name, "netfilter-persistent") != null))
            keep(base, "firewall", "LOCAL36", &.{ name, iface }, "{\"severity\":\"notice\"}")
        else
            keep(base, "firewall", "LOCAL9", &.{ name, iface }, "{\"severity\":\"notice\"}");
    }
    internetPath(base, &bus, iface);

    const st0 = readFile(base, statePath(base, iface), 4096) orelse "";
    const ours = field(st0, "uuid") != null and bus.activeByUuid(field(st0, "uuid").?) != null;
    var kind = field(st0, "kind") orelse "";
    var channel = std.fmt.parseInt(u32, field(st0, "channel") orelse "0", 10) catch 0;
    if (!ours) {
        kind = "";
        channel = blk: {
            const info = nl.ifaceInfo(&query, base, ifindex) catch break :blk 0;
            break :blk rule.channelOf(info.freq);
        };
    }
    if (std.mem.eql(u8, kind, "covered")) keep(base, "covered", "LOCAL2", &.{ num(base, channel), field(st0, "strongest") orelse "0", field(st0, "count") orelse "0" }, "{\"severity\":\"degraded\"}");
    if (std.mem.eql(u8, kind, "person") and !std.mem.eql(u8, field(st0, "count") orelse "0", "0")) keep(base, "covered", "LOCAL4", &.{ num(base, channel), field(st0, "count") orelse "0" }, "{\"severity\":\"degraded\"}");
    if (std.mem.eql(u8, field(st0, "band") orelse "a", "bg")) keep(base, "band24", "LOCAL5", &.{num(base, channel)}, "{\"severity\":\"notice\"}");
    if (std.mem.eql(u8, field(st0, "uplink") orelse "", "same")) keep(base, "no-uplink", "LOCAL8", &.{}, "{\"severity\":\"degraded\"}");
    if (rule.aboveMain(channel)) keep(base, "above165", "LOCAL29", &.{num(base, channel)}, "{\"severity\":\"notice\"}");

    var tried: std.ArrayList(u32) = .empty;
    var tried_free: bool = std.mem.eql(u8, kind, "free");
    tried.append(base, channel) catch {};
    var peers: std.ArrayList(Peer) = .empty;
    var joined_ever = false;
    var told_end = false;
    var not_ap_since: i64 = 0;
    var arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer arena.deinit();
    var last_iface_check: i64 = 0;

    while (!@atomicLoad(bool, &stop_requested, .seq_cst)) {
        _ = arena.reset(.retain_capacity);
        const a = arena.allocator();
        var pfd = [_]sys.Pollfd{.{ .fd = events.fd, .events = sys.POLLIN }};
        const pr = sys.poll(&pfd, 1, 200);
        const now = nowMs(sys.CLOCK_MONOTONIC);
        if (pr > 0) {
            const evs = nl.readEvents(&events, a) catch &.{};
            for (evs) |ev| {
                if (ev.ifindex != ifindex) continue;
                if (ev.cmd == nl.CMD_NEW_STATION) {
                    peers.append(base, .{ .mac = ev.mac, .first = now }) catch {};
                } else {
                    for (peers.items) |*p| if (std.mem.eql(u8, &p.mac, &ev.mac) and !p.gone) {
                        p.gone = true;
                        if (p.flags & nl.FLAG_AUTHENTICATED == 0) p.failed_radio = true;
                    };
                }
            }
        }
        for (peers.items) |*p| {
            if (p.gone) continue;
            const f = nl.stationFlags(&query, a, ifindex, p.mac) orelse continue;
            p.flags |= f;
            if (f & nl.FLAG_AUTHORIZED != 0 and !joined_ever) {
                joined_ever = true;
                out(a, "a device joined the hotspot on channel {d}\n", .{channel});
                clear("moved");
                clear("no-join");
            }
            if (f & nl.FLAG_AUTHENTICATED == 0 and now - p.first >= TRY_WINDOW_MS) p.failed_radio = true;
        }
        // the interface still serves an access point? (a stop from elsewhere ends the life)
        if (now - last_iface_check >= 2000) {
            last_iface_check = now;
            const info = nl.ifaceInfo(&query, a, ifindex) catch nl.IfInfo{ .wiphy = 0, .iftype = 0, .freq = 0, .width = 0 };
            if (info.iftype != nl.IFTYPE_AP) {
                if (not_ap_since == 0) not_ap_since = now;
                if (now - not_ap_since > 10_000) break;
            } else not_ap_since = 0;
        }
        if (joined_ever or told_end) continue;
        var earliest: i64 = 0;
        var anyone_authorized = false;
        for (peers.items) |p| {
            if (p.flags & nl.FLAG_AUTHORIZED != 0) anyone_authorized = true;
            if (p.failed_radio and (earliest == 0 or p.first < earliest)) earliest = p.first;
        }
        if (anyone_authorized or earliest == 0 or now - earliest < TRY_WINDOW_MS) continue;
        // a device tried and none joined: the next measured channel, said; the person's own channel is kept, said
        out(a, "no device could join the hotspot on channel {d}: a device tried for {d} s and its join never completed\n", .{ channel, @divTrunc(now - earliest, 1000) });
        if (!ours or std.mem.eql(u8, kind, "person")) {
            keep(base, "no-join", "LOCAL13", &.{num(base, channel)}, noJoinDetails(base));
            told_end = true;
            continue;
        }
        const moved = move(base, &bus, iface, dev, &tried, &tried_free) orelse {
            const all = channelList(base, tried.items);
            if (tried_free) keep(base, "no-join", "LOCAL12", &.{all}, noJoinDetails(base)) else keep(base, "no-join", "LOCAL11", &.{all}, noJoinDetails(base));
            told_end = true;
            continue;
        };
        keep(base, "moved", "LOCAL10", &.{ num(base, channel), num(base, moved) }, "{\"severity\":\"degraded\"}");
        if (rule.aboveMain(moved)) keep(base, "above165", "LOCAL29", &.{num(base, moved)}, "{\"severity\":\"notice\"}") else clear("above165");
        channel = moved;
        peers.clearRetainingCapacity();
        not_ap_since = 0;
    }
    for ([_][*:0]const u8{ "covered", "band24", "no-uplink", "firewall", "moved", "above165", "back", "path" }) |k| clear(k);
    pathRestore(base, iface);
    return 0;
}

fn nmPidPath(a: Allocator, iface: []const u8) []const u8 {
    return std.fmt.allocPrint(a, "{s}/{s}.nm", .{ RUN, iface }) catch "";
}

fn returnPath(a: Allocator, iface: []const u8) []const u8 {
    return std.fmt.allocPrint(a, "{s}/{s}.return", .{ RUN, iface }) catch "";
}

fn apPath(a: Allocator, iface: []const u8) []const u8 {
    return std.fmt.allocPrint(a, "{s}/{s}.ap", .{ RUN, iface }) catch "";
}

// The devices a hotspot made forward, one line each: "IF DEV" (no secret)
const PATH_RECORD = RUN ++ "/forwarding";

fn unlinkPath(a: Allocator, path: []const u8) void {
    const z = a.dupeZ(u8, path) catch return;
    _ = sys.unlink(z.ptr);
}

// ---- the internet's path (continuation 6). A device on the hotspot reaches the internet only when the device that
// carries this computer's internet forwards too: the kernel checks forwarding on the device a packet comes in on, and
// the answers come in on that one. NetworkManager 1.56 and newer set forwarding per device: on the shared one, and,
// with ipv4.forwarding auto (its default), on every device it activates while a shared connection is up, never on one
// it does not manage (_dev_ipforwarding4_start in src/core/devices/nm-device.c; commit 32cbf4c629a3, "ip: shared: stop
// using the global forwarding", Inigo Huguet: the global switch "affects to all the devices, maybe forcing them to
// behave in a way different to what the user requested"). Docker's daemon sets forwarding on every device.
// So: where NetworkManager manages the device, its own rule decides and a refusal there is the person's setting (said);
// where another manager configures the device (systemd-networkd), its setting decides (said); where nothing manages it
// (ifupdown, a link made by hand, a VPN's own tool), this program sets what NetworkManager sets for a device it
// manages, for exactly the time the hotspot is up, and gives the device back the value it had.

// The devices of this computer's IPv4 default routes (/proc/net/route: destination and mask 0)
fn defaultRouteDevices(a: Allocator) []const []const u8 {
    var list: std.ArrayList([]const u8) = .empty;
    const text = readFile(a, "/proc/net/route", 64 << 10) orelse return list.items;
    var lines = std.mem.splitScalar(u8, text, '\n');
    _ = lines.next();
    while (lines.next()) |line| {
        var cols = std.mem.tokenizeAny(u8, line, " \t");
        const dev = cols.next() orelse continue;
        const dest = cols.next() orelse continue;
        _ = cols.next(); // gateway
        _ = cols.next(); // flags
        _ = cols.next(); // refcnt
        _ = cols.next(); // use
        _ = cols.next(); // metric
        const mask = cols.next() orelse continue;
        if (!std.mem.eql(u8, dest, "00000000") or !std.mem.eql(u8, mask, "00000000") or !validIface(dev)) continue;
        const seen = for (list.items) |d| {
            if (std.mem.eql(u8, d, dev)) break true;
        } else false;
        if (!seen) list.append(a, dev) catch {};
    }
    return list.items;
}

fn forwardingPath(a: Allocator, dev: []const u8) []const u8 {
    return std.fmt.allocPrint(a, "/proc/sys/net/ipv4/conf/{s}/forwarding", .{dev}) catch "";
}

fn forwards(a: Allocator, dev: []const u8) ?bool {
    const v = readFile(a, forwardingPath(a, dev), 16) orelse return null;
    return std.mem.startsWith(u8, std.mem.trim(u8, v, " \n"), "1");
}

fn setForwarding(a: Allocator, dev: []const u8, value: []const u8) bool {
    const p = a.dupeZ(u8, forwardingPath(a, dev)) catch return false;
    const fd = sys.open(p.ptr, sys.O_WRONLY | sys.O_CLOEXEC);
    if (fd < 0) return false;
    defer _ = sys.close(fd);
    return sys.write(fd, value.ptr, value.len) == @as(isize, @intCast(value.len));
}

// Who configures this device: NetworkManager (a profile it activated, not an external one), systemd-networkd (its link
// state file says it configured it), or nobody
const Owner = enum { network_manager, networkd, none };

fn ownerOf(a: Allocator, bus: *nm.Bus, dev: []const u8) Owner {
    nm_owner: {
        const d = bus.deviceByIface(dev) catch break :nm_owner;
        if (!(bus.getBool(d, nm.DEVICE, "Managed") catch false)) break :nm_owner;
        const ac = bus.activeOnDevice(d) orelse break :nm_owner;
        const conn = bus.getPath(ac, "org.freedesktop.NetworkManager.Connection.Active", "Connection") catch break :nm_owner;
        const flags = bus.getU32(conn, "org.freedesktop.NetworkManager.Settings.Connection", "Flags") catch break :nm_owner;
        if (flags & 0x8 != 0) break :nm_owner; // NM_SETTINGS_CONNECTION_FLAG_EXTERNAL: configured by someone else
        return .network_manager;
    }
    const z = a.dupeZ(u8, dev) catch return .none;
    const idx = sys.if_nametoindex(z.ptr);
    if (idx != 0) {
        const p = std.fmt.allocPrint(a, "/run/systemd/netif/links/{d}", .{idx}) catch return .none;
        if (readFile(a, p, 16 << 10)) |state| {
            if (field(state, "ADMIN_STATE")) |s| if (std.mem.eql(u8, s, "configured") or std.mem.eql(u8, s, "configuring")) return .networkd;
        }
    }
    return .none;
}

fn internetPath(a: Allocator, bus: *nm.Bus, iface: []const u8) void {
    const devs = defaultRouteDevices(a);
    if (devs.len == 0) {
        out(a, "the internet's path: this computer has no default route now; nothing to forward to\n", .{});
        return;
    }
    for (devs) |dev| {
        if (std.mem.eql(u8, dev, iface)) continue;
        // NetworkManager sets a device it manages as the shared connection comes up: a moment to see it done
        var waited: u32 = 0;
        while (waited < 5000 and forwards(a, dev) == false) : (waited += 250) sleepMs(250);
        const now = forwards(a, dev) orelse continue;
        if (now) {
            out(a, "the internet's path: {s} forwards\n", .{dev});
            continue;
        }
        switch (ownerOf(a, bus, dev)) {
            .network_manager => keep(a, "path", "LOCAL53", &.{ dev, iface }, "{\"severity\":\"degraded\"}"),
            .networkd => keep(a, "path", "LOCAL54", &.{ dev, iface }, "{\"severity\":\"degraded\"}"),
            .none => {
                if (!setForwarding(a, dev, "1\n")) {
                    keep(a, "path", "LOCAL55", &.{ dev, iface }, "{\"severity\":\"degraded\"}");
                    continue;
                }
                var rec: std.ArrayList(u8) = .empty;
                rec.appendSlice(a, readFile(a, PATH_RECORD, 16 << 10) orelse "") catch {};
                rec.print(a, "{s} {s}\n", .{ iface, dev }) catch {};
                _ = writeFileAtomic(a, PATH_RECORD, rec.items);
                out(a, "the internet's path: {s} carries this computer's internet and nothing manages it; it forwards while the hotspot on {s} is up, as NetworkManager makes a device it manages forward\n", .{ dev, iface });
            },
        }
    }
}

// The devices this hotspot made forward get the value they had, unless another hotspot still needs that device
fn pathRestore(a: Allocator, iface: []const u8) void {
    const rec = readFile(a, PATH_RECORD, 16 << 10) orelse return;
    var keep_lines: std.ArrayList(u8) = .empty;
    var mine: std.ArrayList([]const u8) = .empty;
    var others: std.ArrayList([]const u8) = .empty;
    var lines = std.mem.splitScalar(u8, rec, '\n');
    while (lines.next()) |line| {
        const sp = std.mem.indexOfScalar(u8, line, ' ') orelse continue;
        const who = line[0..sp];
        const dev = line[sp + 1 ..];
        if (!validIface(who) or !validIface(dev)) continue;
        if (std.mem.eql(u8, who, iface)) {
            mine.append(a, dev) catch {};
        } else {
            others.append(a, dev) catch {};
            keep_lines.print(a, "{s}\n", .{line}) catch {};
        }
    }
    for (mine.items) |dev| {
        const needed = for (others.items) |o| {
            if (std.mem.eql(u8, o, dev)) break true;
        } else false;
        if (needed) continue;
        if (setForwarding(a, dev, "0\n"))
            out(a, "the internet's path: {s} has its forwarding as before the hotspot on {s}\n", .{ dev, iface })
        else
            errOut(a, "sparky-stereo-hotspot: {s} could not get its forwarding back\n", .{dev});
    }
    if (mine.items.len == 0) return;
    if (keep_lines.items.len == 0) unlinkPath(a, PATH_RECORD) else _ = writeFileAtomic(a, PATH_RECORD, keep_lines.items);
}

// ---- after a restart of NetworkManager (continuation 6). NetworkManager takes every Wi-Fi device down when it quits
// ("Wi-Fi devices cannot be assumed and are always taken down", unmanaged_on_quit in nm-device-wifi.c) and tells its
// dispatcher's "down" then; its upgrade restarts it (the package's postinst). Measured in the guest: during a restart the
// dispatcher's "down" comes while NetworkManager.service is deactivating, inactive or already activating again; at a
// stop by a person or a program it is active and its process the same as when the hotspot came up.

fn cmdNmDown(a: Allocator, iface: []const u8, uuid: []const u8) u8 {
    if (!validIface(iface)) return 2;
    var bus = nm.Bus.open(a) catch return 1;
    defer bus.close();
    const state = bus.unitState("NetworkManager.service");
    const pid_now = bus.unitMainPid("NetworkManager.service");
    const pid_then = std.fmt.parseInt(u32, std.mem.trim(u8, readFile(a, nmPidPath(a, iface), 64) orelse "0", " \n"), 10) catch 0;
    // an unknown state or process never counts: a stop is never undone on a guess
    const going = (state.len > 0 and !std.mem.eql(u8, state, "active")) or (pid_then != 0 and pid_now != 0 and pid_now != pid_then);
    const ours = std.mem.eql(u8, uuid, uuidFor(a, iface) catch "");
    // an access point: this program's profile, or a hotspot whose life runs (the dispatcher starts one for every access
    // point); any other connection going down (a cable's, a VPN's) is none of this program's
    const life = bus.unitState(std.fmt.allocPrint(a, "sparky-stereo-hotspot@{s}.service", .{iface}) catch "");
    const was_ap = ours or std.mem.eql(u8, life, "active") or std.mem.eql(u8, life, "activating") or std.mem.eql(u8, life, "deactivating");
    if (!was_ap) return 1;
    // a sleep or a crash already marked this hotspot to come back (systemd-sleep's "pre", nm-stopped): its "down" may
    // reach the dispatcher only after the wake, or come from the new NetworkManager; the mark stands
    if (readFile(a, returnPath(a, iface), 4096)) |m| {
        const w = whyOf(m);
        if (w != .restart) {
            out(a, "the hotspot on {s} went down after it was marked to come back ({s})\n", .{ iface, @tagName(w) });
            return 0;
        }
    }
    const asleep = !going and sleeping(&bus, iface);
    if ((!going and !asleep) or uuid.len == 0) {
        // a stop (by the person, the network applet, the last device that asked, another program, networking switched
        // off, the computer shutting down): never undone
        unlinkPath(a, returnPath(a, iface));
        unlinkPath(a, apPath(a, iface));
        if (ours) forget(a, &bus, iface);
        return 1;
    }
    const why = if (going) "restart" else "sleep";
    const ok = writeFileAtomic(a, returnPath(a, iface), std.fmt.allocPrint(a, "uuid={s}\nours={s}\nwhy={s}\n", .{ uuid, if (ours) "yes" else "no", why }) catch "");
    if (going)
        out(a, "NetworkManager is going away ({s}) with the hotspot on {s} up: it comes back once NetworkManager is there again\n", .{ state, iface })
    else
        out(a, "the computer is going to sleep with the hotspot on {s} up: it comes back when the computer wakes\n", .{iface});
    return if (ok) 0 else 1;
}

// NetworkManager took an access point down because the computer is going to sleep (logind's PrepareForSleep, which
// NetworkManager follows: do_sleep_wake() in nm-manager.c), not because a person stopped it or switched networking
// off. Measured in the guest (NetworkManager 1.58.1): the dispatcher's "down" comes before the computer sleeps, with
// logind's PreparingForSleep true, NetworkManager's State asleep (10) and the device unmanaged with reason 73
// (UNMANAGED_MANAGER_DISABLED, "networking is disabled or the system is suspended"); State and that reason read the
// same when a person switches networking off, while NetworkManager's NetworkingEnabled stays true only for a sleep. A
// shutdown is a stop (logind's PreparingForShutdown). An unknown answer never counts as sleep: a stop is never undone
// on a guess
fn sleeping(bus: *nm.Bus, iface: []const u8) bool {
    _ = iface;
    if (bus.logindPreparing("PreparingForShutdown") orelse true) return false;
    if (bus.logindPreparing("PreparingForSleep") orelse false) return true;
    return bus.managerState() == NM_ASLEEP and bus.networkingEnabled();
}

const SETTINGS_DIR = "/var/lib/sparky-stereo-hotspot";
const SETTINGS_FILE = SETTINGS_DIR ++ "/settings";

// The person's switches, in the hotspot's settings beside its name, password and channel; each on unless the person
// set it off. return: a hotspot comes back after NetworkManager restarts (an update, or a crash systemd restarts it
// from); wake: a hotspot comes back after the computer wakes from sleep
fn settingOn(a: Allocator, key: []const u8) bool {
    const text = readFile(a, SETTINGS_FILE, 4096) orelse return true;
    const v = field(text, key) orelse return true;
    return !std.mem.eql(u8, std.mem.trim(u8, v, " "), "off");
}

fn returnOn(a: Allocator) bool {
    return settingOn(a, "return");
}

fn wakeOn(a: Allocator) bool {
    return settingOn(a, "wake");
}

fn onOff(on: bool) []const u8 {
    return if (on) "on" else "off";
}

fn cmdSettings(a: Allocator) u8 {
    out(a, "return={s}\nwake={s}\n", .{ onOff(returnOn(a)), onOff(wakeOn(a)) });
    return 0;
}

// set-return on|off, set-wake on|off: the one switch changes, the other is written as it was
fn cmdSet(a: Allocator, key: []const u8, value: []const u8) u8 {
    if (!std.mem.eql(u8, value, "on") and !std.mem.eql(u8, value, "off")) return usage(a);
    const ret = if (std.mem.eql(u8, key, "return")) value else onOff(returnOn(a));
    const wake = if (std.mem.eql(u8, key, "wake")) value else onOff(wakeOn(a));
    _ = sys.mkdir(SETTINGS_DIR, 0o755);
    const tmp = SETTINGS_FILE ++ ".new";
    const fd = sys.open(tmp, sys.O_WRONLY | sys.O_CREAT | sys.O_TRUNC | sys.O_CLOEXEC | sys.O_NOFOLLOW, @as(c_uint, 0o644));
    if (fd < 0) {
        errOut(a, "sparky-stereo-hotspot: the setting could not be written in {s}\n", .{SETTINGS_DIR});
        return 1;
    }
    writeAll(fd, std.fmt.allocPrint(a, "return={s}\nwake={s}\n", .{ ret, wake }) catch "");
    _ = sys.fsync(fd);
    _ = sys.close(fd);
    if (sys.rename(tmp, SETTINGS_FILE) != 0) return 1;
    out(a, "{s}={s}\n", .{ key, value });
    return 0;
}

// What took the hotspot down without anyone's stop, and how each is said: a restart of NetworkManager (its update),
// the computer's sleep, a crash of NetworkManager that systemd restarted it from. Each has its sentences (back, cannot
// come back because NetworkManager has no settings for it, could not come back, stays off as its switch says) and its
// switch in the hotspot's settings: the wake has its own, a crash is a restart of NetworkManager and has that one
const Why = enum { restart, sleep, crash };
const Words = struct { back: [*:0]const u8, gone: [*:0]const u8, failed: [*:0]const u8, off: [*:0]const u8, on: bool };

fn wordsFor(a: Allocator, why: Why) Words {
    return switch (why) {
        .restart => .{ .back = "LOCAL48", .gone = "LOCAL49", .failed = "LOCAL50", .off = "LOCAL52", .on = returnOn(a) },
        .sleep => .{ .back = "LOCAL56", .gone = "LOCAL57", .failed = "LOCAL58", .off = "LOCAL59", .on = wakeOn(a) },
        .crash => .{ .back = "LOCAL60", .gone = "LOCAL61", .failed = "LOCAL62", .off = "LOCAL63", .on = returnOn(a) },
    };
}

fn whyOf(text: []const u8) Why {
    const v = field(text, "why") orelse return .restart;
    if (std.mem.eql(u8, v, "sleep")) return .sleep;
    if (std.mem.eql(u8, v, "crash")) return .crash;
    return .restart;
}

// The hotspot comes back after NetworkManager restarted, the computer woke, or NetworkManager was restarted after a
// crash, with the same choice: the person's channel, or Automatic measured again (within the channels the asking
// devices named); its life and Docker's rules come with it through the dispatcher. Said in one sentence; where it
// cannot, the person is told at once what happened and the one thing to do, kept until a hotspot is up again.
fn cmdReturn(a: Allocator, iface: []const u8) u8 {
    if (!validIface(iface)) return 2;
    const mark = readFile(a, returnPath(a, iface), 4096) orelse {
        out(a, "no hotspot on {s} was up when NetworkManager went away: nothing to bring back\n", .{iface});
        return 0;
    };
    defer unlinkPath(a, returnPath(a, iface));
    const uuid = field(mark, "uuid") orelse "";
    const ours = std.mem.eql(u8, field(mark, "ours") orelse "", "yes");
    const why = whyOf(mark);
    var bus = nm.Bus.open(a) catch return 1;
    defer bus.close();
    // NetworkManager answering again: said after a minute (it has not started again), then waited for
    var waited: u32 = 0;
    var told_gone = false;
    while (!bus.nmAnswers()) : (waited += 1000) {
        if (waited >= 60_000 and !told_gone) {
            keep(a, "not-back", "LOCAL51", &.{iface}, "{\"severity\":\"failed\"}");
            told_gone = true;
        }
        sleepMs(1000);
    }
    if (told_gone) clear("not-back");
    if (why == .sleep) {
        // the computer awake (logind's PrepareForSleep(false)) and NetworkManager awake: while the computer sleeps this
        // process sleeps with it, and the time asleep is not counted
        while (bus.logindPreparing("PreparingForSleep") orelse false) sleepMs(500);
        waited = 0;
        while (waited < 60_000 and bus.managerState() == NM_ASLEEP) : (waited += 500) sleepMs(500);
    }
    const w = wordsFor(a, why);
    if (why == .sleep and bus.managerState() == NM_ASLEEP) {
        // the computer is awake and NetworkManager still is not: its networking is switched off
        keep(a, "not-back", w.failed, &.{}, notBackDetails());
        if (ours) forget(a, &bus, iface);
        return 0;
    }
    // the card, back in NetworkManager's hands
    var dev: []const u8 = "";
    waited = 0;
    while (waited < 30_000) : (waited += 500) {
        dev = bus.deviceByIface(iface) catch "";
        if (dev.len > 0 and (bus.getU32(dev, nm.DEVICE, "State") catch 0) >= 30) break;
        sleepMs(500);
    }
    if (dev.len == 0) {
        keep(a, "not-back", w.failed, &.{}, moreDetails(a, "LOCAL15", &.{}));
        return 0;
    }
    if (!w.on) {
        // the person's setting: it stays off, and the profile goes as at a stop (its password with it)
        if (ours) forget(a, &bus, iface);
        keep(a, "stays-off", w.off, &.{}, "{\"severity\":\"notice\",\"actions\":[{\"id\":\"settings\",\"label\":[\"LOCAL27\"],\"command\":[\"systemsettings\",\"kcm_networkmanagement\"]}]}");
        return 0;
    }
    const conn = bus.profileByUuid(uuid) orelse {
        keep(a, "not-back", w.gone, &.{}, notBackDetails());
        return 0;
    };
    if (ours) {
        const facts = bus.profileFacts(conn) catch {
            keep(a, "not-back", w.gone, &.{}, notBackDetails());
            return 0;
        };
        const st = readFile(a, statePath(a, iface), 4096) orelse "";
        var req = Request{ .ssid = facts.ssid, .keep_secret = facts.secured, .allowed = if (field(st, "allowed")) |v| parseChannels(a, v) else null };
        if (std.mem.eql(u8, field(st, "kind") orelse "", "person")) req.channel = std.fmt.parseInt(u32, field(st, "channel") orelse "0", 10) catch 0;
        req.same_card = bus.uplinkUses(dev);
        const r = startOnce(a, &bus, iface, dev, req, &.{}, false) orelse {
            // the start said why; that sentence goes with the person's notice, then the profile is forgotten
            keep(a, "not-back", w.failed, &.{}, moreDetails(a, last_key, last_args));
            forget(a, &bus, iface);
            return 0;
        };
        clear("no-compatible");
        keep(a, "back", w.back, &.{num(a, r.channel)}, "{\"severity\":\"notice\"}");
        return 0;
    }
    // another program's profile, still held by NetworkManager: NetworkManager may bring it up by itself (autoconnect);
    // otherwise it is brought up as it is (its own channel is that program's choice)
    var ac: ?[]const u8 = null;
    waited = 0;
    while (waited < 10_000) : (waited += 500) {
        ac = bus.activeByUuid(uuid);
        if (ac != null) break;
        sleepMs(500);
    }
    if (ac == null) ac = bus.activateProfile(conn, dev) catch {
        keep(a, "not-back", w.failed, &.{}, moreDetails(a, "LOCAL14", &.{bus.last_error}));
        return 0;
    };
    waited = 0;
    while (waited < 45_000 and bus.activeState(ac.?) != nm.STATE_ACTIVATED) : (waited += 250) sleepMs(250);
    if (bus.activeState(ac.?) != nm.STATE_ACTIVATED) {
        const r = bus.deviceStateAndReason(dev);
        keep(a, "not-back", w.failed, &.{}, moreDetails(a, "LOCAL14", &.{std.fmt.allocPrint(a, "NetworkManager's reason {d} ({s})", .{ r.reason, reasonName(r.reason) }) catch ""}));
        return 0;
    }
    var channel: u32 = 0;
    served: {
        const ifz = a.dupeZ(u8, iface) catch break :served;
        var link = nl.Nl.open(a) catch break :served;
        defer link.close();
        const info = nl.ifaceInfo(&link, a, sys.if_nametoindex(ifz.ptr)) catch break :served;
        channel = rule.channelOf(info.freq);
    }
    keep(a, "back", w.back, &.{num(a, channel)}, "{\"severity\":\"notice\"}");
    return 0;
}

const NM_ASLEEP: u32 = 10;

// systemd-sleep's "pre" (the package's hook in /usr/lib/systemd/system-sleep), the last moment before the kernel sleeps.
// NetworkManager takes the hotspot down at logind's PrepareForSleep, but its dispatcher may get to that "down" only
// after the wake (measured in the guest: the kernel froze about 60 ms after the request, and the "down" then ran after
// the wake, when nothing tells a sleep from a stop any more). So each hotspot whose life still runs, or whose card
// still serves it, is marked here to come back (why=sleep); nm-down keeps that mark whenever its "down" arrives
fn cmdSleepPre(a: Allocator) u8 {
    var bus = nm.Bus.open(a) catch return 1;
    defer bus.close();
    const list = sys.if_nameindex() orelse return 0;
    defer sys.if_freenameindex(list);
    var i: usize = 0;
    while (list[i].if_index != 0) : (i += 1) {
        const name = std.mem.span(list[i].if_name orelse continue);
        if (!validIface(name)) continue;
        const rec = readFile(a, apPath(a, name), 4096) orelse continue;
        const uuid = field(rec, "uuid") orelse continue;
        if (readFile(a, returnPath(a, name), 4096) != null) continue;
        const life = bus.unitState(std.fmt.allocPrint(a, "sparky-stereo-hotspot@{s}.service", .{name}) catch continue);
        if (!std.mem.eql(u8, life, "active") and !std.mem.eql(u8, life, "activating") and cmdIsAp(a, name) != 0) continue;
        const ours = std.mem.eql(u8, uuid, uuidFor(a, name) catch "");
        if (writeFileAtomic(a, returnPath(a, name), std.fmt.allocPrint(a, "uuid={s}\nours={s}\nwhy=sleep\n", .{ uuid, if (ours) "yes" else "no" }) catch ""))
            out(a, "the computer goes to sleep with the hotspot on {s} up: it comes back when the computer wakes\n", .{name});
    }
    return 0;
}

// systemd-sleep's "post", right after the wake: each hotspot marked at the sleep comes back
// (sparky-stereo-hotspot-return@IF.service, which waits until NetworkManager is awake); one NetworkManager still has
// active (a card that kept it through the sleep) needs nothing, and its mark goes
fn cmdSleepPost(a: Allocator) u8 {
    var bus = nm.Bus.open(a) catch return 1;
    defer bus.close();
    const list = sys.if_nameindex() orelse return 0;
    defer sys.if_freenameindex(list);
    var i: usize = 0;
    while (list[i].if_index != 0) : (i += 1) {
        const name = std.mem.span(list[i].if_name orelse continue);
        if (!validIface(name)) continue;
        const mark = readFile(a, returnPath(a, name), 4096) orelse continue;
        if (whyOf(mark) != .sleep) continue;
        if (bus.activeByUuid(field(mark, "uuid") orelse "")) |ac| {
            if (bus.activeState(ac) == nm.STATE_ACTIVATED and cmdIsAp(a, name) == 0) {
                unlinkPath(a, returnPath(a, name));
                out(a, "the hotspot on {s} stayed up through the sleep\n", .{name});
                continue;
            }
        }
        const unit = std.fmt.allocPrint(a, "sparky-stereo-hotspot-return@{s}.service", .{name}) catch continue;
        if (!bus.unitJob("StartUnit", unit)) errOut(a, "sparky-stereo-hotspot: systemd did not start {s}: {s}\n", .{ unit, bus.last_error });
    }
    return 0;
}

// NetworkManager's ExecStopPost (the package's drop-in for NetworkManager.service): when NetworkManager stopped without
// a clean quit (killed, a crash: systemd's SERVICE_RESULT is not "success", and Restart=on-failure starts it again), no
// dispatcher "down" came for a hotspot that was up. For each card whose hotspot's life still runs or that still
// serves an access point, with no return already marked: the hotspot comes back once NetworkManager is there again,
// as after a restart, and its life ends now (Docker's rules go with it and come back with the hotspot)
fn cmdNmStopped(a: Allocator) u8 {
    const result = if (sys.getenv("SERVICE_RESULT")) |r| std.mem.span(r) else "";
    if (result.len == 0 or std.mem.eql(u8, result, "success")) return 0;
    var bus = nm.Bus.open(a) catch return 1;
    defer bus.close();
    const list = sys.if_nameindex() orelse return 0;
    defer sys.if_freenameindex(list);
    var i: usize = 0;
    while (list[i].if_index != 0) : (i += 1) {
        const name = std.mem.span(list[i].if_name orelse continue);
        if (!validIface(name)) continue;
        const rec = readFile(a, apPath(a, name), 4096) orelse continue;
        const uuid = field(rec, "uuid") orelse continue;
        const ret_state = bus.unitState(std.fmt.allocPrint(a, "sparky-stereo-hotspot-return@{s}.service", .{name}) catch continue);
        // a return already running handles it (it waits for NetworkManager); a mark nothing handles is replaced
        if (std.mem.eql(u8, ret_state, "active") or std.mem.eql(u8, ret_state, "activating")) continue;
        const life_unit = std.fmt.allocPrint(a, "sparky-stereo-hotspot@{s}.service", .{name}) catch continue;
        const life = bus.unitState(life_unit);
        if (!std.mem.eql(u8, life, "active") and !std.mem.eql(u8, life, "activating") and cmdIsAp(a, name) != 0) continue;
        const ours = std.mem.eql(u8, uuid, uuidFor(a, name) catch "");
        if (!writeFileAtomic(a, returnPath(a, name), std.fmt.allocPrint(a, "uuid={s}\nours={s}\nwhy=crash\n", .{ uuid, if (ours) "yes" else "no" }) catch "")) continue;
        out(a, "NetworkManager stopped ({s}, {s} {s}) with the hotspot on {s} up: it comes back once NetworkManager is there again\n", .{ result, if (sys.getenv("EXIT_CODE")) |c| std.mem.span(c) else "", if (sys.getenv("EXIT_STATUS")) |c| std.mem.span(c) else "", name });
        const ret_unit = std.fmt.allocPrint(a, "sparky-stereo-hotspot-return@{s}.service", .{name}) catch continue;
        if (!bus.unitJob("StartUnit", ret_unit)) errOut(a, "sparky-stereo-hotspot: systemd did not start {s}: {s}\n", .{ ret_unit, bus.last_error });
        if (!bus.unitJob("StopUnit", life_unit)) errOut(a, "sparky-stereo-hotspot: systemd did not stop {s}: {s}\n", .{ life_unit, bus.last_error });
    }
    return 0;
}

// A kept sentence's details: failed, the network settings as the place to act, and the reason that comes with it (a
// further sentence of this package, rendered in the reader's language by the problems engine)
fn moreDetails(a: Allocator, key: []const u8, args: []const []const u8) []const u8 {
    var b: std.ArrayList(u8) = .empty;
    b.appendSlice(a, "{\"severity\":\"failed\",\"actions\":[{\"id\":\"settings\",\"label\":[\"LOCAL27\"],\"command\":[\"systemsettings\",\"kcm_networkmanagement\"]}]") catch return "";
    if (key.len > 0) {
        b.appendSlice(a, ",\"more\":[[") catch return "";
        jsonString(a, &b, key);
        for (args) |x| {
            b.append(a, ',') catch return "";
            jsonString(a, &b, x);
        }
        b.appendSlice(a, "]]") catch return "";
    }
    b.append(a, '}') catch return "";
    return b.items;
}

// A JSON string (RFC 8259, section 7): quotes, backslashes and control characters escaped
fn jsonString(a: Allocator, b: *std.ArrayList(u8), s: []const u8) void {
    b.append(a, '"') catch return;
    for (s) |c| {
        switch (c) {
            '"' => b.appendSlice(a, "\\\"") catch return,
            '\\' => b.appendSlice(a, "\\\\") catch return,
            0...0x1f => b.print(a, "\\u{x:0>4}", .{c}) catch return,
            else => b.append(a, c) catch return,
        }
    }
    b.append(a, '"') catch return;
}

fn notBackDetails() []const u8 {
    return "{\"severity\":\"failed\",\"actions\":[{\"id\":\"settings\",\"label\":[\"LOCAL27\"],\"command\":[\"systemsettings\",\"kcm_networkmanagement\"]}]}";
}

fn noJoinDetails(a: Allocator) []const u8 {
    _ = a;
    return "{\"severity\":\"failed\",\"actions\":[{\"id\":\"settings\",\"label\":[\"LOCAL27\"],\"command\":[\"systemsettings\",\"kcm_networkmanagement\"]}]}";
}

// Stops the hotspot and starts it again on the next measured channel; null when no channel is left (then it is started
// again on the first one, so the person's hotspot stays up, and the caller says that no device could join)
fn move(a: Allocator, bus: *nm.Bus, iface: []const u8, dev: []const u8, tried: *std.ArrayList(u32), tried_free: *bool) ?u32 {
    const ac = bus.activeByUuid(uuidFor(a, iface) catch "") orelse {
        errOut(a, "sparky-stereo-hotspot: no move: NetworkManager has no active hotspot of this program on {s}\n", .{iface});
        return null;
    };
    // the profile's name and whether it is secured; its password stays in NetworkManager, unread (0.1.4 read it back
    // for the time of the move)
    const facts = facts: {
        const conn = bus.getPath(ac, "org.freedesktop.NetworkManager.Connection.Active", "Connection") catch break :facts null;
        break :facts bus.profileFacts(conn) catch null;
    } orelse {
        errOut(a, "sparky-stereo-hotspot: no move: NetworkManager did not give the hotspot's settings: {s}\n", .{bus.last_error});
        return null;
    };
    const marker = markerPath(a, iface);
    _ = writeFileAtomic(a, marker, "moving\n");
    defer _ = sys.unlink(marker.ptr);
    bus.deactivate(ac) catch {
        errOut(a, "sparky-stereo-hotspot: no move: NetworkManager did not stop the hotspot: {s}\n", .{bus.last_error});
        return null;
    };
    var waited: u32 = 0;
    while (waited < 15_000) : (waited += 250) {
        const st = bus.getU32(dev, "org.freedesktop.NetworkManager.Device", "State") catch 0;
        if (st == 30) break;
        sleepMs(250);
    }
    const st = readFile(a, statePath(a, iface), 4096) orelse "";
    const req = Request{ .ssid = facts.ssid, .keep_secret = facts.secured, .allowed = if (field(st, "allowed")) |v| parseChannels(a, v) else null };
    // a channel whose start fails is passed over (said), and the next measured one is tried
    var attempts: usize = 0;
    while (attempts < 16) : (attempts += 1) {
        last_failed_channel = 0;
        if (startOnce(a, bus, iface, dev, req, tried.items, true)) |r| {
            tried.append(a, r.channel) catch {};
            if (r.kind == .free) tried_free.* = true;
            return r.channel;
        }
        if (last_failed_channel == 0) break; // no channel left, or the channels could not be measured
        tried.append(a, last_failed_channel) catch break;
    }
    // nothing left: back on the first channel of this session
    _ = startOnce(a, bus, iface, dev, .{ .ssid = facts.ssid, .keep_secret = facts.secured, .channel = tried.items[0] }, &.{}, true);
    return null;
}

// NetworkManager's dispatcher, an access point up: exit 0 when IF serves one, after recording its profile's UUID and
// NetworkManager's main process (no secret) at this activation: the life writes them when it starts, but a life can
// outlive an activation (systemd merges a stop and a start), and nm-stopped and nm-down read them
fn cmdNmUp(a: Allocator, iface: []const u8, uuid: []const u8) u8 {
    if (cmdIsAp(a, iface) != 0) return 1;
    var bus = nm.Bus.open(a) catch return 0;
    defer bus.close();
    const pid = bus.unitMainPid("NetworkManager.service");
    if (pid != 0) _ = writeFileAtomic(a, nmPidPath(a, iface), std.fmt.allocPrint(a, "{d}\n", .{pid}) catch "");
    if (uuid.len > 0 and std.mem.indexOfScalar(u8, uuid, '\n') == null)
        _ = writeFileAtomic(a, apPath(a, iface), std.fmt.allocPrint(a, "uuid={s}\n", .{uuid}) catch "");
    return 0;
}

fn cmdIsAp(a: Allocator, iface: []const u8) u8 {
    if (!validIface(iface)) return 2;
    const ifz = a.dupeZ(u8, iface) catch return 2;
    const idx = sys.if_nametoindex(ifz.ptr);
    if (idx == 0) return 1;
    var link = nl.Nl.open(a) catch return 1;
    defer link.close();
    const info = nl.ifaceInfo(&link, a, idx) catch return 1;
    return if (info.iftype == nl.IFTYPE_AP) 0 else 1;
}

// ---- the cable (row 1016): when no Wi-Fi works for both, a device's USB network carries the link. Daniel, 2026-12-01:
// "no compatible wifi, please connect usb cable"; continuation 3: the cable is a working path, the last one, and the
// sentence names it only when it will work. Android's USB tethering is RNDIS or NCM (rndis_host, cdc_ncm; cdc_ether
// and cdc_eem for older gadgets), an iPhone's Personal Hotspot over USB is ipheth. The device is the router there:
// this computer takes an address from it, never its default route (it keeps its own internet) and marks it metered.

const TETHER_DRIVERS = [_][]const u8{ "rndis_host", "cdc_ncm", "cdc_ether", "cdc_eem", "ipheth" };
const DEVICE_TYPE_ETHERNET: u32 = 1;
const CABLE_WAIT_S: u32 = 300;

fn tetherDriver(name: []const u8) bool {
    for (TETHER_DRIVERS) |d| if (std.mem.eql(u8, d, name)) return true;
    return false;
}

// One of the drivers is loaded, built in, or installed for the running kernel
fn cableDrivers(a: Allocator) bool {
    for (TETHER_DRIVERS) |d| {
        const m = std.fmt.allocPrintSentinel(a, "/sys/module/{s}", .{d}, 0) catch continue;
        if (sys.access(m.ptr, 0) == 0) return true;
    }
    const rel = std.mem.trim(u8, readFile(a, "/proc/sys/kernel/osrelease", 256) orelse return false, " \n");
    for ([_][]const u8{ "modules.builtin", "modules.dep" }) |list| {
        const path = std.fmt.allocPrint(a, "/lib/modules/{s}/{s}", .{ rel, list }) catch continue;
        const text = readFile(a, path, 16 << 20) orelse continue;
        for (TETHER_DRIVERS) |d| {
            const needle = std.fmt.allocPrint(a, "/{s}.ko", .{d}) catch continue;
            if (std.mem.indexOf(u8, text, needle) != null) return true;
        }
    }
    return false;
}

// null when the cable can carry the link here, else the sentence that says why not
fn cableRefusal(a: Allocator) ?[*:0]const u8 {
    var bus = nm.Bus.open(a) catch return "LOCAL40";
    defer bus.close();
    _ = bus.getU32("/org/freedesktop/NetworkManager", nm.NM, "State") catch return "LOCAL40";
    if (!cableDrivers(a)) return "LOCAL39";
    return null;
}

// After "no compatible Wi-Fi": the cable, said only when it will work, else why it cannot
fn sayCable(a: Allocator) void {
    if (cableRefusal(a)) |why| {
        say(a, why, &.{});
        out(a, "cable=impossible\n", .{});
    } else {
        say(a, "LOCAL38", &.{});
        out(a, "cable=possible\n", .{});
    }
}

const Candidate = struct { dev: []const u8, iface: []const u8 };

// A device's USB network that NetworkManager lists. One that carries this computer's internet (a dock's, a cable to a
// router) is never taken, unless it appeared after the cable was asked for, or it announced itself as a metered link:
// DHCP option 43 "ANDROID_METERED", Android's convention, which NetworkManager reads as metered (nm-dhcp-utils.c;
// Device.Metered) and sends from its own shared mode (nm-dnsmasq-manager.c, citing
// https://www.lorier.net/docs/android-metered.html)
const METERED_YES: u32 = 1;
const METERED_GUESS_YES: u32 = 3;

var cable_skipped: []const u8 = "";

fn cableCandidate(a: Allocator, bus: *nm.Bus, wanted: []const u8, before: []const []const u8) ?Candidate {
    const devs = bus.devices() catch return null;
    for (devs) |d| {
        if ((bus.getU32(d, nm.DEVICE, "DeviceType") catch 0) != DEVICE_TYPE_ETHERNET) continue;
        const drv = bus.getString(nm.NM, d, nm.DEVICE, "Driver") catch continue;
        if (!tetherDriver(drv)) continue;
        const iface = bus.getString(nm.NM, d, nm.DEVICE, "Interface") catch continue;
        if (wanted.len > 0 and !std.mem.eql(u8, iface, wanted)) continue;
        if (!validIface(iface)) continue;
        const new = for (before) |b| {
            if (std.mem.eql(u8, b, d)) break false;
        } else true;
        if (!new and bus.uplinkUses(d)) {
            const metered = bus.getU32(d, nm.DEVICE, "Metered") catch 0;
            if (metered != METERED_YES and metered != METERED_GUESS_YES) {
                if (cable_skipped.len == 0) {
                    cable_skipped = iface;
                    say(a, "LOCAL47", &.{iface});
                }
                continue;
            }
        }
        return .{ .dev = a.dupe(u8, d) catch continue, .iface = iface };
    }
    return null;
}

fn cableUuid(a: Allocator, iface: []const u8) []const u8 {
    const u = uuidFor(a, std.fmt.allocPrint(a, "cable/{s}", .{iface}) catch iface) catch return "";
    return u;
}

fn cmdCable(a: Allocator, wanted: []const u8, check_only: bool) u8 {
    if (cableRefusal(a)) |why| {
        say(a, why, &.{});
        out(a, "cable=impossible\n", .{});
        return 4;
    }
    if (check_only) {
        say(a, "LOCAL38", &.{});
        out(a, "cable=possible\n", .{});
        return 0;
    }
    var bus = nm.Bus.open(a) catch return 1;
    defer bus.close();
    const deadline = nowMs(sys.CLOCK_MONOTONIC) + @as(i64, CABLE_WAIT_S) * 1000;
    const before = bus.devices() catch &.{};
    const c = while (true) {
        if (cableCandidate(a, &bus, wanted, before)) |found| break found;
        if (nowMs(sys.CLOCK_MONOTONIC) >= deadline) {
            say(a, "LOCAL42", &.{num(a, CABLE_WAIT_S / 60)});
            out(a, "cable=absent\n", .{});
            return 5;
        }
        sleepMs(1000);
    };
    out(a, "iface={s}\n", .{c.iface});
    if (!(bus.getBool(c.dev, nm.DEVICE, "Managed") catch true)) {
        say(a, "LOCAL44", &.{c.iface});
        out(a, "cable=unmanaged\n", .{});
        return 1;
    }
    const uuid = cableUuid(a, c.iface);
    var ac: []const u8 = "";
    if (bus.activeByUuid(uuid)) |up| {
        ac = up;
    } else {
        ac = bus.startCable(c.dev, c.iface, uuid) catch {
            say(a, "LOCAL45", &.{ c.iface, bus.last_error });
            out(a, "cable=failed\n", .{});
            return 1;
        };
    }
    var waited: u32 = 0;
    while (waited < 45_000 and bus.activeState(ac) != nm.STATE_ACTIVATED) : (waited += 250) sleepMs(250);
    if (bus.activeState(ac) != nm.STATE_ACTIVATED) {
        const why = bus.deviceStateAndReason(c.dev);
        say(a, "LOCAL45", &.{ c.iface, std.fmt.allocPrint(a, "{d} ({s})", .{ why.reason, reasonName(why.reason) }) catch "?" });
        out(a, "cable=failed\n", .{});
        return 1;
    }
    // activated can mean IPv6 alone (IPv4 may fail by default): the address from the device comes first
    waited = 0;
    while (waited < 30_000 and bus.addressOf(c.dev).len == 0) : (waited += 250) sleepMs(250);
    if (bus.addressOf(c.dev).len == 0) {
        say(a, "LOCAL46", &.{c.iface});
        out(a, "cable=failed\n", .{});
        return 1;
    }
    const gw = bus.gatewayOf(c.dev);
    if (personsFirewall(a, &bus)) |name| keep(a, "cable-firewall", "LOCAL43", &.{ name, c.iface }, "{\"severity\":\"notice\"}");
    clear("no-compatible");
    out(a, "cable=up\ngateway={s}\naddress={s}\n", .{ gw, bus.addressOf(c.dev) });
    say(a, "LOCAL41", &.{ c.iface, if (gw.len > 0) gw else "?" });
    return 0;
}

fn usage(a: Allocator) u8 {
    errOut(a, "usage: sparky-stereo-hotspot start|stop|choose|status|channels [--iface IF] | cable [check] [--iface IF] | life IF | firewall up|down IF | is-ap IF | nm-up IF [UUID] | nm-down IF [UUID] | forget IF | return IF | nm-stopped | sleep-pre | sleep-post | settings | set-return on|off | set-wake on|off\n", .{});
    return 2;
}

fn runMain(a: Allocator, argv: []const []const u8) u8 {
    if (argv.len < 1) return usage(a);
    const verb = argv[0];
    var iface: []const u8 = "";
    if (argv.len >= 3 and std.mem.eql(u8, argv[1], "--iface")) iface = argv[2];
    if (iface.len > 0 and !validIface(iface)) return usage(a);
    if (restricted_entry) {
        // pkexec's entry: only start, stop and cable, with --iface at most, and the person's switches (set-return on|off,
        // set-wake on|off)
        // (the polkit action org.sparkylinux.sparkystereo.hotspot.start)
        if (argv.len == 2 and std.mem.eql(u8, verb, "set-return")) return cmdSet(a, "return", argv[1]);
        if (argv.len == 2 and std.mem.eql(u8, verb, "set-wake")) return cmdSet(a, "wake", argv[1]);
        if (!(argv.len == 1 or (argv.len == 3 and iface.len > 0))) return usage(a);
        if (std.mem.eql(u8, verb, "start")) return cmdStart(a, iface);
        if (std.mem.eql(u8, verb, "stop")) return cmdStop(a, iface);
        if (std.mem.eql(u8, verb, "cable")) return cmdCable(a, iface, false);
        return usage(a);
    }
    if (std.mem.eql(u8, verb, "start")) return cmdStart(a, iface);
    if (std.mem.eql(u8, verb, "stop")) return cmdStop(a, iface);
    if (std.mem.eql(u8, verb, "choose")) return cmdChoose(a, iface);
    if (std.mem.eql(u8, verb, "status")) return cmdStatus(a, iface);
    if (std.mem.eql(u8, verb, "channels")) return cmdChannels(a, iface);
    if (std.mem.eql(u8, verb, "cable")) {
        if (argv.len >= 2 and std.mem.eql(u8, argv[1], "check")) return cmdCable(a, if (argv.len >= 4 and std.mem.eql(u8, argv[2], "--iface")) argv[3] else "", true);
        return cmdCable(a, iface, false);
    }
    if (std.mem.eql(u8, verb, "life") and argv.len == 2) return cmdLife(a, argv[1]);
    if (std.mem.eql(u8, verb, "is-ap") and argv.len == 2) return cmdIsAp(a, argv[1]);
    if (std.mem.eql(u8, verb, "nm-up") and (argv.len == 2 or argv.len == 3)) return cmdNmUp(a, argv[1], if (argv.len == 3) argv[2] else "");
    if (std.mem.eql(u8, verb, "nm-down") and (argv.len == 2 or argv.len == 3)) return cmdNmDown(a, argv[1], if (argv.len == 3) argv[2] else "");
    if (std.mem.eql(u8, verb, "forget") and argv.len == 2) return cmdForget(a, argv[1]);
    if (std.mem.eql(u8, verb, "return") and argv.len == 2) return cmdReturn(a, argv[1]);
    if (std.mem.eql(u8, verb, "settings") and argv.len == 1) return cmdSettings(a);
    if (std.mem.eql(u8, verb, "set-return") and argv.len == 2) return cmdSet(a, "return", argv[1]);
    if (std.mem.eql(u8, verb, "set-wake") and argv.len == 2) return cmdSet(a, "wake", argv[1]);
    if (std.mem.eql(u8, verb, "nm-stopped") and argv.len == 1) return cmdNmStopped(a);
    if (std.mem.eql(u8, verb, "sleep-pre") and argv.len == 1) return cmdSleepPre(a);
    if (std.mem.eql(u8, verb, "sleep-post") and argv.len == 1) return cmdSleepPost(a);
    if (std.mem.eql(u8, verb, "firewall") and argv.len == 3 and validIface(argv[2])) {
        if (std.mem.eql(u8, argv[1], "up")) return if (firewallUp(a, argv[2])) 0 else 1;
        if (std.mem.eql(u8, argv[1], "down")) {
            firewallDown(a, argv[2]);
            pathRestore(a, argv[2]);
            return 0;
        }
    }
    return usage(a);
}

pub export fn main(argc: c_int, argv: [*][*:0]u8) callconv(.c) c_int {
    _ = sys.signal(sys.SIGPIPE, @ptrFromInt(1)); // SIG_IGN: a closed reader is told by write's error, not a signal
    var arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var args = a.alloc([]const u8, @intCast(@max(argc - 1, 0))) catch return 1;
    var i: usize = 1;
    while (i < @as(usize, @intCast(argc))) : (i += 1) args[i - 1] = std.mem.span(argv[i]);
    return runMain(a, args);
}

test {
    _ = rule;
}
