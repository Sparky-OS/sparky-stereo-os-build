#!/usr/bin/env python3
# Created by Daniel Ramos (Capitain Jack) 2026/12/10
# Copyright 2026 under the GNU GPL3 License
"""layout-panel-opacity.py LAYOUT_JS [OPACITY]: give each panel of a serialized Plasma layout that names no opacity the
look's own (default translucent), as the edition's other layouts set it (queue row 685).

Plasma's serialized-layout loader (plasma-workspace shell/scripting/scriptengine_v1.cpp, loadSerializedLayout) calls
setOpacity with the panel's "opacity" entry even when the entry is missing, and an undefined value becomes Adaptive,
written into the panel's key, so the look's default for panels never applies. Sparky black's layout (Daniel Ramos,
2019) names none. One line is added to each such panel ("opacity" after "offset", the keys' order); the file is otherwise
left byte for byte, and the result is parsed back: every panel names the opacity and nothing else changed, or the
script stops and says why."""
import json
import re
import sys

path = sys.argv[1]
opacity = sys.argv[2] if len(sys.argv) > 2 else "translucent"
src = open(path, encoding="utf-8").read()
pattern = re.compile(r"(var layout = )(\{.*\})(\s*;\s*\n\s*plasma\.loadSerializedLayout\(layout\);)", re.S)
m = pattern.search(src)
if not m:
    sys.exit(f"{path}: no serialized layout (var layout = {{...}}; plasma.loadSerializedLayout(layout);)")
before = json.loads(m.group(2))
need = [i for i, p in enumerate(before.get("panels", [])) if "opacity" not in p]
if not need:
    print(f"{path}: every panel names its opacity already")
    sys.exit(0)
# the panels' part of the text: each panel object ends with its "offset" entry, then its closing brace one level out
head = m.group(2)
panels_at = head.index('"panels"')
tail, count = re.subn(r'("offset": [^,\n]+)\n(\s*)\}',
                      lambda mm: f'{mm.group(1)},\n{mm.group(2)}    "opacity": {json.dumps(opacity)}\n{mm.group(2)}}}',
                      head[panels_at:])
new_obj_text = head[:panels_at] + tail
after = json.loads(new_obj_text)
expected = json.loads(m.group(2))
for i in need:
    expected["panels"][i]["opacity"] = opacity
if after != expected or count != len(need):
    sys.exit(f"{path}: the opacity could not be added to {len(need)} panel(s) alone ({count} edited); the file is left")
open(path, "w", encoding="utf-8").write(src[:m.start(2)] + new_obj_text + src[m.end(2):])
print(f"{path}: {len(need)} panel(s) given opacity {opacity}")
