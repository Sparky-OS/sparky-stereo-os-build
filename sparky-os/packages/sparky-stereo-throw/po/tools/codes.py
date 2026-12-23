#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
# For make-input.py: what the Throw's code can put into a sentence, read from the code: the sounds and codecs with their
# identifiers, the stream formats, the sounds a television names that a Throw cannot carry, the kinds of device, the 3D formats;
# and the translations of 0.4.8 (OLD), which still hold the sentences that left the table since. They are read from the repository's
# history, so make-input.py runs in a clone of it, not in the unpacked source package.
import gettext, os, re, subprocess, tempfile
OLD, OLD_VERSION = "37670bd18", "0.4.8"
Q = r'QStringLiteral\("([^"]+)"\)'
def text(R, f): return open(f"{R}/src/{f}", encoding="utf-8").read()
class Codes:
    def __init__(self, R):
        c = text(R, "codecs.cpp")
        body = lambda head: c.split(head, 1)[1].split("\n}\n", 1)[0]
        self.sound = dict(re.findall(r'\{QStringLiteral\("([^"]+)"\), QStringLiteral\("([^"]+)"\), QStringLiteral\("[^"]+"\), \d', body("sounds()\n{")))
        info = body("info(const QString &codec)\n{")
        self.codec = {}
        for ident, rest in re.findall(r'codec == QLatin1String\("(\w+)"\)(.*?)(?=codec == QLatin1String|// sound alone|\Z)', info, re.S):
            self.codec[ident] = re.search(Q + ", PipeWireBaseEncodedStream", rest)[1]
        self.format = set(re.findall(r'PipeWireBaseEncodedStream::\w+, ' + Q, info)) | set(re.findall(r"info\.format = " + Q, text(R, "daemon.cpp")))
        self.other = set(re.findall(r"addOther\(p, " + Q, text(R, "dlnasink.cpp")))
        self.kind = set(re.findall(r'"@info the kind of a device on the Throw page", "([^"]+)"', text(R, "daemon.cpp")))
        self.packing = set(re.findall(r'"@item a screen\'s 3D format, after a colon", "([^"]+)"', text(R, "outputformat.cpp")))
        assert len(self.sound) == 9 and len(self.codec) == 5 and self.format and self.other and self.kind and self.packing, vars(self)
def before(R, lang):
    """{(context, sentence): translation} of the catalogue of OLD"""
    if subprocess.run(["git", "-C", R, "cat-file", "-e", OLD], capture_output=True).returncode:
        raise SystemExit(f"FAIL {R}: the translations of {OLD_VERSION} are in the repository's history (commit {OLD}), which is not here: run this in a clone of it")
    top = subprocess.run(["git", "-C", R, "rev-parse", "--show-prefix"], capture_output=True, text=True, check=True).stdout.strip()
    po = subprocess.run(["git", "-C", R, "show", f"{OLD}:{top}po/{lang}/sparky-stereo-throw.po"], capture_output=True, check=True).stdout
    with tempfile.TemporaryDirectory() as d:
        open(d + "/x.po", "wb").write(po)
        subprocess.run(["msgfmt", "-o", d + "/x.mo", d + "/x.po"], check=True)
        cat = gettext.GNUTranslations(open(d + "/x.mo", "rb"))._catalog
    return {tuple(k.split("\x04", 1)): v for k, v in cat.items() if isinstance(k, str) and "\x04" in k}
if __name__ == "__main__":
    import sys
    for k, v in vars(Codes(sys.argv[1])).items(): print(k, v)
    print(len(before(sys.argv[1], "de")), "entries of", OLD_VERSION, "in German")
