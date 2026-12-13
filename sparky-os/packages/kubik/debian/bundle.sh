#!/bin/bash
set -euo pipefail
mkdir -p tray/contents/code
bundle() { esbuild "$1" --bundle --target=es2017 --outfile="$2" "${@:3}"; }
bundle src/main.ts .build/kubik.js --format=iife --global-name=Kubik
node tools/embed.mjs .build/kubik.js src/qml/Kubik.qml package/contents/ui/Kubik.qml
bundle src/effect/main.ts effect/contents/code/main.js --format=iife
bundle src/tray/logic.ts .build/tray.mjs --format=esm
node tools/qmljs.mjs .build/tray.mjs KubikTray tray/contents/code/logic.js
node tools/embed.mjs tray/contents/code/logic.js src/qml/Tray.qml tray/contents/ui/Tray.qml KubikTray
cp ../scripts/sys.sh tray/contents/code/
bundle src/manager/logic.ts .build/manager.mjs --format=esm
node tools/qmljs.mjs .build/manager.mjs KubikManager manager/logic.js
for po in tray/po/*.po; do
    lang=$(basename "$po" .po)
    folder=tray/contents/locale/$lang/LC_MESSAGES
    mkdir -p "$folder"
    msgfmt --check-format -o "$folder/plasma_applet_io.github.dionatansimioni.kubik.mo" "$po"
done
