# SPDX-License-Identifier: GPL-2.0-only
"""The upstream Linux tags the edition's kernel may be built from, and the version strings each one gives.

A tag is accepted only with the commit it was verified to point to (the tag's signature checked with its signer's key
and the commit compared with git.kernel.org): Linus Torvalds's, ABAF11C65A2970B130ABE3C479BE3E4300411886, for mainline
tags, and Greg Kroah-Hartman's, 647F28654894E3BD457199BE38DBBDC86092693E, for the stable releases of the stable tree.
The rule is build-deb.sh's: v7.3-rc6 gives 7.3.0-rc6 (uname -r) and 7.3.0~rc6 (Debian), v7.3 gives 7.3.0, v7.3.1 gives 7.3.1, v7.3.4 gives 7.3.4, v7.3.7 gives 7.3.7, v7.4 gives 7.4.0, v7.4-rc5 gives 7.4.0-rc5 and 7.4.0~rc5.
"""
import re

PINNED = {
    'v7.3-rc6': 'a90ee4305c4a5df72c11b31dacfdc76e00fcf78a',  # builds 9 to 12
    'v7.3': 'c03c1a14507dfaf8b856c2608f9ac216021fc222',  # build 13 (tag object 091b06388b11, 2026-10-18)
    'v7.3.1': '79a907609d53d5cd645b42c11550d295d43abf99',  # builds 14 to 17 (stable, tag object dfc1145bbaa1, 2026-10-30)
    'v7.3.4': '7595a62d45ee1a2297eafa5f2ef5d0a45142d84d',  # build 18 (stable, tag object 8310b43a724c, 2026-11-10)
    'v7.3.7': 'c75c928bb4af01748aa107d9fb254e7ac79c49a9',  # build 19 on (stable, tag object e1447e1265ee, 2026-11-30)
    'v7.4-rc5': 'fe6ff8d5d675c01793b9f051d16055dd4aa75244',  # the candidate the series was ported on (tag object c8cbaa094f4f, 2026-11-29)
    'v7.4': '87b69755cfd30f028f8f8822a7f1ea88036f7d88',  # build 20 on (mainline, tag object bff023e2cc93, 2026-12-20)
}
CURRENT = 'v7.4'


def versions(tag):
    """Return (kernel version, Debian upstream version) for a pinned tag."""
    if tag not in PINNED:
        raise ValueError(f'{tag} is not a pinned upstream tag')
    match = re.fullmatch(r'v(\d+)\.(\d+)(?:\.(\d+))?(?:-(rc\d+))?', tag)
    kernel = f'{match[1]}.{match[2]}.{match[3] or 0}'
    if match[4]:
        return kernel + '-' + match[4], kernel + '~' + match[4]
    return kernel, kernel
