# Sourced by the export and build steps to verify the same git archive: the git ref archived, the upstream version it
# gives, the commit and tree that ref must name and the SHA-256 of `git archive REF`.
case "$name" in
    plasma-widget-panel-colorizer)
        ref=v8.3.0
        upstream=8.3.0
        commit=5219ce67e1d40aca7089c6a00486b1c474461150
        tree=d6b2a984bf01907b27c436041b6abdefa45d7edc
        digest=29bce34ff76b8716a67cd6cbb511c12c636928586f7a27710160ef054e9eb78a ;;
    plasma-widget-radioglobe)
        # rcspam's main after his v0.3.1 tag (7d14d04, README changes only) with the Marble globe in files of its own:
        # branch marble-globe of the edition's clone of rcspam/radioglobe (row 818), the commit prepared for his review
        ref=8ffcee251d3335305f4700f18faec6948929004d
        upstream=0.3.1+git20261214.8ffcee2
        commit=8ffcee251d3335305f4700f18faec6948929004d
        tree=41c80ef6ed65e976f668d2678109a555b651efa8
        digest=ff0ee5d60e6abe9fa4d219ac5bc5b6022d3fc77be4add8cecad688d17efbadee ;;
    *) echo "Unknown applet: $name" >&2; exit 2 ;;
esac
