# Where the guide's ten pages and seventeen figures come from

The files here are the edition's own work on queue row 907, joined by a script that takes each text and figure from its own source file and stops when one is missing.
The package turns each Markdown file into one HTML page at build time and installs the figure files once, for all ten pages (`debian/guide.py`).
Nothing in these files is edited in the recipe: a fault in the text is fixed at its source and the files are made again.

| File | Origin |
| --- | --- |
| `guide.en.md` | the English guide as tried against the program (2026-12-18), with ten sentences made clearer and the seventeen figures placed (row 907e, 2026-12-20), and two sentences corrected after trying them in this build (the preview does not play video, and only a `.360` file is unwrapped; 2026-12-23), which the nine translations still carry |
| `guide.de.md`, `guide.es.md`, `guide.fr.md`, `guide.ja.md`, `guide.ko.md`, `guide.pt-BR.md`, `guide.zh-CN.md`, `guide.zh-TW.md` | the translations read by a second partner (row 907b, 2026-12-18), with the same ten sentences brought in step and the figures at the English page's places (row 907e) |
| `guide.pl.md` | the Polish translation of row 907b, corrected for the controls the program shows in Polish and for the sentence about the interface's language (row 907d, 2026-12-19), then as above, with the examples menu's two entries as a Polish session shows them |
| `graphics/*.svg` | ten wordless drawings keyed by numerals, one file for every language (row 907e; approved by Daniel, 2026-12-20) |
| `pictures/*` | captures of an English session of the program, made for this guide; `07-result-in-3d.pns` is a full side-by-side pair, left eye first, marked by PNG's `sTER` chunk |
| `captions.json`, `pictures.json` | the caption and the alternative text of every figure in the ten languages |
| `bold-phrases.json` | the bolded phrases of each page that are no control of the program; every other bolded name is checked against the program's catalog |

`SHA256SUMS` holds the sum of each file, and `debian/guide.py check` fails the build when one differs.

The method is Andrey Lebrov's, adapted in our own words, with his video linked in each page's Credits.
The program's own steps were checked against Olli Huttunen's three-part tutorial, also linked there.
The drawings, their captions and the clearer sentences are the work of an AI partner, Gemini 4 Neon, reviewed by the edition.
The pages carry exactly four outside addresses, the four credit links in `allowed-links.txt`; the check fails the build on any other.
The title of each page is the label of the program's entry (`src/i18n/catalog/Guide.h` of the fork): the check fails when they differ.
