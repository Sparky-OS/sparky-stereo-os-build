# Wi-Fi frames before a connection: the row 1019 kit

Scripts that measure, without a kernel build or a restart, why a Wi-Fi card's frames sent before a connection go unanswered (authentication as a client, an access point's replies), first written for a MediaTek MT7922 (mt7921e).
`kit/` runs on the machine with the card, as root, and refuses to start unless `MAIN_SESSION_RUNS_THIS=1`; every change it makes is journalled under `/run/mt1019-kit` and undone by `kit/restore-all.sh`.
`tools/` builds the proof guest (`guest-build.sh`), runs one proof scenario in it (`guest-run.sh SCRATCH SCENARIO`), builds an mt76 module set against the published headers (`build-set.sh`), and lays out the attempts of a past run with what came before each (`attempt-context.py kernel.txt --windows windows.tsv`).
Start with `kit/README.md`; the recipe and the traps are in the skill drivers, page "A Wi-Fi card that receives but is not answered".
