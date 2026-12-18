#!/bin/bash
# Created by Paweł "pavroo" Pijanowski and Daniel Ramos (Capitain Jack) 2026/11/03
# Copyright 2026 under the GNU GPL3 License
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${OUT:?Set OUT}
SOURCE=${APTUS_SOURCE:-$HERE/../../sparky-aptus-stereo-appcenter}
VERSION=0.1.30+lc1
PACKAGE=sparky-aptus-stereo-appcenter
mkdir -p "$OUT"
WORK=$(mktemp -d "$OUT/.aptus-stereo.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
D=$WORK/$PACKAGE
mkdir -p "$D/DEBIAN" "$D/usr/lib/$PACKAGE" "$D/usr/share/sparky/$PACKAGE" "$D/usr/share/doc/$PACKAGE" "$D/usr/bin" "$D/usr/share/applications" "$D/usr/share/polkit-1/actions"
python3 "$HERE/../../../tools/copy-recipe.py" "$SOURCE/stereo" "$WORK/source"
install -m755 "$WORK/source/appcenter" "$D/usr/lib/$PACKAGE/appcenter"
install -m755 "$WORK/source/handler" "$D/usr/lib/$PACKAGE/handler"
install -m644 "$WORK/source/ATTRIBUTIONS.md" "$D/usr/lib/$PACKAGE/ATTRIBUTIONS.md"
install -m644 "$WORK/source/catalogue.py" "$WORK/source/catalogue.json" "$D/usr/lib/$PACKAGE/"
python3 -BI - "$WORK/source" "$D/usr/share/sparky/$PACKAGE/downloads" <<'PYTHON'
import json, sys
from pathlib import Path
source, destination = map(Path, sys.argv[1:])
sys.path.insert(0, str(source))
from catalogue import download_records
download_records(json.loads((source / 'catalogue.json').read_text()), destination)
PYTHON
install -Dm755 "$WORK/source/actions/entry" "$D/usr/lib/$PACKAGE/actions/entry"
install -m644 "$WORK/source/packageuri.py" "$D/usr/lib/$PACKAGE/packageuri.py"
install -m644 "$WORK/source/packagepages.py" "$D/usr/lib/$PACKAGE/packagepages.py"
install -m644 "$WORK/source/common.py" "$D/usr/lib/$PACKAGE/common.py"
install -m644 "$WORK/source/appimage.py" "$D/usr/lib/$PACKAGE/appimage.py"
install -m644 "$WORK/source/vendortree.py" "$D/usr/lib/$PACKAGE/vendortree.py"
install -d -m755 "$D/usr/lib/$PACKAGE/vendor"
install -m644 "$WORK/source/vendor/"*.json "$D/usr/lib/$PACKAGE/vendor/"
install -m644 "$WORK/source/tools.py" "$D/usr/lib/$PACKAGE/tools.py"
install -m644 "$WORK/source/storelink.py" "$D/usr/lib/$PACKAGE/storelink.py"
install -m644 "$WORK/source/makers.py" "$D/usr/lib/$PACKAGE/makers.py"
install -m644 "$WORK/source/signeddeb.py" "$D/usr/lib/$PACKAGE/signeddeb.py"
install -m644 "$WORK/source/npmtree.py" "$D/usr/lib/$PACKAGE/npmtree.py"
install -m644 "$WORK/source/receitajar.py" "$D/usr/lib/$PACKAGE/receitajar.py"
install -m755 "$WORK/source/main-entry" "$D/usr/lib/$PACKAGE/main-entry"
install -m644 "$WORK/source/mainpages.py" "$WORK/source/main-entries.json" "$D/usr/lib/$PACKAGE/"
python3 "$HERE/../../../tools/copy-recipe.py" "$SOURCE/9" "$WORK/main-source"
python3 "$WORK/source/package_main.py" "$WORK/main-source" "$D"
install -Dm755 "$WORK/source/actions/zram" "$D/usr/lib/$PACKAGE/actions/zram"
install -m644 "$WORK/source/lang/"*.json "$D/usr/share/sparky/$PACKAGE/"
mkdir -p "$D/usr/share/sparky/$PACKAGE/install-downloads"
for code in en pl pt_BR fr de ja ko zh_CN zh_TW; do
    ln -s "/usr/share/sparky/sparky-stereo-apt/install-downloads/$code.json" "$D/usr/share/sparky/$PACKAGE/install-downloads/$code.json"
done
install -m644 "$HERE/../sparky-stereo-apt/install-downloads/lang/es.json" "$D/usr/share/sparky/$PACKAGE/install-downloads/es.json"
printf '#!/bin/sh\nexec /usr/lib/sparky-aptus-stereo-appcenter/appcenter "$@"\n' > "$D/usr/bin/$PACKAGE"
chmod 755 "$D/usr/bin/$PACKAGE"
cat > "$D/usr/share/applications/sparky-aptus-stereo-package.desktop" <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=Stereo APTus
NoDisplay=true
Exec=/usr/bin/sparky-aptus-stereo-appcenter --open-package %u
Icon=system-software-install
Terminal=false
MimeType=x-scheme-handler/aptus;
EOF
install -m644 "$HERE/copyright" "$D/usr/share/doc/$PACKAGE/copyright"
install -m644 "$HERE/README.md" "$HERE/CHANGELOG" "$WORK/source/ATTRIBUTIONS.md" "$D/usr/share/doc/$PACKAGE/"
sparky-stereo-problems catalog "$PACKAGE" "$WORK/source/lang" "$D/usr/lib/systemd/catalog" --subject LOCAL1
python3 - "$WORK/source/lang" "$D" <<'PY'
from pathlib import Path
import json, sys
from xml.sax.saxutils import escape
lang, root = map(Path,sys.argv[1:])
texts={p.stem:json.loads(p.read_text()) for p in lang.glob('*.json')}
desktop='[Desktop Entry]\nVersion=1.0\nType=Application\nName=Stereo APTus\nExec=pkexec /usr/bin/sparky-aptus-stereo-appcenter\nIcon=system-software-install\nTerminal=false\nCategories=System;PackageManager;\n'
for code,d in sorted(texts.items()): desktop+=f'Comment[{code}]={d["categories"]}\n'
(root/'usr/share/applications/sparky-aptus-stereo-appcenter.desktop').write_text(desktop)
policy='<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE policyconfig PUBLIC "-//freedesktop//DTD PolicyKit Policy Configuration 1.0//EN" "http://www.freedesktop.org/standards/PolicyKit/1/policyconfig.dtd">\n<policyconfig>\n'
for key,path,gui in [('launch','/usr/bin/sparky-aptus-stereo-appcenter',True),('zram','/usr/lib/sparky-aptus-stereo-appcenter/actions/zram',False),('entry','/usr/lib/sparky-aptus-stereo-appcenter/actions/entry',False)]:
    authorization = "authorization" if key == "zram" else "entry_authorization"
    policy+=f'<action id="org.sparkylinux.sparkystereo.aptus.{key}"><description>Stereo APTus</description><message>{escape(texts["en"][authorization])}</message>'
    for code,d in sorted(texts.items()): policy+=f'<message xml:lang="{code}">{escape(d[authorization])}</message>'
    policy+='<defaults><allow_any>no</allow_any><allow_inactive>auth_admin</allow_inactive><allow_active>auth_admin</allow_active></defaults>'
    policy+=f'<annotate key="org.freedesktop.policykit.exec.path">{path}</annotate>'
    if gui: policy+='<annotate key="org.freedesktop.policykit.exec.allow_gui">true</annotate>'
    policy+='</action>\n'
policy+='</policyconfig>\n'
(root/'usr/share/polkit-1/actions/org.sparkylinux.sparkystereo.aptus.policy').write_text(policy)
PY
cat > "$D/DEBIAN/control" <<EOF
Package: $PACKAGE
Version: $VERSION
Architecture: all
Maintainer: Daniel Ramos (Capitain Jack) <Capitain_Jack@yahoo.com>
Depends: sparky-aptus-appcenter, sparky-stereo-apt (>= 20261104.3~sparky9~0), python3, python3-apt, curl, sparky-stereo-hardware, apt, dpkg, systemd, udev, kmod, pkexec, yad, sparky-stereo-problems (>= 0.1.1)
Section: admin
Priority: optional
Homepage: https://sparkylinux.org
Description: Stereo APTus choices beside SparkyLinux AppCenter
 Offers edition programs, VR, verified vendor downloads, Hardware Setup
 and the compressed RAM swap opt-in above the original AppCenter categories.
EOF
cat > "$D/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = remove ] && command -v sparky-stereo-problems >/dev/null 2>&1; then
    sparky-stereo-problems clear --all sparky-aptus-stereo-appcenter
fi
if [ "$1" = purge ]; then
    # which tools each entry brought (tools.py); the tools themselves are apt's
    rm -rf /var/lib/sparky-aptus-stereo-appcenter
fi
EOF
chmod 755 "$D/DEBIAN/postrm"
package_epoch=${SOURCE_DATE_EPOCH:-$(python3 "$HERE/../../repo/reproducible.py" epoch "$HERE")}
python3 "$HERE/../../repo/reproducible.py" normalize "$package_epoch" "$D"
(cd "$D" && find usr -type f -print0 | sort -z | xargs -0 md5sum > DEBIAN/md5sums)
PYTHONPATH="$HERE/../..${PYTHONPATH:+:$PYTHONPATH}" python3 -m lean.standalone "$D" "$OUT" --authoring "$HERE" --build-dependency sparky-stereo-problems
