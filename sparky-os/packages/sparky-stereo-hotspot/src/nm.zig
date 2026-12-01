// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later
//
// NetworkManager over D-Bus (sd-bus): NetworkManager owns the card, so the hotspot asks it to scan, reads what it
// heard, and asks it to start and stop the access point. Interfaces and types are those of NetworkManager 1.58.1's
// introspection files (org.freedesktop.NetworkManager*.xml); a setting's D-Bus form is nm-settings-dbus(5).

const std = @import("std");
const sys = @import("sys.zig");
const rule = @import("rule.zig");
const Allocator = std.mem.Allocator;

pub const NM = "org.freedesktop.NetworkManager";
const NM_PATH = "/org/freedesktop/NetworkManager";
const DEV = "org.freedesktop.NetworkManager.Device";
const WIFI = "org.freedesktop.NetworkManager.Device.Wireless";
const AP = "org.freedesktop.NetworkManager.AccessPoint";
const ACTIVE = "org.freedesktop.NetworkManager.Connection.Active";
pub const DEVICE = DEV;
const SETTINGS_CONN = "org.freedesktop.NetworkManager.Settings.Connection";
const SETTINGS = "org.freedesktop.NetworkManager.Settings";
const SETTINGS_PATH = "/org/freedesktop/NetworkManager/Settings";
const PROPS = "org.freedesktop.DBus.Properties";
pub const CAP_AP: u32 = 0x40;
pub const CAP_5GHZ: u32 = 0x400;
pub const STATE_ACTIVATED: u32 = 2;
pub const STATE_DEACTIVATED: u32 = 4;

pub const Error = error{ Bus, OutOfMemory };

pub const Bus = struct {
    bus: *anyopaque,
    a: Allocator,
    last_error: []const u8 = "",

    pub fn open(a: Allocator) Error!Bus {
        var b: ?*anyopaque = null;
        if (sys.sd_bus_open_system(&b) < 0 or b == null) return error.Bus;
        return .{ .bus = b.?, .a = a };
    }

    pub fn close(self: *Bus) void {
        _ = sys.sd_bus_flush_close_unref(self.bus);
    }

    fn fail(self: *Bus, e: *sys.BusError) error{Bus} {
        self.last_error = if (e.message) |m| (self.a.dupeZ(u8, std.mem.span(m)) catch "") else "";
        sys.sd_bus_error_free(e);
        return error.Bus;
    }

    fn z(self: *Bus, s: []const u8) Error![:0]const u8 {
        return self.a.dupeZ(u8, s);
    }

    pub fn getU32(self: *Bus, path: []const u8, iface: [*:0]const u8, name: [*:0]const u8) Error!u32 {
        var e = sys.BusError{};
        var v: u32 = 0;
        if (sys.sd_bus_get_property_trivial(self.bus, NM, try self.z(path), iface, name, &e, 'u', &v) < 0) return self.fail(&e);
        return v;
    }

    pub fn getI64(self: *Bus, path: []const u8, iface: [*:0]const u8, name: [*:0]const u8) Error!i64 {
        var e = sys.BusError{};
        var v: i64 = 0;
        if (sys.sd_bus_get_property_trivial(self.bus, NM, try self.z(path), iface, name, &e, 'x', &v) < 0) return self.fail(&e);
        return v;
    }

    pub fn getI32(self: *Bus, path: []const u8, iface: [*:0]const u8, name: [*:0]const u8) Error!i32 {
        var e = sys.BusError{};
        var v: i32 = 0;
        if (sys.sd_bus_get_property_trivial(self.bus, NM, try self.z(path), iface, name, &e, 'i', &v) < 0) return self.fail(&e);
        return v;
    }

    pub fn getByte(self: *Bus, path: []const u8, iface: [*:0]const u8, name: [*:0]const u8) Error!u8 {
        var e = sys.BusError{};
        var v: u8 = 0;
        if (sys.sd_bus_get_property_trivial(self.bus, NM, try self.z(path), iface, name, &e, 'y', &v) < 0) return self.fail(&e);
        return v;
    }

    pub fn getBool(self: *Bus, path: []const u8, iface: [*:0]const u8, name: [*:0]const u8) Error!bool {
        var e = sys.BusError{};
        var v: c_int = 0;
        if (sys.sd_bus_get_property_trivial(self.bus, NM, try self.z(path), iface, name, &e, 'b', &v) < 0) return self.fail(&e);
        return v != 0;
    }

    // A property of type s
    pub fn getString(self: *Bus, dest: [*:0]const u8, path: []const u8, iface: [*:0]const u8, name: [*:0]const u8) Error![]const u8 {
        var e = sys.BusError{};
        var v: ?[*:0]u8 = null;
        if (sys.sd_bus_get_property_string(self.bus, dest, try self.z(path), iface, name, &e, &v) < 0) return self.fail(&e);
        defer sys.free(v);
        return self.a.dupe(u8, std.mem.span(v.?));
    }

    // A property of type o (sd_bus_get_property_string reads type s only)
    pub fn getPath(self: *Bus, path: []const u8, iface: [*:0]const u8, name: [*:0]const u8) Error![]const u8 {
        var e = sys.BusError{};
        var reply: ?*anyopaque = null;
        if (sys.sd_bus_get_property(self.bus, NM, try self.z(path), iface, name, &e, &reply, "o") < 0) return self.fail(&e);
        defer _ = sys.sd_bus_message_unref(reply);
        var p: ?[*:0]const u8 = null;
        if (sys.sd_bus_message_read_basic(reply.?, 'o', @ptrCast(&p)) <= 0) return error.Bus;
        return self.a.dupe(u8, std.mem.span(p.?));
    }

    // A property of type ao
    pub fn getPaths(self: *Bus, path: []const u8, iface: [*:0]const u8, name: [*:0]const u8) Error![][]const u8 {
        var e = sys.BusError{};
        var reply: ?*anyopaque = null;
        if (sys.sd_bus_get_property(self.bus, NM, try self.z(path), iface, name, &e, &reply, "ao") < 0) return self.fail(&e);
        defer _ = sys.sd_bus_message_unref(reply);
        return self.readPaths(reply.?);
    }

    fn readPaths(self: *Bus, m: *anyopaque) Error![][]const u8 {
        var out: std.ArrayList([]const u8) = .empty;
        if (sys.sd_bus_message_enter_container(m, 'a', "o") < 0) return error.Bus;
        while (true) {
            var p: ?[*:0]const u8 = null;
            const r = sys.sd_bus_message_read_basic(m, 'o', @ptrCast(&p));
            if (r <= 0) break;
            try out.append(self.a, try self.a.dupe(u8, std.mem.span(p.?)));
        }
        _ = sys.sd_bus_message_exit_container(m);
        return out.items;
    }

    fn call(self: *Bus, m: *anyopaque, timeout_usec: u64) Error!*anyopaque {
        var e = sys.BusError{};
        var reply: ?*anyopaque = null;
        if (sys.sd_bus_call(self.bus, m, timeout_usec, &e, &reply) < 0) return self.fail(&e);
        return reply.?;
    }

    fn method(self: *Bus, path: []const u8, iface: [*:0]const u8, member: [*:0]const u8) Error!*anyopaque {
        var m: ?*anyopaque = null;
        if (sys.sd_bus_message_new_method_call(self.bus, &m, NM, try self.z(path), iface, member) < 0) return error.Bus;
        return m.?;
    }

    pub fn deviceByIface(self: *Bus, iface: []const u8) Error![]const u8 {
        const m = try self.method(NM_PATH, NM, "GetDeviceByIpIface");
        defer _ = sys.sd_bus_message_unref(m);
        const name = try self.z(iface);
        if (sys.sd_bus_message_append_basic(m, 's', name.ptr) < 0) return error.Bus;
        const r = try self.call(m, 0);
        defer _ = sys.sd_bus_message_unref(r);
        var p: ?[*:0]const u8 = null;
        if (sys.sd_bus_message_read_basic(r, 'o', @ptrCast(&p)) <= 0) return error.Bus;
        return self.a.dupe(u8, std.mem.span(p.?));
    }

    pub fn setWirelessEnabled(self: *Bus) Error!void {
        var e = sys.BusError{};
        if (sys.sd_bus_set_property(self.bus, NM, NM_PATH, NM, "WirelessEnabled", &e, "b", @as(c_int, 1)) < 0) return self.fail(&e);
    }

    pub fn requestScan(self: *Bus, dev: []const u8) Error!void {
        const m = try self.method(dev, WIFI, "RequestScan");
        defer _ = sys.sd_bus_message_unref(m);
        if (sys.sd_bus_message_open_container(m, 'a', "{sv}") < 0 or sys.sd_bus_message_close_container(m) < 0) return error.Bus;
        const r = try self.call(m, 0);
        _ = sys.sd_bus_message_unref(r);
    }

    pub const Heard = struct { net: rule.Network, last_seen_s: i32 };

    // Every network the card heard, with when (seconds of the boot clock, NetworkManager's LastSeen)
    pub fn heard(self: *Bus, dev: []const u8) Error![]Heard {
        const m = try self.method(dev, WIFI, "GetAllAccessPoints");
        defer _ = sys.sd_bus_message_unref(m);
        const r = try self.call(m, 0);
        defer _ = sys.sd_bus_message_unref(r);
        const aps = try self.readPaths(r);
        var out: std.ArrayList(Heard) = .empty;
        for (aps) |ap| {
            const freq = self.getU32(ap, AP, "Frequency") catch continue;
            const bw = self.getU32(ap, AP, "Bandwidth") catch 20;
            const st = self.getByte(ap, AP, "Strength") catch 0;
            const seen = self.getI32(ap, AP, "LastSeen") catch -1;
            try out.append(self.a, .{ .net = .{ .freq = freq, .width = if (bw == 0) 20 else bw, .strength = st }, .last_seen_s = seen });
        }
        return out.items;
    }

    pub const Ap = struct {
        iface: []const u8,
        ssid: []const u8,
        psk: []const u8,
        uuid: []const u8,
        channel: u32,
        width: u32,
        // the profile's own password is kept (a move, the return after NetworkManager restarted): the security
        // setting goes without its psk, and NetworkManager keeps the one it holds (nm-settings-connection.c,
        // update_complete: "If the new connection has no secrets ... we keep all the existing ones")
        keep_secret: bool = false,
    };

    // The access point's settings: mode ap, the PC's internet shared, the password system-owned (psk-flags 0) so no
    // agent and no window is ever asked for it, the channel and width chosen
    fn apSettings(b: *Builder, ap: Ap) Error!void {
        try b.open('a', "{sa{sv}}");
        try b.section("connection");
        try b.str("id", ap.ssid);
        try b.str("uuid", ap.uuid);
        try b.str("type", "802-11-wireless");
        try b.str("interface-name", ap.iface);
        try b.boolean("autoconnect", false);
        try b.end();
        try b.section("802-11-wireless");
        try b.bytes("ssid", ap.ssid);
        try b.str("mode", "ap");
        try b.str("band", if (rule.is5GHz(ap.channel)) "a" else "bg");
        try b.uint("channel", ap.channel);
        if (ap.width != 20 or rule.is5GHz(ap.channel)) try b.int("channel-width", @intCast(ap.width));
        try b.end();
        if (ap.psk.len > 0 or ap.keep_secret) {
            try b.section("802-11-wireless-security");
            try b.str("key-mgmt", "wpa-psk");
            if (ap.psk.len > 0) try b.str("psk", ap.psk);
            try b.uint("psk-flags", 0);
            try b.end();
        }
        try b.section("ipv4");
        try b.str("method", "shared");
        try b.end();
        try b.close();
    }

    // Starts the access point; returns the active connection's path. The profile is kept in NetworkManager's memory
    // (persist "memory": its keyfile in /run/NetworkManager/system-connections, where NetworkManager already keeps a
    // volatile one while it is up), so a restart of NetworkManager keeps it and its password and the hotspot can come
    // back; this program deletes it whenever the hotspot ends otherwise (forget in main.zig). A profile of this UUID
    // that NetworkManager still holds is updated in place and activated.
    pub fn startAp(self: *Bus, dev: []const u8, ap: Ap) Error![]const u8 {
        if (self.profileByUuid(ap.uuid)) |conn| {
            try self.updateProfile(conn, ap);
            return self.activateProfile(conn, dev);
        }
        const m = try self.method(NM_PATH, NM, "AddAndActivateConnection2");
        defer _ = sys.sd_bus_message_unref(m);
        var b = Builder{ .m = m, .a = self.a };
        try apSettings(&b, ap);
        const devz = try self.z(dev);
        if (sys.sd_bus_message_append_basic(m, 'o', devz.ptr) < 0) return error.Bus;
        if (sys.sd_bus_message_append_basic(m, 'o', "/") < 0) return error.Bus;
        try b.open('a', "{sv}");
        try b.open('e', "sv");
        try b.basic('s', "persist");
        try b.open('v', "s");
        try b.basic('s', "memory");
        try b.close();
        try b.close();
        try b.close();
        const r = try self.call(m, 30_000_000);
        defer _ = sys.sd_bus_message_unref(r);
        var conn: ?[*:0]const u8 = null;
        var active: ?[*:0]const u8 = null;
        if (sys.sd_bus_message_read_basic(r, 'o', @ptrCast(&conn)) <= 0) return error.Bus;
        if (sys.sd_bus_message_read_basic(r, 'o', @ptrCast(&active)) <= 0) return error.Bus;
        return self.a.dupe(u8, std.mem.span(active.?));
    }

    // Update2 with NM_SETTINGS_UPDATE2_FLAG_IN_MEMORY (0x2): the profile stays in memory
    fn updateProfile(self: *Bus, conn: []const u8, ap: Ap) Error!void {
        const m = try self.method(conn, SETTINGS_CONN, "Update2");
        defer _ = sys.sd_bus_message_unref(m);
        var b = Builder{ .m = m, .a = self.a };
        try apSettings(&b, ap);
        const flags: u32 = 0x2;
        if (sys.sd_bus_message_append_basic(m, 'u', &flags) < 0) return error.Bus;
        try b.open('a', "{sv}");
        try b.close();
        const r = try self.call(m, 30_000_000);
        _ = sys.sd_bus_message_unref(r);
    }

    // A profile NetworkManager holds, activated on the device; the active connection's path
    pub fn activateProfile(self: *Bus, conn: []const u8, dev: []const u8) Error![]const u8 {
        const m = try self.method(NM_PATH, NM, "ActivateConnection");
        defer _ = sys.sd_bus_message_unref(m);
        const c = try self.z(conn);
        const d = try self.z(dev);
        if (sys.sd_bus_message_append_basic(m, 'o', c.ptr) < 0) return error.Bus;
        if (sys.sd_bus_message_append_basic(m, 'o', d.ptr) < 0) return error.Bus;
        if (sys.sd_bus_message_append_basic(m, 'o', "/") < 0) return error.Bus;
        const r = try self.call(m, 30_000_000);
        defer _ = sys.sd_bus_message_unref(r);
        var active: ?[*:0]const u8 = null;
        if (sys.sd_bus_message_read_basic(r, 'o', @ptrCast(&active)) <= 0) return error.Bus;
        return self.a.dupe(u8, std.mem.span(active.?));
    }

    // The profile of this UUID that NetworkManager holds (in memory or on disk), or null
    pub fn profileByUuid(self: *Bus, uuid: []const u8) ?[]const u8 {
        const m = self.method(SETTINGS_PATH, SETTINGS, "GetConnectionByUuid") catch return null;
        defer _ = sys.sd_bus_message_unref(m);
        const u = self.z(uuid) catch return null;
        if (sys.sd_bus_message_append_basic(m, 's', u.ptr) < 0) return null;
        const r = self.call(m, 0) catch return null;
        defer _ = sys.sd_bus_message_unref(r);
        var p: ?[*:0]const u8 = null;
        if (sys.sd_bus_message_read_basic(r, 'o', @ptrCast(&p)) <= 0) return null;
        return self.a.dupe(u8, std.mem.span(p.?)) catch null;
    }

    // Deletes a profile (NetworkManager stops it first when it is up): its password leaves NetworkManager with it
    pub fn deleteProfile(self: *Bus, conn: []const u8) Error!void {
        const m = try self.method(conn, SETTINGS_CONN, "Delete");
        defer _ = sys.sd_bus_message_unref(m);
        const r = try self.call(m, 0);
        _ = sys.sd_bus_message_unref(r);
    }

    pub const Facts = struct { ssid: []const u8 = "", secured: bool = false, ap: bool = false, channel: u32 = 0, flags: u32 = 0 };

    // What a profile is, without its secret (GetSettings never returns one): its network name, whether it has a
    // security setting, whether it is an access point, its channel, and NetworkManager's flags for it (0x8: external)
    pub fn profileFacts(self: *Bus, conn: []const u8) Error!Facts {
        var f = Facts{};
        f.flags = self.getU32(conn, SETTINGS_CONN, "Flags") catch 0;
        const m = try self.method(conn, SETTINGS_CONN, "GetSettings");
        defer _ = sys.sd_bus_message_unref(m);
        const r = try self.call(m, 0);
        defer _ = sys.sd_bus_message_unref(r);
        if (sys.sd_bus_message_enter_container(r, 'a', "{sa{sv}}") < 0) return error.Bus;
        while (sys.sd_bus_message_enter_container(r, 'e', "sa{sv}") > 0) {
            var name: ?[*:0]const u8 = null;
            _ = sys.sd_bus_message_read_basic(r, 's', @ptrCast(&name));
            const sec = std.mem.span(name.?);
            if (std.mem.eql(u8, sec, "802-11-wireless-security")) f.secured = true;
            const wifi = std.mem.eql(u8, sec, "802-11-wireless");
            if (sys.sd_bus_message_enter_container(r, 'a', "{sv}") < 0) return error.Bus;
            while (sys.sd_bus_message_enter_container(r, 'e', "sv") > 0) {
                var k: ?[*:0]const u8 = null;
                _ = sys.sd_bus_message_read_basic(r, 's', @ptrCast(&k));
                const key = std.mem.span(k.?);
                var t: u8 = 0;
                var contents: ?[*:0]const u8 = null;
                _ = sys.sd_bus_message_peek_type(r, &t, &contents);
                const c = std.mem.span(contents.?);
                if (wifi and std.mem.eql(u8, key, "ssid") and std.mem.eql(u8, c, "ay")) {
                    if (sys.sd_bus_message_enter_container(r, 'v', contents) < 0) return error.Bus;
                    var p: ?*const anyopaque = null;
                    var n: usize = 0;
                    _ = sys.sd_bus_message_read_array(r, 'y', &p, &n);
                    f.ssid = try self.a.dupe(u8, @as([*]const u8, @ptrCast(p.?))[0..n]);
                    _ = sys.sd_bus_message_exit_container(r);
                } else if (wifi and std.mem.eql(u8, key, "mode") and std.mem.eql(u8, c, "s")) {
                    if (sys.sd_bus_message_enter_container(r, 'v', contents) < 0) return error.Bus;
                    var v: ?[*:0]const u8 = null;
                    _ = sys.sd_bus_message_read_basic(r, 's', @ptrCast(&v));
                    f.ap = std.mem.eql(u8, std.mem.span(v.?), "ap");
                    _ = sys.sd_bus_message_exit_container(r);
                } else if (wifi and std.mem.eql(u8, key, "channel") and std.mem.eql(u8, c, "u")) {
                    if (sys.sd_bus_message_enter_container(r, 'v', contents) < 0) return error.Bus;
                    _ = sys.sd_bus_message_read_basic(r, 'u', &f.channel);
                    _ = sys.sd_bus_message_exit_container(r);
                } else _ = sys.sd_bus_message_skip(r, "v");
                _ = sys.sd_bus_message_exit_container(r);
            }
            _ = sys.sd_bus_message_exit_container(r);
            _ = sys.sd_bus_message_exit_container(r);
        }
        _ = sys.sd_bus_message_exit_container(r);
        return f;
    }

    // A phone's USB network (row 1016, the cable): a volatile wired profile bound to that interface, an address from
    // the phone, never the default route (this computer keeps its own internet) and metered (the phone's data)
    pub fn startCable(self: *Bus, dev: []const u8, iface: []const u8, uuid: []const u8) Error![]const u8 {
        const m = try self.method(NM_PATH, NM, "AddAndActivateConnection2");
        defer _ = sys.sd_bus_message_unref(m);
        var b = Builder{ .m = m, .a = self.a };
        try b.open('a', "{sa{sv}}");
        try b.section("connection");
        try b.str("id", try std.fmt.allocPrint(self.a, "Phone cable ({s})", .{iface}));
        try b.str("uuid", uuid);
        try b.str("type", "802-3-ethernet");
        try b.str("interface-name", iface);
        try b.boolean("autoconnect", false);
        try b.int("metered", 1); // NM_METERED_YES
        try b.end();
        try b.section("ipv4");
        try b.str("method", "auto");
        try b.boolean("never-default", true);
        try b.end();
        try b.section("ipv6");
        try b.str("method", "auto");
        try b.boolean("never-default", true);
        try b.end();
        try b.close();
        const devz = try self.z(dev);
        if (sys.sd_bus_message_append_basic(m, 'o', devz.ptr) < 0) return error.Bus;
        if (sys.sd_bus_message_append_basic(m, 'o', "/") < 0) return error.Bus;
        try b.open('a', "{sv}");
        try b.open('e', "sv");
        try b.basic('s', "persist");
        try b.open('v', "s");
        try b.basic('s', "volatile");
        try b.close();
        try b.close();
        try b.close();
        const r = try self.call(m, 30_000_000);
        defer _ = sys.sd_bus_message_unref(r);
        var conn: ?[*:0]const u8 = null;
        var active: ?[*:0]const u8 = null;
        if (sys.sd_bus_message_read_basic(r, 'o', @ptrCast(&conn)) <= 0) return error.Bus;
        if (sys.sd_bus_message_read_basic(r, 'o', @ptrCast(&active)) <= 0) return error.Bus;
        return self.a.dupe(u8, std.mem.span(active.?));
    }

    pub fn devices(self: *Bus) Error![][]const u8 {
        return self.getPaths(NM_PATH, NM, "Devices");
    }

    // The router a device's DHCP lease names (on a phone's USB network: the phone), or "": the IPv4 configuration's own
    // Gateway is empty when the profile never takes the default route, so the lease's routers option is read
    pub fn gatewayOf(self: *Bus, dev: []const u8) []const u8 {
        const cfg = self.getPath(dev, DEV, "Dhcp4Config") catch return "";
        if (std.mem.eql(u8, cfg, "/")) return "";
        var e = sys.BusError{};
        var reply: ?*anyopaque = null;
        const cz = self.z(cfg) catch return "";
        if (sys.sd_bus_get_property(self.bus, NM, cz, "org.freedesktop.NetworkManager.DHCP4Config", "Options", &e, &reply, "a{sv}") < 0) {
            sys.sd_bus_error_free(&e);
            return "";
        }
        defer _ = sys.sd_bus_message_unref(reply);
        const m = reply.?;
        if (sys.sd_bus_message_enter_container(m, 'a', "{sv}") <= 0) return "";
        while (sys.sd_bus_message_enter_container(m, 'e', "sv") > 0) {
            var key: ?[*:0]const u8 = null;
            if (sys.sd_bus_message_read_basic(m, 's', @ptrCast(&key)) <= 0) return "";
            if (std.mem.eql(u8, std.mem.span(key.?), "routers")) {
                if (sys.sd_bus_message_enter_container(m, 'v', "s") <= 0) return "";
                var v: ?[*:0]const u8 = null;
                if (sys.sd_bus_message_read_basic(m, 's', @ptrCast(&v)) <= 0) return "";
                const all = std.mem.span(v.?);
                return self.a.dupe(u8, all[0 .. std.mem.indexOfScalar(u8, all, ' ') orelse all.len]) catch "";
            }
            _ = sys.sd_bus_message_skip(m, "v");
            _ = sys.sd_bus_message_exit_container(m);
        }
        return "";
    }

    // This computer's first IPv4 address on a device (IP4Config.AddressData, aa{sv}: "address"), or ""
    pub fn addressOf(self: *Bus, dev: []const u8) []const u8 {
        const cfg = self.getPath(dev, DEV, "Ip4Config") catch return "";
        if (std.mem.eql(u8, cfg, "/")) return "";
        var e = sys.BusError{};
        var reply: ?*anyopaque = null;
        const cz = self.z(cfg) catch return "";
        if (sys.sd_bus_get_property(self.bus, NM, cz, "org.freedesktop.NetworkManager.IP4Config", "AddressData", &e, &reply, "aa{sv}") < 0) {
            sys.sd_bus_error_free(&e);
            return "";
        }
        defer _ = sys.sd_bus_message_unref(reply);
        const m = reply.?;
        if (sys.sd_bus_message_enter_container(m, 'a', "a{sv}") <= 0) return "";
        if (sys.sd_bus_message_enter_container(m, 'a', "{sv}") <= 0) return "";
        while (sys.sd_bus_message_enter_container(m, 'e', "sv") > 0) {
            var key: ?[*:0]const u8 = null;
            if (sys.sd_bus_message_read_basic(m, 's', @ptrCast(&key)) <= 0) return "";
            if (std.mem.eql(u8, std.mem.span(key.?), "address")) {
                if (sys.sd_bus_message_enter_container(m, 'v', "s") <= 0) return "";
                var v: ?[*:0]const u8 = null;
                if (sys.sd_bus_message_read_basic(m, 's', @ptrCast(&v)) <= 0) return "";
                return self.a.dupe(u8, std.mem.span(v.?)) catch "";
            }
            _ = sys.sd_bus_message_skip(m, "v");
            _ = sys.sd_bus_message_exit_container(m);
        }
        return "";
    }

    pub fn deactivate(self: *Bus, active: []const u8) Error!void {
        const m = try self.method(NM_PATH, NM, "DeactivateConnection");
        defer _ = sys.sd_bus_message_unref(m);
        const p = try self.z(active);
        if (sys.sd_bus_message_append_basic(m, 'o', p.ptr) < 0) return error.Bus;
        const r = try self.call(m, 0);
        _ = sys.sd_bus_message_unref(r);
    }

    // The device's StateChanged signal (u new, u old, u reason), watched while a start runs: the reason of a failed
    // start, which a property read taken every 250 ms misses (the device leaves FAILED for DISCONNECTED at once)
    pub fn watchDevice(self: *Bus, dev: []const u8, w: *DeviceWatch) Error!void {
        if (sys.sd_bus_match_signal(self.bus, &w.slot, null, try self.z(dev), DEV, "StateChanged", onDeviceState, w) < 0) return error.Bus;
    }

    // Dispatches what arrived, waits up to `ms` for more, dispatches again
    pub fn pump(self: *Bus, ms: u32) void {
        while (sys.sd_bus_process(self.bus, null) > 0) {}
        if (ms > 0) _ = sys.sd_bus_wait(self.bus, @as(u64, ms) * 1000);
        while (sys.sd_bus_process(self.bus, null) > 0) {}
    }

    pub fn activeState(self: *Bus, active: []const u8) u32 {
        return self.getU32(active, ACTIVE, "State") catch STATE_DEACTIVATED;
    }

    // The device's state and its reason now (StateReason, (uu))
    pub fn deviceStateAndReason(self: *Bus, dev: []const u8) struct { state: u32, reason: u32 } {
        var e = sys.BusError{};
        var reply: ?*anyopaque = null;
        const p = self.z(dev) catch return .{ .state = 0, .reason = 0 };
        if (sys.sd_bus_get_property(self.bus, NM, p, DEV, "StateReason", &e, &reply, "(uu)") < 0) {
            sys.sd_bus_error_free(&e);
            return .{ .state = 0, .reason = 0 };
        }
        defer _ = sys.sd_bus_message_unref(reply);
        var state: u32 = 0;
        var reason: u32 = 0;
        if (sys.sd_bus_message_enter_container(reply.?, 'r', "uu") < 0) return .{ .state = 0, .reason = 0 };
        _ = sys.sd_bus_message_read_basic(reply.?, 'u', &state);
        _ = sys.sd_bus_message_read_basic(reply.?, 'u', &reason);
        return .{ .state = state, .reason = reason };
    }

    // The device's last state reason (NMDeviceStateReason), the second member of StateReason (uu)
    pub fn deviceReason(self: *Bus, dev: []const u8) u32 {
        var e = sys.BusError{};
        var reply: ?*anyopaque = null;
        const p = self.z(dev) catch return 0;
        if (sys.sd_bus_get_property(self.bus, NM, p, DEV, "StateReason", &e, &reply, "(uu)") < 0) {
            sys.sd_bus_error_free(&e);
            return 0;
        }
        defer _ = sys.sd_bus_message_unref(reply);
        var state: u32 = 0;
        var reason: u32 = 0;
        if (sys.sd_bus_message_enter_container(reply.?, 'r', "uu") < 0) return 0;
        _ = sys.sd_bus_message_read_basic(reply.?, 'u', &state);
        _ = sys.sd_bus_message_read_basic(reply.?, 'u', &reason);
        return reason;
    }

    // NetworkManager's own state (NMState): 10 is asleep, which it is while the computer sleeps and also while a person
    // has switched networking off; 0 when it cannot be read
    pub fn managerState(self: *Bus) u32 {
        return self.getU32(NM_PATH, NM, "State") catch 0;
    }

    // NetworkManager's NetworkingEnabled: false when a person switched networking off (it stays true while the computer
    // sleeps); false when it cannot be read
    pub fn networkingEnabled(self: *Bus) bool {
        return self.getBool(NM_PATH, NM, "NetworkingEnabled") catch false;
    }

    // logind's PreparingForSleep or PreparingForShutdown (org.freedesktop.login1.Manager, logind.conf(5) and
    // org.freedesktop.login1(5)): true from its PrepareForSleep(true) or PrepareForShutdown(true) until the matching
    // false; null when logind does not answer
    pub fn logindPreparing(self: *Bus, name: [*:0]const u8) ?bool {
        var e = sys.BusError{};
        var v: c_int = 0;
        if (sys.sd_bus_get_property_trivial(self.bus, "org.freedesktop.login1", "/org/freedesktop/login1", "org.freedesktop.login1.Manager", name, &e, 'b', &v) < 0) {
            sys.sd_bus_error_free(&e);
            return null;
        }
        return v != 0;
    }

    // The profile UUID of an active connection, "" when it cannot be read
    pub fn activeUuid(self: *Bus, active: []const u8) []const u8 {
        return self.getString(NM, active, ACTIVE, "Uuid") catch "";
    }

    // The active connection on this device with this profile UUID, or null
    pub fn activeByUuid(self: *Bus, uuid: []const u8) ?[]const u8 {
        const list = self.getPaths(NM_PATH, NM, "ActiveConnections") catch return null;
        for (list) |ac| {
            const u = self.getString(NM, ac, ACTIVE, "Uuid") catch continue;
            if (std.mem.eql(u8, u, uuid)) return ac;
        }
        return null;
    }

    // The active connection on the device (any profile), or null
    pub fn activeOnDevice(self: *Bus, dev: []const u8) ?[]const u8 {
        const ac = self.getPath(dev, DEV, "ActiveConnection") catch return null;
        if (std.mem.eql(u8, ac, "/")) return null;
        return ac;
    }

    // Does the connection the computer reaches the internet with use this device?
    pub fn uplinkUses(self: *Bus, dev: []const u8) bool {
        const primary = self.getPath(NM_PATH, NM, "PrimaryConnection") catch return false;
        if (std.mem.eql(u8, primary, "/")) return false;
        const devs = self.getPaths(primary, ACTIVE, "Devices") catch return false;
        for (devs) |d| if (std.mem.eql(u8, d, dev)) return true;
        return false;
    }

    // A systemd service's main process (0 when it has none, or it cannot be read)
    pub fn unitMainPid(self: *Bus, unit: []const u8) u32 {
        var path: ?[*:0]u8 = null;
        const u = self.z(unit) catch return 0;
        if (sys.sd_bus_path_encode("/org/freedesktop/systemd1/unit", u, &path) < 0) return 0;
        defer sys.free(path);
        var e = sys.BusError{};
        var v: u32 = 0;
        if (sys.sd_bus_get_property_trivial(self.bus, "org.freedesktop.systemd1", path.?, "org.freedesktop.systemd1.Service", "MainPID", &e, 'u', &v) < 0) {
            sys.sd_bus_error_free(&e);
            return 0;
        }
        return v;
    }

    // Asks systemd to start or stop a unit without waiting for its job (org.freedesktop.systemd1.Manager StartUnit or
    // StopUnit, mode "replace"), as systemctl --no-block does
    pub fn unitJob(self: *Bus, member: [*:0]const u8, unit: []const u8) bool {
        var m: ?*anyopaque = null;
        if (sys.sd_bus_message_new_method_call(self.bus, &m, "org.freedesktop.systemd1", "/org/freedesktop/systemd1", "org.freedesktop.systemd1.Manager", member) < 0 or m == null) return false;
        defer _ = sys.sd_bus_message_unref(m);
        const u = self.z(unit) catch return false;
        if (sys.sd_bus_message_append_basic(m.?, 's', u.ptr) < 0) return false;
        if (sys.sd_bus_message_append_basic(m.?, 's', "replace") < 0) return false;
        var e = sys.BusError{};
        var reply: ?*anyopaque = null;
        if (sys.sd_bus_call(self.bus, m.?, 10_000_000, &e, &reply) < 0) {
            self.last_error = if (e.message) |msg| (self.a.dupe(u8, std.mem.span(msg)) catch "") else "";
            sys.sd_bus_error_free(&e);
            return false;
        }
        _ = sys.sd_bus_message_unref(reply);
        return true;
    }

    // Does NetworkManager answer on the bus now?
    pub fn nmAnswers(self: *Bus) bool {
        _ = self.getU32(NM_PATH, NM, "State") catch return false;
        return true;
    }

    // A systemd unit's ActiveState ("active", "inactive", ...), "" when it cannot be read
    pub fn unitState(self: *Bus, unit: []const u8) []const u8 {
        var path: ?[*:0]u8 = null;
        const u = self.z(unit) catch return "";
        if (sys.sd_bus_path_encode("/org/freedesktop/systemd1/unit", u, &path) < 0) return "";
        defer sys.free(path);
        return self.getString("org.freedesktop.systemd1", std.mem.span(path.?), "org.freedesktop.systemd1.Unit", "ActiveState") catch "";
    }
};

// Writes a{sa{sv}} settings into a method call
const Builder = struct {
    m: *anyopaque,
    a: Allocator,

    fn open(self: *Builder, kind: u8, contents: [*:0]const u8) Error!void {
        if (sys.sd_bus_message_open_container(self.m, kind, contents) < 0) return error.Bus;
    }
    fn close(self: *Builder) Error!void {
        if (sys.sd_bus_message_close_container(self.m) < 0) return error.Bus;
    }
    fn basic(self: *Builder, kind: u8, text: []const u8) Error!void {
        const zt = try self.a.dupeZ(u8, text);
        if (sys.sd_bus_message_append_basic(self.m, kind, zt.ptr) < 0) return error.Bus;
    }
    fn section(self: *Builder, name: []const u8) Error!void {
        try self.open('e', "sa{sv}");
        try self.basic('s', name);
        try self.open('a', "{sv}");
    }
    fn end(self: *Builder) Error!void {
        try self.close();
        try self.close();
    }
    fn entry(self: *Builder, key: []const u8, sig: [*:0]const u8) Error!void {
        try self.open('e', "sv");
        try self.basic('s', key);
        try self.open('v', sig);
    }
    fn done(self: *Builder) Error!void {
        try self.close();
        try self.close();
    }
    fn str(self: *Builder, key: []const u8, v: []const u8) Error!void {
        try self.entry(key, "s");
        try self.basic('s', v);
        try self.done();
    }
    fn boolean(self: *Builder, key: []const u8, v: bool) Error!void {
        try self.entry(key, "b");
        const x: c_int = if (v) 1 else 0;
        if (sys.sd_bus_message_append_basic(self.m, 'b', &x) < 0) return error.Bus;
        try self.done();
    }
    fn uint(self: *Builder, key: []const u8, v: u32) Error!void {
        try self.entry(key, "u");
        if (sys.sd_bus_message_append_basic(self.m, 'u', &v) < 0) return error.Bus;
        try self.done();
    }
    fn int(self: *Builder, key: []const u8, v: i32) Error!void {
        try self.entry(key, "i");
        if (sys.sd_bus_message_append_basic(self.m, 'i', &v) < 0) return error.Bus;
        try self.done();
    }
    fn bytes(self: *Builder, key: []const u8, v: []const u8) Error!void {
        try self.entry(key, "ay");
        if (sys.sd_bus_message_append_array(self.m, 'y', v.ptr, v.len) < 0) return error.Bus;
        try self.done();
    }
};

pub const DeviceWatch = struct {
    slot: ?*anyopaque = null,
    failed: bool = false, // the device entered NM_DEVICE_STATE_FAILED (120)
    failed_reason: u32 = 0, // its NMDeviceStateReason
    pub fn stop(w: *DeviceWatch) void {
        _ = sys.sd_bus_slot_unref(w.slot);
        w.slot = null;
    }
};

fn onDeviceState(m: ?*anyopaque, userdata: ?*anyopaque, _: ?*anyopaque) callconv(.c) c_int {
    const w: *DeviceWatch = @ptrCast(@alignCast(userdata orelse return 0));
    const msg = m orelse return 0;
    var new: u32 = 0;
    var old: u32 = 0;
    var reason: u32 = 0;
    if (sys.sd_bus_message_read_basic(msg, 'u', &new) <= 0) return 0;
    _ = sys.sd_bus_message_read_basic(msg, 'u', &old);
    _ = sys.sd_bus_message_read_basic(msg, 'u', &reason);
    if (new == 120) {
        w.failed = true;
        w.failed_reason = reason;
    }
    return 0;
}
