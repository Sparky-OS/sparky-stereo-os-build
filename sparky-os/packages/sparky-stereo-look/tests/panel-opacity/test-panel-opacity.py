#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/10
# Copyright 2026 under the GNU GPL3 License
"""The panel's opacity (queue row 685): every default layout of the edition's two looks makes its panels translucent,
the one-time update of Plasma's desktop shell sets translucent only where a panel's opacity was never set, and each
look's Plasma style lets the person choose the panel's opacity in its settings.

The update script runs under Node with stand-ins for Plasma's scripting (plasma-workspace 6.7.4,
shell/scripting/scriptengine_v1.cpp panels() and configFile(), shell/scripting/configgroup.cpp): ConfigFile(file,
group), ConfigFile(parent, group), keyList, writeEntry, and panels() with each panel's containment id. Run it in the
build image (it has nodejs): python3 tests/panel-opacity/test-panel-opacity.py [RECIPE_DIR] [KUBABBAR_DIR]."""
import configparser
import json
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
RECIPE = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else HERE.parents[1]
KUBABBAR = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 else RECIPE.parent / 'kubabbar-glass'
UPDATE = RECIPE / 'default/shell-updates/sparky-stereo-panel-translucent.js'
LAYOUTS = {
    'Sparky Stereo Oxygen': RECIPE / 'default/org.sparkystereo.desktop/contents/layouts/org.kde.plasma.desktop-layout.js',
    'Kubabbar Glass': KUBABBAR / 'share/plasma/look-and-feel/kubabbar-glass/contents/layouts/org.kde.plasma.desktop-layout.js',
    'Kubabbar Glass, menu bar': KUBABBAR / 'share/plasma/look-and-feel/kubabbar-glass-menubar/contents/layouts/org.kde.plasma.desktop-layout.js',
    'Kubabbar Glass 9': KUBABBAR / 'share/plasma/look-and-feel/kubabbar-glass-9/contents/layouts/org.kde.plasma.desktop-layout.js',
    'Kubabbar Glass 9, menu bar': KUBABBAR / 'share/plasma/look-and-feel/kubabbar-glass-9-menubar/contents/layouts/org.kde.plasma.desktop-layout.js',
}
STYLES = {
    'Sparky Stereo Oxygen': RECIPE / 'default/desktoptheme/sparky-stereo-oxygen/plasmarc',
    'Kubabbar Glass': KUBABBAR / 'share/plasma/desktoptheme/kubabbar-glass/plasmarc',
    'Kubabbar Glass 9': KUBABBAR / 'share/plasma/desktoptheme/kubabbar-glass-9/plasmarc',
    'Sparky black': RECIPE / 'sparkyblack/desktoptheme/plasmarc',
    'QPlatinum': RECIPE / 'qplatinum/desktoptheme/plasmarc',
}
# each global theme's defaults: the default for a panel whose opacity was never set, read by plasma-workspace
# 4:6.7.4-2+stereo3d17 ([Desktop][org.kde.plasma.desktop][Panel] Opacity); the Kubabbar looks also name the edition's
# desktop type and icon arrangement, as the main look does (rows 677 and 676)
KUBABBAR_LNF = {name: KUBABBAR / f'share/plasma/look-and-feel/{name}/contents/defaults'
                for name in ('kubabbar-glass', 'kubabbar-glass-menubar', 'kubabbar-glass-9', 'kubabbar-glass-9-menubar')}
DEFAULTS = {
    'Sparky Stereo Oxygen': RECIPE / 'default/org.sparkystereo.desktop/contents/defaults',
    'Sparky black': RECIPE / 'sparkyblack/defaults',
    'QPlatinum': RECIPE / 'qplatinum/org.sparkystereo.qplatinum/contents/defaults',
    **KUBABBAR_LNF,
}


def groups(path):
    """A KDE configuration file's groups ('[A][B]' as 'A][B'), each a dict of its keys."""
    out, group = {}, None
    for line in path.read_text().splitlines():
        line = line.strip()
        if line.startswith('[') and line.endswith(']'):
            group = line[1:-1]
            out.setdefault(group, {})
        elif group is not None and '=' in line and not line.startswith('#'):
            k, v = line.split('=', 1)
            out[group][k.strip()] = v.strip()
    return out

# Plasma's scripting, as far as the update script uses it; the account's plasmashellrc is a dict of group paths
HARNESS = r'''
const fs = require("fs");
const [script, state] = process.argv.slice(2);
const st = JSON.parse(fs.readFileSync(state, "utf8"));
const rc = st.plasmashellrc;  // {"PlasmaViews/Panel 2": {"panelOpacity": "0", ...}}
const written = [];
function ConfigFile(parent, group) {
    const path = typeof parent === "string" ? group : parent.__path + "/" + group;
    if (typeof parent === "string" && parent !== "plasmashellrc") throw new Error("unexpected file " + parent);
    return {
        __path: path,
        get keyList() { return Object.keys(rc[path] || {}); },
        readEntry(key) { return (rc[path] || {})[key]; },
        writeEntry(key, value) { (rc[path] = rc[path] || {})[key] = String(value); written.push([path, key, String(value)]); return true; },
    };
}
const names = ["adaptive", "opaque", "translucent"];
function panels() {
    return st.panels.map((id) => {
        const own = (rc["PlasmaViews/Panel " + id] || {}).panelOpacity;
        return { id: id, opacity: own !== undefined ? names[Number(own)] : (st.lookDefault || "adaptive") };
    });
}
eval(fs.readFileSync(script, "utf8"));
process.stdout.write(JSON.stringify({ plasmashellrc: rc, written: written }));
'''


def run_update(script, panels, rc, look='translucent'):
    node = shutil.which('node') or shutil.which('nodejs')
    if not node:
        raise RuntimeError('Node is needed to run the update script (the build image has nodejs)')
    with tempfile.TemporaryDirectory() as tmp:
        harness, state = Path(tmp, 'harness.js'), Path(tmp, 'state.json')
        harness.write_text(HARNESS)
        state.write_text(json.dumps({'panels': panels, 'plasmashellrc': rc, 'lookDefault': look}))
        out = subprocess.run([node, str(harness), str(script), str(state)], check=True, capture_output=True, text=True)
    return json.loads(out.stdout)


class UpdateScript(unittest.TestCase):
    def test_never_set_becomes_translucent(self):
        # an account made before this update: Plasma wrote the panel's sizes but never panelOpacity (Adaptive)
        r = run_update(UPDATE, [2], {'PlasmaViews/Panel 2': {'floating': '1', 'panelLengthMode': '0'}})
        self.assertEqual(r['plasmashellrc']['PlasmaViews/Panel 2']['panelOpacity'], '2')
        self.assertEqual(r['plasmashellrc']['PlasmaViews/Panel 2']['floating'], '1')

    def test_a_panel_with_no_group_yet(self):
        r = run_update(UPDATE, [5], {})
        self.assertEqual(r['written'], [['PlasmaViews/Panel 5', 'panelOpacity', '2']])

    def test_the_persons_choice_stays(self):
        for value in ('0', '1', '2'):  # Adaptive, Opaque, Translucent, each chosen
            r = run_update(UPDATE, [2], {'PlasmaViews/Panel 2': {'panelOpacity': value}})
            self.assertEqual(r['written'], [], value)
            self.assertEqual(r['plasmashellrc']['PlasmaViews/Panel 2']['panelOpacity'], value)

    def test_each_panel_on_its_own(self):
        # Kubabbar Glass' menu bar (chosen Opaque) and its dock (never set), a desktop's group untouched
        r = run_update(UPDATE, [3, 7], {'PlasmaViews/Panel 3': {'panelOpacity': '1'}, 'PlasmaViews/Panel 7': {'thickness': '64'}})
        self.assertEqual(r['written'], [['PlasmaViews/Panel 7', 'panelOpacity', '2']])

    def test_a_look_that_names_none_keeps_plasmas_own(self):
        # Breeze names no panel default: scripting reports adaptive for a panel never set, and nothing is written
        r = run_update(UPDATE, [2], {'PlasmaViews/Panel 2': {'floating': '1'}}, look=None)
        self.assertEqual(r['written'], [])
        self.assertNotIn('panelOpacity', r['plasmashellrc']['PlasmaViews/Panel 2'])

    def test_a_look_that_names_opaque(self):
        r = run_update(UPDATE, [2], {}, look='opaque')
        self.assertEqual(r['written'], [['PlasmaViews/Panel 2', 'panelOpacity', '1']])

    def test_no_panels(self):
        self.assertEqual(run_update(UPDATE, [], {})['written'], [])

    def test_the_control_without_the_check_fails(self):
        # the red side: a script that sets every panel would overwrite the person's Opaque
        with tempfile.TemporaryDirectory() as tmp:
            naive = Path(tmp, 'naive.js')
            naive.write_text(re.sub(r'if \(view\.keyList\.indexOf\("panelOpacity"\) === -1\) \{\s*var mode = all\[i\]\.opacity;',
                                    'if (true) { var mode = "translucent";', UPDATE.read_text()))
            self.assertNotEqual(naive.read_text(), UPDATE.read_text())
            r = run_update(naive, [2], {'PlasmaViews/Panel 2': {'panelOpacity': '1'}})
            self.assertEqual(r['plasmashellrc']['PlasmaViews/Panel 2']['panelOpacity'], '2')


class Layouts(unittest.TestCase):
    def test_every_layout_makes_its_panels_translucent(self):
        for name, path in LAYOUTS.items():
            js = path.read_text()
            made = re.findall(r'var (\w+) = new Panel', js)
            if 'loadTemplate(' in js:
                # a template's panels are set through panels() after it is loaded
                self.assertRegex(js, r'loadTemplate\([^)]*\)[\s\S]*panels\(\)[\s\S]*\.opacity = "translucent"', name)
            self.assertTrue(made or 'loadTemplate(' in js, name)
            for var in made:
                self.assertIn(f'{var}.opacity = "translucent"', js, f'{name}: {var}')
            self.assertNotRegex(js, r'\.opacity = "(adaptive|opaque)"', name)


class Defaults(unittest.TestCase):
    def test_every_look_names_the_panel_default(self):
        for name, path in DEFAULTS.items():
            self.assertEqual(groups(path).get('Desktop][org.kde.plasma.desktop][Panel', {}).get('Opacity'), 'translucent', name)

    def test_kubabbar_desktops_as_the_main_look(self):
        main = groups(DEFAULTS['Sparky Stereo Oxygen'])
        for name, path in KUBABBAR_LNF.items():
            g = groups(path)
            self.assertEqual(g.get('Desktop][org.kde.plasma.desktop', {}).get('WallpaperPlugin'),
                             main['Desktop][org.kde.plasma.desktop']['WallpaperPlugin'], name)
            self.assertEqual(g.get('Desktop][org.kde.plasma.desktop][General', {}).get('arrangement'),
                             main['Desktop][org.kde.plasma.desktop][General']['arrangement'], name)

    def test_no_layout_names_a_wallpaper_type(self):
        # the defaults name it once; a layout that names one undoes it for that look (Breeze's named Plasma's Image)
        for name, path in LAYOUTS.items():
            self.assertNotRegex(path.read_text(), r'\.wallpaperPlugin\s*=', name)


class SerializedLayout(unittest.TestCase):
    # Sparky black's layout is serialized; Plasma's loader writes Adaptive for a panel that names no opacity
    FIXTURE = '''var plasma = getApiVersion(1);

var layout = {
    "desktops": [
        {
            "config": {
            },
            "wallpaperPlugin": "org.kde.slideshow"
        }
    ],
    "panels": [
        {
            "alignment": "left",
            "applets": [
                {
                    "config": {
                    },
                    "plugin": "org.kde.plasma.kickoff"
                }
            ],
            "hiding": "normal",
            "location": "bottom",
            "offset": 0
        }
    ],
    "serializationFormatVersion": "1"
}
;

plasma.loadSerializedLayout(layout);
'''

    def test_the_panel_names_the_looks_opacity(self):
        helper = RECIPE / 'sparkyblack/layout-panel-opacity.py'
        with tempfile.TemporaryDirectory() as tmp:
            f = Path(tmp, 'layout.js')
            f.write_text(self.FIXTURE)
            subprocess.run([sys.executable, str(helper), str(f)], check=True, capture_output=True)
            out = f.read_text()
            removed = [l for l in self.FIXTURE.splitlines() if l not in out.splitlines()]
            self.assertEqual(removed, ['            "offset": 0'])
            self.assertIn('            "offset": 0,\n            "opacity": "translucent"\n        }', out)
            subprocess.run([sys.executable, str(helper), str(f)], check=True, capture_output=True)
            self.assertEqual(f.read_text(), out)


class Styles(unittest.TestCase):
    def test_the_person_can_choose_the_opacity(self):
        # libplasma 6.7.4 (src/plasma/private/theme_p.cpp, processAdaptiveTransparencySettings) reads the style's plasmarc:
        # without [AdaptiveTransparency] enabled=true the panel is always translucent and its settings' Opacity is off
        for name, path in STYLES.items():
            cp = configparser.ConfigParser(interpolation=None)
            cp.read_string(path.read_text())
            self.assertEqual(cp.get('AdaptiveTransparency', 'enabled', fallback='false'), 'true', name)


if __name__ == '__main__':
    unittest.main(argv=[sys.argv[0], '-v'])
