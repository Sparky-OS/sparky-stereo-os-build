/*
    SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QByteArray>
#include <QString>
#include <QStringList>

/**
 * The home's problems in the person's store of the edition's problems engine (sparky-stereo-problems): kept until the
 * cause is over, shown by the session's notifier and the Problems page in the person's language, never drawn over the
 * view. The engine's library is loaded by its path, as KWin loads it; when it cannot be loaded or refuses, the journal
 * says so.
 */
namespace Problems
{
/// Keeps @a key of the home's package with @a message (a key of the package's language files) and its @a arguments
/// ("@KEY" names another message of the package); @a details, when given, is the engine's JSON object of details
/// (as `{"data":{"notify":false}}`, a record the notifier does not show).
bool keep(const QString &key, const QString &message, const QStringList &arguments, const QByteArray &details = QByteArray());
bool clear(const QString &key);
}
