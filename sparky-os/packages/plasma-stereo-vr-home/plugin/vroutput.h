/*
    SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <core/output.h>

#include <QObject>
#include <QQmlEngine>


/**
 * What the home reads of an output: whether it is a headset (a split-eye display), and its depth limits, the
 * person's limits built on that display (Stereo KWin's StereoDepth: the same numbers the desktop and the OpenXR
 * runtime use), in pixels of a view 1920 wide.
 */
class VrOutput : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    explicit VrOutput(QObject *parent = nullptr);

    Q_INVOKABLE bool isHeadset(KWin::LogicalOutput *output) const;
    Q_INVOKABLE bool hasEyes(KWin::LogicalOutput *output) const;
    Q_INVOKABLE qreal sunkLimit(KWin::LogicalOutput *output) const;
    Q_INVOKABLE qreal poppedLimit(KWin::LogicalOutput *output) const;
    Q_INVOKABLE QString name(KWin::LogicalOutput *output) const;
    /// The output a pose source belongs to: its register record names the output by the first 16 bytes of the
    /// SHA-256 of the panel's identity (KRdp's PanelSessionService), and KWin names the panel's output "Virtual-"
    /// followed by that identity. Null when no output matches; @a outputIdHex is 32 hexadecimal digits.
    Q_INVOKABLE KWin::LogicalOutput *outputForPoseId(const QString &outputIdHex) const;
    /// Every output's name with the pose id it would carry (the proofs' log).
    Q_INVOKABLE QString poseIdOf(KWin::LogicalOutput *output) const;
    Q_INVOKABLE void log(const QString &line) const;
};
