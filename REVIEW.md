# What a review of this repository checks

For a person or an AI partner reviewing a change to the edition's build recipes (Claude Code's `/code-review` follows this file from the default branch).
Report what would go wrong on a person's machine or in a publication round, with file and line. Leave out style that a check already decides.

## Every recipe

- **The source is named.** A recipe that takes an outside source names its commit or its release file with a checksum and refuses anything else; a work tree's current checkout is never a source.
- **A carried patch says where it comes from.** A DEP-3 header with `Origin`, the author's name as the project's own records give it, `Applied-Upstream` or `Forwarded`; upstream's own commit is carried in place of a private rewrite when one exists.
- **We do not leak a person's contact into our files.** An address we learned from a mail, a list or a tracker is never written into a recipe, a header we compose or a comment. What an author published in their own work is carried as they wrote it: their sign-off lines, the copyright lines of the files their patch adds, a licence text's own lines.
- **The version sorts above every generation** of that source: the published one, the staged ones and the round preparations.
- **A dependency a feature needs is a Depends.** A Recommends that drops the feature for everyone is a finding; a new or dropped dependency is said in the change.
- **A successor loses nothing unexplained.** The file list of the new package against the one it replaces, every line that left with its reason.
- **A pointer moves only with its subject.** A submodule pointer or a pin changed by a commit about something else is a finding.

## Behaviour

- **The stereo contract.** A program's edition build hands the compositor two complete eye pictures side by side, left first, each at its own resolution, declared once; it builds and offers no other output module and never stretches an eye; a program that renders its own scene has no eye swap; no program scales the person's depth limits by its own size.
- **No silent fallback.** A step that cannot do what it is for stops and tells the person what failed and what to do; a different path is a choice the person makes.
- **A default is decided, and stays changeable.** A default the change sets names the design it follows; nothing a person could do before is removed to make a default work.
- **The person's files and settings are theirs.** A maintainer script or a first-login step never rewrites a file the person changed; a one-time move leaves a mark and runs once.
- **Every string in the ten languages** the edition ships, placeholders kept.
- **An update is never slowed:** no job cap or nice on a build that runs at update time.

## Proof

- A fix has a row that fails on the published package and passes on the new one.
- A stereo claim is two captured eyes with a measured shift and a flat control; a claim about limits moves when the limits are doubled.
- A stage is a source closure: the `.dsc`, every file it names, the buildinfo, the changes and a clean build record, with sums.

## Never

- A review does not post, comment or push. Findings go to the person who asked.
