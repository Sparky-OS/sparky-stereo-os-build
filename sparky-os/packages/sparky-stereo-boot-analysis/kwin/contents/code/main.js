// SPDX-License-Identifier: GPL-3.0-or-later
// Observe the window lifecycle exported by KWin. The collector uses the journal clock.
const desktops = new Map();
const panels = new Map();
const splash = new Set();
let recorded = false;
let greeterRecorded = false;

function publish() {
    if (!recorded && !splash.size && [...desktops.values()].some(output => [...panels.values()].includes(output))) {
        recorded = true;
        print("SPARKY_BOOT_READY");
    }
}

function add(window) {
    const app = String(window.resourceClass);
    const id = String(window.internalId);
    if (app === "ksplashqml") {
        splash.add(id);
    }
    if (app === "plasmashell" || app === "org.kde.plasmashell") {
        if (window.desktopWindow) {
            desktops.set(id, window.output?.name);
        }
        if (window.dock) {
            panels.set(id, window.output?.name);
        }
    }
    if (!greeterRecorded && (app === "plasma-login-greeter" || app.endsWith(".plasma-login-greeter"))) {
        greeterRecorded = true;
        print("SPARKY_BOOT_GREETER");
    }
    publish();
}

workspace.windowAdded.connect(add);
workspace.windowRemoved.connect(window => {
    const id = String(window.internalId);
    desktops.delete(id);
    panels.delete(id);
    if (splash.delete(id) && !splash.size) {
        print("SPARKY_BOOT_SPLASH_GONE");
    }
    publish();
});
workspace.windowList().forEach(add);
