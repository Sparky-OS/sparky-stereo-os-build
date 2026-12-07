// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright 2026 Daniel Campos Ramos
// cr3-preview FILE...: asks libkdcraw for each file's embedded preview, as Dolphin's raw thumbnailer does
// (KDcraw::loadEmbeddedPreview), and prints one line per file: the extension list's version the library was built with,
// whether the extension is in rawFiles(), and the preview's size or "none". Exit 0 when every file gave a preview, 1 otherwise.
#include <KDCRAW/KDcraw>
#include <QCoreApplication>
#include <QFileInfo>
#include <QImage>
#include <cstdio>

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    const QStringList extensions = QString::fromUtf8(KDcrawIface::KDcraw::rawFiles()).split(QLatin1Char(' '), Qt::SkipEmptyParts);
    int missing = 0;
    for (const QString &path : app.arguments().mid(1)) {
        const QString ext = QStringLiteral("*.") + QFileInfo(path).suffix().toLower();
        QImage image;
        const bool ok = KDcrawIface::KDcraw::loadEmbeddedPreview(image, path);
        std::printf("%s\tlisted=%s\tpreview=%s\n", qPrintable(QFileInfo(path).fileName()), extensions.contains(ext) ? "yes" : "no",
                    ok ? qPrintable(QStringLiteral("%1x%2").arg(image.width()).arg(image.height())) : "none");
        missing += ok ? 0 : 1;
    }
    std::printf("rawFiles extensions: %lld\n", static_cast<long long>(extensions.size()));
    return missing ? 1 : 0;
}
