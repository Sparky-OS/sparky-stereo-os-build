#!/usr/bin/env python3
"""debian/rules for the repeated first-stage subject, run by dpkg-buildpackage --rules-file.

dpkg-buildpackage passes no make variables, so the subject's bootstrap flags are given here;
the targets dpkg-buildpackage names follow them.
"""
import os
import sys

FLAGS = 'RUSTBUILD_FLAGS=--stage 1 --config debian/config.toml --on-fail env compiler library'
os.execvp('make', ['make', '-f', 'debian/rules', FLAGS, *sys.argv[1:]])
