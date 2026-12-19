# Where the guide's ten pages come from

The Markdown files here are copied, unchanged, from the edition's own work on queue row 907.
The package turns each into one self-contained HTML page at build time (`debian/guide.py`).
Nothing in these files is edited in the recipe: a fault in the text is fixed at its source and the files are copied again.

| File | Origin | SHA-256 |
| --- | --- | --- |
| `guide.en.md` | the English guide as tried against the program (queue row 907, `tried/guide.en.md`, accepted 2026-12-18) | `8b7a41f95bca29ba398d84a726355574bf1d5c248847d501eeb573de7ec9995d` |
| `guide.de.md`, `guide.es.md`, `guide.fr.md`, `guide.ja.md`, `guide.ko.md`, `guide.pt-BR.md`, `guide.zh-CN.md`, `guide.zh-TW.md` | eight translations of the same guide, read by a second partner (queue row 907b, `reviewed/`, 2026-12-18) | see `SHA256SUMS` |
| `guide.pl.md` | the Polish translation of row 907b, corrected for the three controls the program shows in Polish and for the sentence about the interface's language (queue row 907d, `reviewed/guide.pl.md`, 2026-12-19) | see `SHA256SUMS` |

The method is Andrey Lebrov's, adapted in our own words, with his video linked in each page's Credits.
The program's own steps were checked against Olli Huttunen's three-part tutorial, also linked there.
The pages carry exactly four outside addresses, the four credit links in `allowed-links.txt`; `debian/guide.py check` fails the build on any other.
The title of each page is the label of the program's entry (`src/i18n/catalog/Guide.h` of the fork): the check fails when they differ.
