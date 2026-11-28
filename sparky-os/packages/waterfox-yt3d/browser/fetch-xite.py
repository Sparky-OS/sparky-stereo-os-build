#!/usr/bin/env python3
# SPDX-License-Identifier: MPL-2.0
"""Prepare the independently versioned X_ITE source component."""

import argparse
import base64
import hashlib
import io
import json
from pathlib import Path
import tarfile
import urllib.request

VERSION = "16.7.1"
COMMIT = "b08a60c7a6b80396f47151d9387a5c50bef733c0"
RELEASE = (
    f"https://registry.npmjs.org/x_ite/-/x_ite-{VERSION}.tgz",
    "5083d51e662f5d69a7b960c7d2a5e928729b555a4c7e4bb2152bc11b9fd9015e",
)
SOURCE = (
    f"https://codeload.github.com/create3000/x_ite/tar.gz/{COMMIT}",
    "e19282183d9608c07746d02201e70d4e894b3fd300bd1595bf572766070495fb",
)
RUNTIME_PACKAGES = (
    "@create3000/libgif", "@khronosgroup/gltf-interactivity-engine", "ammojs",
    "apng-js", "CharLS.js", "dicom-parser", "draco3d", "fast-xml-parser",
    "gl-matrix", "jpeg-js", "jpeg-lossless-decoder-js", "libtess", "meshoptimizer",
    "mikktspace", "nurbs", "OpenJPEG.js", "opentype.js", "woff2-encoder",
)
EXTERNAL_NOTICES = (
    ("ammojs/LICENSE-upstream", "kripken/ammo.js", "0fe05a5cb47214779a6c0c445971e3e37e942a0f"),
    ("draco3d/LICENSE-upstream", "google/draco", "30109545483a9b9889532c2bd5254c6fee4eb121"),
    ("GaussianSplats3D/LICENSE", "mkkellogg/GaussianSplats3D", "6370ba2d8eab2956c2fd997d7b5d16470c790b99"),
    ("KTX-Software/LICENSE.md", "KhronosGroup/KTX-Software", "a5369f636753ed024a318db817f9ce1e35097c07"),
    ("material-design-icons/LICENSE", "google/material-design-icons", "7a4a3ea2424c09fbe48d455aed1eaa94d9124835"),
    ("glTF-Sample-Viewer/LICENSE.md", "KhronosGroup/glTF-Sample-Viewer", "d645695673349e3947e8e5ae42332d0ac3164cd7"),
)
NOTICE_PREFIXES = ("copying", "license", "licence", "notice", "ofl")


def archive(url, expected_sha256=None, integrity=None):
    with urllib.request.urlopen(url, timeout=60) as response:
        data = response.read()
    if expected_sha256 and hashlib.sha256(data).hexdigest() != expected_sha256:
        raise ValueError(f"SHA-256 differs for {url}")
    if integrity:
        algorithm, digest = integrity.split("-", 1)
        if hashlib.new(algorithm, data).digest() != base64.b64decode(digest):
            raise ValueError(f"Registry integrity differs for {url}")
    return tarfile.open(fileobj=io.BytesIO(data), mode="r:gz")


def copy_files(source, destination, include):
    names = []
    for member in source.getmembers():
        relative = Path(member.name.split("/", 1)[-1])
        if not member.isfile() or not include(relative):
            continue
        if relative.is_absolute() or ".." in relative.parts:
            raise ValueError(f"Unexpected file name {member.name}")
        target = destination / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        with source.extractfile(member) as stream:
            target.write_bytes(stream.read())
        names.append(relative.as_posix())
    return names


def is_source(path):
    return path.parts[0] in {"src", "build"} or path.name in {
        "LICENSE.md", "package.json", "package-lock.json", "webpack.config.js",
    }


def is_release(path):
    if path.as_posix() in {"dist/LICENSE.md", "dist/x_ite.min.mjs", "dist/x_ite.css"}:
        return True
    if path.parts[:2] != ("dist", "assets"):
        return False
    if path.parts[2] == "components":
        return path.name.endswith(".min.js")
    return True


def main(destination):
    destination.mkdir(parents=True, exist_ok=False)
    with archive(*SOURCE) as source, archive(*RELEASE) as release:
        sources = copy_files(source, destination, is_source)
        runtime = copy_files(release, destination, is_release)
        license_texts = copy_files(
            release, destination,
            lambda path: path.parts[0] == "LICENSES" and "CC-BY-NC" not in path.name,
        )
    lock = json.loads((destination / "package-lock.json").read_text())["packages"]
    notices = destination / "NOTICES"
    notices.mkdir()
    dependencies = []
    for name in RUNTIME_PACKAGES:
        package = lock[f"node_modules/{name}"]
        subdir = notices / name.replace("/", "__")
        with archive(package["resolved"], integrity=package["integrity"]) as source:
            files = copy_files(
                source, subdir, lambda path: len(path.parts) == 1
                and path.name.lower().startswith(NOTICE_PREFIXES),
            )
            if not files:
                include = lambda path: len(path.parts) == 1 and path.name.lower().startswith("readme")
                files = copy_files(source, subdir, include)
        dependencies.append({"name": name, "version": package["version"],
                             "url": package["resolved"], "notices": files})
    supplemental = {}
    for path, project, digest in EXTERNAL_NOTICES:
        url = f"https://api.github.com/repos/{project}/git/blobs/{digest}"
        with urllib.request.urlopen(url, timeout=60) as response:
            data = base64.b64decode(json.load(response)["content"])
        if hashlib.sha1(f"blob {len(data)}\0".encode() + data).hexdigest() != digest:
            raise ValueError(f"Git blob identity differs for {url}")
        notice = notices / path
        notice.parent.mkdir(parents=True, exist_ok=True)
        notice.write_bytes(data)
        supplemental[path] = {"source": url, "sha256": hashlib.sha256(data).hexdigest()}
    manifest = {
        "version": VERSION, "commit": COMMIT, "source": SOURCE, "npm": RELEASE,
        "files": {path: hashlib.sha256((destination / path).read_bytes()).hexdigest()
                  for path in sorted(set(sources + runtime + license_texts))},
        "notices": dependencies,
        "supplementalNotices": supplemental,
    }
    (destination / "SOURCE.xite.json").write_text(json.dumps(manifest, indent=2) + "\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    main(parser.parse_args().destination)
