/*
    SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QString>

/**
 * The rig's switches: variables of KWin's environment that the edition's proof rig sets for its controls (its red rows,
 * its measurements, its state log). A person sets none of them. Each one that is set is named once in KWin's log when the
 * home loads, so a set switch is never silent.
 */
namespace RigSwitches
{
/// Whether @a name is one of the rig's switches.
bool known(const QString &name);
/// Names each set switch in KWin's log, with its value and what it changes.
void name();
}
