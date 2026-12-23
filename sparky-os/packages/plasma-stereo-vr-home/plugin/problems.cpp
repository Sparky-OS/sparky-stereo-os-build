/*
    SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "problems.h"

#include <QLibrary>
#include <QLoggingCategory>

#include <vector>

#ifndef VRHOME_PROBLEMS_LIBRARY
#define VRHOME_PROBLEMS_LIBRARY "/usr/lib/x86_64-linux-gnu/sparky-stereo-problems/libsparky-stereo-problems.so.0"
#endif

Q_LOGGING_CATEGORY(VRHOME_PROBLEMS, "org.sparky.vrhome.problems", QtWarningMsg)

namespace
{
constexpr int PersonScope = 2; // SSP_PERSON
constexpr const char *Package = "plasma-stereo-vr-home";

QLibrary &library()
{
    static QLibrary library(QStringLiteral(VRHOME_PROBLEMS_LIBRARY));
    library.setLoadHints(QLibrary::PreventUnloadHint);
    return library;
}

QString lastError()
{
    using Error = const char *(*)();
    const auto error = reinterpret_cast<Error>(library().resolve("ssp_error_en"));
    return error && error() ? QString::fromUtf8(error()) : library().errorString();
}
}

bool Problems::keep(const QString &key, const QString &message, const QStringList &arguments, const QByteArray &details)
{
    using Keep = int (*)(int, const char *, const char *, const char *, const char *const *, int, const char *);
    const auto keepFunction = reinterpret_cast<Keep>(library().resolve("ssp_keep"));
    if (!keepFunction) {
        qCWarning(VRHOME_PROBLEMS) << "problems engine: cannot keep" << key << "-" << library().errorString();
        return false;
    }
    std::vector<QByteArray> storage;
    std::vector<const char *> args;
    for (const QString &argument : arguments) {
        storage.push_back(argument.toUtf8());
    }
    for (const QByteArray &argument : storage) {
        args.push_back(argument.constData());
    }
    const QByteArray keyBytes = key.toUtf8();
    const QByteArray messageBytes = message.toUtf8();
    const int result = keepFunction(PersonScope, Package, keyBytes.constData(), messageBytes.constData(), args.data(), int(args.size()),
                                    details.isEmpty() ? nullptr : details.constData());
    if (result != 0) {
        qCWarning(VRHOME_PROBLEMS) << "problems engine: keeping" << key << "failed:" << lastError();
        return false;
    }
    qCInfo(VRHOME_PROBLEMS) << "problems engine: kept" << key << message << arguments << (details.isEmpty() ? QByteArray() : details);
    return true;
}

bool Problems::clear(const QString &key)
{
    using Clear = int (*)(int, const char *, const char *);
    const auto clearFunction = reinterpret_cast<Clear>(library().resolve("ssp_clear"));
    if (!clearFunction) {
        qCWarning(VRHOME_PROBLEMS) << "problems engine: cannot clear" << key << "-" << library().errorString();
        return false;
    }
    const QByteArray keyBytes = key.toUtf8();
    const int result = clearFunction(PersonScope, Package, keyBytes.constData());
    if (result != 0) {
        qCWarning(VRHOME_PROBLEMS) << "problems engine: clearing" << key << "failed:" << lastError();
        return false;
    }
    qCInfo(VRHOME_PROBLEMS) << "problems engine: cleared" << key;
    return true;
}
