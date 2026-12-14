anthropic-agent-skills
Anthropic's public Agent Skills (https://github.com/anthropics/skills) as a package of the edition, unchanged from one commit,
for every AI partner program on the computer that reads skill folders (queue row 808).

Packaging by Daniel Ramos (Capitain Jack); the skills are Anthropic's, see debian/copyright.

What it holds
-------------
- /usr/share/anthropic-agent-skills/skills: the skills debian/skills.tsv marks "ship", byte for byte and with the modes the
  pinned commit gives them (debian/upstream-files.sha256; debian/skills-check.py refuses any other file or byte at build).
- /usr/share/anthropic-agent-skills/SOURCE: the repository, commit, tree and date, each shipped skill with its tree and
  licence, each skill left out with its reason.
- /usr/share/agent-skills/paths.d/anthropic-agent-skills.conf: "user /usr/share/anthropic-agent-skills/skills", read by the
  edition's skills engine (list, find, MCP) and by sparky-stereo-skills, which links the skills for each person at login.

The licence table comes first
-----------------------------
debian/skills.tsv has one row per skill folder of the repository: ship or leave, the licence as the skill's own files say it,
its git tree at the pin, and the reason (every bundled part with its licence from its own header). A skill is shipped only
when the skill and every part it bundles are under a free licence. A new commit with a skill the table does not name stops the
build ("a licence row comes first"). debian/copyright is written from the table (fonts: each family's own -OFL.txt, or its
name table's copyright record where the repository has no -OFL.txt).

Moving the pin
--------------
1. Read the new commit's tree: every skill's LICENSE.txt and license field, THIRD_PARTY_NOTICES.md, the README's statements,
   and every bundled part (fonts, schemas, archives, PDFs, HTML that loads code from elsewhere).
2. Update debian/skills.tsv, debian/pin (URL, COMMIT, TREE, DATE) and debian/upstream-files.sha256
   (`git ls-files -s skills/NAME`, the mode and the SHA-256 of each file of each shipped skill), and the changelog's version
   (0.0~gitYYYYMMDD.SHORT-1, the commit's date in UTC).
3. Build and prove as below; compare `dpkg-deb -c` with the published package and explain every line that changed.

Build
-----
OUT=dir [IMAGE=builder-image] ./build.sh
Step 1 clones the repository over HTTPS and refuses any commit or tree but the pin's; the original tarball is that commit's
`git archive`. Step 2 runs with no network: Lean Code's preparation (the skills are kept as authored), dpkg-buildpackage,
check-debs (the build record), lintian.

Depends
-------
sparky-stereo-skills (>= 0.3.0~dev20261214): the helper that links a set named in paths.d at login.
