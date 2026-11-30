// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

// Its own executable for pkexec (the polkit action org.sparkylinux.sparkystereo.hotspot.start): the same program, with
// a grammar of start and stop only (main.zig's restricted entry), so a person's session starts the hotspot as root
// without a password window and can do nothing else through it.
pub const pkexec_entry = true;
pub const main = @import("main.zig").main;
