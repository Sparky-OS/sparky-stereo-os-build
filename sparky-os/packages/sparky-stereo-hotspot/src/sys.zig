// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later
//
// The C library, libsystemd (sd-bus) and problems engine calls the hotspot makes, declared with the types glibc,
// libsystemd and libsparky-stereo-problems use on 64-bit Linux, as sparky-stereo-problems' own sys.zig declares them.

pub const AF_NETLINK: c_int = 16;
pub const SOCK_RAW: c_int = 3;
pub const SOCK_CLOEXEC: c_int = 0o2000000;
pub const NETLINK_GENERIC: c_int = 16;
pub const SOL_NETLINK: c_int = 270;
pub const NETLINK_ADD_MEMBERSHIP: c_int = 1;
pub const POLLIN: c_short = 1;
pub const EINTR: c_int = 4;
pub const ENOENT: c_int = 2;
pub const O_RDONLY: c_int = 0;
pub const O_WRONLY: c_int = 1;
pub const O_CREAT: c_int = 0o100;
pub const O_TRUNC: c_int = 0o1000;
pub const O_CLOEXEC: c_int = 0o2000000;
pub const O_NOFOLLOW: c_int = 0o400000;
pub const CLOCK_BOOTTIME: c_int = 7;
pub const CLOCK_MONOTONIC: c_int = 1;
pub const SIGTERM: c_int = 15;
pub const SIGINT: c_int = 2;
pub const SIGPIPE: c_int = 13;

pub const SockaddrNl = extern struct {
    family: u16 = 16,
    pad: u16 = 0,
    pid: u32 = 0,
    groups: u32 = 0,
};

pub const Pollfd = extern struct {
    fd: c_int,
    events: c_short,
    revents: c_short = 0,
};

pub const Timespec = extern struct {
    sec: i64,
    nsec: i64,
};

pub const BusError = extern struct {
    name: ?[*:0]const u8 = null,
    message: ?[*:0]const u8 = null,
    need_free: c_int = 0,
};

pub extern "c" fn socket(domain: c_int, kind: c_int, protocol: c_int) c_int;
pub extern "c" fn bind(fd: c_int, addr: *const SockaddrNl, len: u32) c_int;
pub extern "c" fn send(fd: c_int, buf: [*]const u8, n: usize, flags: c_int) isize;
pub extern "c" fn recv(fd: c_int, buf: [*]u8, n: usize, flags: c_int) isize;
pub extern "c" fn setsockopt(fd: c_int, level: c_int, name: c_int, value: *const anyopaque, len: u32) c_int;
pub extern "c" fn poll(fds: [*]Pollfd, n: c_ulong, timeout_ms: c_int) c_int;
pub extern "c" fn close(fd: c_int) c_int;
pub extern "c" fn read(fd: c_int, buf: [*]u8, n: usize) isize;
pub extern "c" fn write(fd: c_int, buf: [*]const u8, n: usize) isize;
pub extern "c" fn open(path: [*:0]const u8, flags: c_int, ...) c_int;
pub extern "c" fn fsync(fd: c_int) c_int;
pub extern "c" fn rename(from: [*:0]const u8, to: [*:0]const u8) c_int;
pub extern "c" fn unlink(path: [*:0]const u8) c_int;
pub extern "c" fn mkdir(path: [*:0]const u8, mode: c_uint) c_int;
pub extern "c" fn access(path: [*:0]const u8, mode: c_int) c_int;
pub extern "c" fn if_nametoindex(name: [*:0]const u8) c_uint;
// if_nameindex(3): every network interface, the list ending with an entry of index 0
pub const IfNameIndex = extern struct { if_index: c_uint, if_name: ?[*:0]u8 };
pub extern "c" fn if_nameindex() ?[*]IfNameIndex;
pub extern "c" fn if_freenameindex(list: [*]IfNameIndex) void;
pub extern "c" fn clock_gettime(clock: c_int, ts: *Timespec) c_int;
pub extern "c" fn usleep(usec: c_uint) c_int;
pub extern "c" fn geteuid() u32;
pub extern "c" fn getenv(name: [*:0]const u8) ?[*:0]const u8;
pub extern "c" fn __errno_location() *c_int;
pub extern "c" fn signal(sig: c_int, handler: ?*const fn (c_int) callconv(.c) void) ?*const anyopaque;
pub extern "c" fn posix_spawn(pid: *c_int, path: [*:0]const u8, file_actions: ?*const SpawnFileActions, attr: ?*const anyopaque, argv: [*:null]const ?[*:0]const u8, envp: [*:null]const ?[*:0]const u8) c_int;
pub extern "c" fn waitpid(pid: c_int, status: *c_int, options: c_int) c_int;
pub extern "c" var environ: [*:null]?[*:0]u8;
// glibc's posix_spawn_file_actions_t on 64-bit Linux: two ints, a pointer, sixteen ints of padding (80 bytes)
pub const SpawnFileActions = extern struct {
    allocated: c_int = 0,
    used: c_int = 0,
    actions: ?*anyopaque = null,
    pad: [16]c_int = [_]c_int{0} ** 16,
};
pub extern "c" fn posix_spawn_file_actions_init(fa: *SpawnFileActions) c_int;
pub extern "c" fn posix_spawn_file_actions_destroy(fa: *SpawnFileActions) c_int;
pub extern "c" fn posix_spawn_file_actions_addopen(fa: *SpawnFileActions, fd: c_int, path: [*:0]const u8, flags: c_int, mode: c_uint) c_int;

pub fn errno() c_int {
    return __errno_location().*;
}

// sd-bus (libsystemd), sd-bus.h of systemd v262
pub extern "c" fn sd_bus_open_system(ret: *?*anyopaque) c_int;
pub extern "c" fn sd_bus_flush_close_unref(bus: ?*anyopaque) ?*anyopaque;
pub extern "c" fn sd_bus_error_free(e: *BusError) void;
pub extern "c" fn sd_bus_path_encode(prefix: [*:0]const u8, external_id: [*:0]const u8, ret_path: *?[*:0]u8) c_int;
pub extern "c" fn sd_bus_get_property_trivial(bus: *anyopaque, destination: [*:0]const u8, path: [*:0]const u8, interface: [*:0]const u8, member: [*:0]const u8, ret_error: *BusError, kind: u8, ret: *anyopaque) c_int;
pub extern "c" fn sd_bus_get_property_string(bus: *anyopaque, destination: [*:0]const u8, path: [*:0]const u8, interface: [*:0]const u8, member: [*:0]const u8, ret_error: *BusError, ret: *?[*:0]u8) c_int;
pub extern "c" fn sd_bus_get_property(bus: *anyopaque, destination: [*:0]const u8, path: [*:0]const u8, interface: [*:0]const u8, member: [*:0]const u8, ret_error: *BusError, reply: *?*anyopaque, kind: [*:0]const u8) c_int;
pub extern "c" fn sd_bus_set_property(bus: *anyopaque, destination: [*:0]const u8, path: [*:0]const u8, interface: [*:0]const u8, member: [*:0]const u8, ret_error: *BusError, kind: [*:0]const u8, ...) c_int;
pub extern "c" fn sd_bus_message_new_method_call(bus: *anyopaque, m: *?*anyopaque, destination: [*:0]const u8, path: [*:0]const u8, interface: [*:0]const u8, member: [*:0]const u8) c_int;
pub extern "c" fn sd_bus_message_open_container(m: *anyopaque, kind: u8, contents: [*:0]const u8) c_int;
pub extern "c" fn sd_bus_message_close_container(m: *anyopaque) c_int;
pub extern "c" fn sd_bus_message_append_basic(m: *anyopaque, kind: u8, p: *const anyopaque) c_int;
pub extern "c" fn sd_bus_message_append_array(m: *anyopaque, kind: u8, p: [*]const u8, size: usize) c_int;
pub extern "c" fn sd_bus_call(bus: *anyopaque, m: *anyopaque, usec: u64, ret_error: *BusError, reply: *?*anyopaque) c_int;
pub extern "c" fn sd_bus_message_unref(m: ?*anyopaque) ?*anyopaque;
pub extern "c" fn sd_bus_message_read_basic(m: *anyopaque, kind: u8, p: *anyopaque) c_int;
pub extern "c" fn sd_bus_message_read_array(m: *anyopaque, kind: u8, p: *?*const anyopaque, size: *usize) c_int;
pub extern "c" fn sd_bus_message_enter_container(m: *anyopaque, kind: u8, contents: ?[*:0]const u8) c_int;
pub extern "c" fn sd_bus_message_exit_container(m: *anyopaque) c_int;
pub extern "c" fn sd_bus_message_skip(m: *anyopaque, types: ?[*:0]const u8) c_int;
pub extern "c" fn sd_bus_message_peek_type(m: *anyopaque, kind: ?*u8, contents: ?*?[*:0]const u8) c_int;
pub const BusCallback = *const fn (m: ?*anyopaque, userdata: ?*anyopaque, ret_error: ?*anyopaque) callconv(.c) c_int;
pub extern "c" fn sd_bus_match_signal(bus: *anyopaque, ret: ?*?*anyopaque, sender: ?[*:0]const u8, path: ?[*:0]const u8, interface: ?[*:0]const u8, member: ?[*:0]const u8, callback: ?BusCallback, userdata: ?*anyopaque) c_int;
pub extern "c" fn sd_bus_process(bus: *anyopaque, r: ?*?*anyopaque) c_int;
pub extern "c" fn sd_bus_wait(bus: *anyopaque, timeout_usec: u64) c_int;
pub extern "c" fn sd_bus_slot_unref(slot: ?*anyopaque) ?*anyopaque;
pub extern "c" fn free(p: ?*anyopaque) void;

// libsparky-stereo-problems (sparky-stereo-problems.h): messages in the person's language, problems kept and cleared
pub const SSP_BOOT: c_int = 1;
pub extern "c" fn ssp_render(package: [*:0]const u8, message: [*:0]const u8, args: ?[*]const [*:0]const u8, nargs: c_int, lang: ?[*:0]const u8) ?[*:0]u8;
pub extern "c" fn ssp_keep(scope: c_int, package: [*:0]const u8, key: [*:0]const u8, message: [*:0]const u8, args: ?[*]const [*:0]const u8, nargs: c_int, details: ?[*:0]const u8) c_int;
pub extern "c" fn ssp_clear(scope: c_int, package: [*:0]const u8, key: [*:0]const u8) c_int;
pub extern "c" fn ssp_free(text: ?*anyopaque) void;
pub extern "c" fn ssp_error_en() ?[*:0]const u8;
