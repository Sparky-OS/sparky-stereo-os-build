#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build the shared UI and journal catalogues from the ten authored columns."""

import csv
import json
from pathlib import Path
import re
import sys
from xml.etree import ElementTree as ET


LANGUAGES = ("en", "pl", "pt_BR", "fr", "de", "es", "ja", "ko", "zh_CN", "zh_TW")
LOCAL = {
    "LOCAL1": "measurement-error",
    "LOCAL2": "slow-boot-notice",
    "LOCAL3": "slow-unit-notice",
    "LOCAL4": "drive-notice",
    "LOCAL5": "title",
    "LOCAL6": "failed-unit",
}


def main():
    source, output = map(Path, sys.argv[1:])
    with (source / "messages.tsv").open(encoding="utf-8", newline="") as data:
        table = csv.DictReader(data, delimiter="\t")
        if table.fieldnames != ["key", *LANGUAGES]:
            raise ValueError("language list differs")
        messages = {lang: {} for lang in LANGUAGES}
        for row in table:
            key = row["key"]
            if key in messages["en"] or None in row or not all(row[lang] for lang in LANGUAGES):
                raise ValueError(f"invalid vocabulary row {key}")
            expected = sorted(re.findall(r"%[1-9s]", row["en"]))
            for lang in LANGUAGES:
                if sorted(re.findall(r"%[1-9s]", row[lang])) != expected:
                    raise ValueError(f"placeholder mismatch for {key}: {lang}")
                messages[lang][key] = row[lang]
    for folder in ("messages", "lang"):
        (output / folder).mkdir(parents=True, exist_ok=True)
    metadata = {
        "KPlugin": {"Icon": "system-reboot"},
        "X-KDE-System-Settings-Parent-Category": "hardware",
        "X-KDE-Weight": 70,
        "X-KDE-Keywords": "boot,startup,timing,history",
    }
    policy = ET.parse(source / "polkit/org.sparkylinux.sparkystereo.boot-analysis.policy")
    action = policy.getroot().find("action")
    for lang, catalogue in messages.items():
        (output / "messages" / f"{lang}.json").write_text(json.dumps(catalogue, ensure_ascii=False), encoding="utf-8")
        (output / "lang" / lang).write_text(
            "".join(key + '="' + catalogue[value].replace("%1", "%s").replace('"', '\\"') + '"\n'
                    for key, value in LOCAL.items()),
            encoding="utf-8",
        )
        suffix = "" if lang == "en" else f"[{lang}]"
        metadata["KPlugin"]["Name" + suffix] = catalogue["title"]
        metadata["KPlugin"]["Description" + suffix] = catalogue["description"]
        if lang != "en":
            for tag, key in (("description", "repair"), ("message", "authorization")):
                element = ET.SubElement(action, tag, {"{http://www.w3.org/XML/1998/namespace}lang": lang})
                element.text = catalogue[key]
    (output / "kcm_sparkystereo_boot.json").write_text(json.dumps(metadata, ensure_ascii=False), encoding="utf-8")
    policy.write(output / "org.sparkylinux.sparkystereo.boot-analysis.policy", encoding="utf-8", xml_declaration=True)


if __name__ == "__main__":
    main()
