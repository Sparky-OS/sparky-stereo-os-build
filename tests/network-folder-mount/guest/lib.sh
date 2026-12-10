# Row 681: sourced by command-channel scripts in the guest. P runs a command as the person in their session's bus;
# S starts a program in the person's graphical session (the user manager carries the session's environment).
P() { runuser -u person -- env XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus \
	WAYLAND_DISPLAY=wayland-0 HOME=/home/person "$@"; }
S() { systemd-run --user -M person@ --collect --quiet "$@"; }
now() { date -u +%FT%T.%3NZ; }
