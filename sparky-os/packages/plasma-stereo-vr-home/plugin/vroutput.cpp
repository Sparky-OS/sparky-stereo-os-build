/*
    SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "vroutput.h"

#include <core/backendoutput.h>
#include <core/output.h>
#include <scene/stereodepth.h>

#include <effect/effecthandler.h>

#include <QCryptographicHash>
#include <QLoggingCategory>

Q_LOGGING_CATEGORY(VRHOME, "org.sparky.vrhome", QtWarningMsg)

VrOutput::VrOutput(QObject *parent)
    : QObject(parent)
{
}

bool VrOutput::isHeadset(KWin::LogicalOutput *output) const
{
    return output && output->backendOutput() && output->backendOutput()->isSplitEyeDisplay();
}

bool VrOutput::hasEyes(KWin::LogicalOutput *output) const
{
    return output && output->hasStereoEyes();
}

qreal VrOutput::sunkLimit(KWin::LogicalOutput *output) const
{
    return output ? KWin::StereoDepth::sunkLimit(output) : 0;
}

qreal VrOutput::poppedLimit(KWin::LogicalOutput *output) const
{
    return output ? KWin::StereoDepth::poppedLimit(output) : 0;
}

QString VrOutput::name(KWin::LogicalOutput *output) const
{
    return output ? output->name() : QString();
}

void VrOutput::log(const QString &line) const
{
    qCInfo(VRHOME).noquote() << line;
}

QString VrOutput::poseIdOf(KWin::LogicalOutput *output) const
{
    if (!output) {
        return QString();
    }
    static const QString prefix = QStringLiteral("Virtual-");
    const QString name = output->name();
    if (!name.startsWith(prefix)) {
        return QString();
    }
    const QByteArray identity = name.mid(prefix.size()).toUtf8();
    return QString::fromLatin1(QCryptographicHash::hash(identity, QCryptographicHash::Sha256).left(16).toHex());
}

KWin::LogicalOutput *VrOutput::outputForPoseId(const QString &outputIdHex) const
{
    if (outputIdHex.size() != 32 || !KWin::effects) {
        return nullptr;
    }
    for (KWin::LogicalOutput *output : KWin::effects->screens()) {
        if (poseIdOf(output).compare(outputIdHex, Qt::CaseInsensitive) == 0) {
            return output;
        }
    }
    return nullptr;
}
