/*
    SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "laser.h"

#include <core/output.h>
#include <effect/effecthandler.h>
#include <input.h>
#include <pointer_input.h>
#include <workspace.h>

#include <QLoggingCategory>

#include <chrono>

Q_LOGGING_CATEGORY(VRHOME_LASER, "org.sparky.vrhome.laser", QtWarningMsg)

namespace
{
std::chrono::microseconds now()
{
    return std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now().time_since_epoch());
}
}

LaserDevice::LaserDevice(QObject *parent)
    : KWin::InputDevice(parent)
{
}

QString LaserDevice::name() const
{
    return QStringLiteral("Plasma Stereo VR Home laser");
}

bool LaserDevice::isEnabled() const
{
    return m_enabled;
}

void LaserDevice::setEnabled(bool enabled)
{
    m_enabled = enabled;
}

bool LaserDevice::isKeyboard() const { return false; }
bool LaserDevice::isPointer() const { return true; }
bool LaserDevice::isTouchpad() const { return false; }
bool LaserDevice::isTouch() const { return false; }
bool LaserDevice::isTabletTool() const { return false; }
bool LaserDevice::isTabletPad() const { return false; }
bool LaserDevice::isTabletModeSwitch() const { return false; }
bool LaserDevice::isLidSwitch() const { return false; }

LaserInput::LaserInput(QObject *parent)
    : QObject(parent)
{
}

LaserInput::~LaserInput()
{
    setCursorHidden(false);
    stop();
}

bool LaserInput::active() const
{
    return m_active;
}

void LaserInput::setActive(bool active)
{
    if (m_active == active) {
        return;
    }
    m_active = active;
    if (active) {
        start();
    } else {
        stop();
    }
    Q_EMIT activeChanged();
}

void LaserInput::start()
{
    KWin::InputRedirection *redirection = KWin::input();
    if (!redirection || !redirection->pointer()) {
        qCWarning(VRHOME_LASER) << "laser: KWin has no pointer input; the laser cannot move the pointer";
        return;
    }
    m_device = std::make_unique<LaserDevice>();
    redirection->addInputDevice(m_device.get());
    m_target = redirection->pointer()->pos();
    redirection->pointer()->setHoveredWindowFinder([this]() -> KWin::Window * {
        return m_window.data();
    });
    redirection->pointer()->setPositionLimiter([this](const QPointF &pos, const QPointF &delta, std::chrono::microseconds) {
        if (m_emitting) {
            return pos; // the laser's own motion: the ray's hit
        }
        // the person's mouse: it aims the laser or turns the body; the pointer goes where the ray then meets
        Q_EMIT relativeMotion(delta);
        return m_target;
    });
    qCInfo(VRHOME_LASER) << "laser: the pointer follows the ray (device" << m_device->name() << ")";
}

void LaserInput::stop()
{
    KWin::InputRedirection *redirection = KWin::input();
    if (!m_device || !redirection) {
        return;
    }
    if (redirection->pointer()) {
        redirection->pointer()->setHoveredWindowFinder({});
        redirection->pointer()->setPositionLimiter({});
    }
    redirection->removeInputDevice(m_device.get());
    m_device.reset();
    m_window.clear();
    if (redirection->pointer()) {
        redirection->pointer()->update();
    }
    qCInfo(VRHOME_LASER) << "laser: the pointer is the mouse's again";
}

bool LaserInput::cursorHidden() const
{
    return m_cursorHidden;
}

void LaserInput::setCursorHidden(bool hidden)
{
    if (m_cursorHidden == hidden || !KWin::effects) {
        return;
    }
    m_cursorHidden = hidden;
    if (hidden) {
        KWin::effects->hideCursor();
    } else {
        KWin::effects->showCursor();
    }
    Q_EMIT cursorHiddenChanged();
}

QPointF LaserInput::pointer() const
{
    KWin::InputRedirection *redirection = KWin::input();
    return redirection && redirection->pointer() ? redirection->pointer()->pos() : QPointF();
}

KWin::LogicalOutput *LaserInput::pointerOutput() const
{
    return KWin::workspace() ? KWin::workspace()->outputAt(pointer()) : nullptr;
}

void LaserInput::setTarget(const QPointF &global, KWin::Window *window)
{
    m_target = global;
    m_window = window;
}

void LaserInput::aimAt(const QPointF &global, KWin::Window *window)
{
    KWin::InputRedirection *redirection = KWin::input();
    if (!m_device || !redirection || !redirection->pointer()) {
        return;
    }
    const bool windowChanged = m_window.data() != window;
    setTarget(global, window);
    if (global != redirection->pointer()->pos()) {
        m_emitting = true;
        Q_EMIT m_device->pointerMotionAbsolute(global, now(), m_device.get());
        Q_EMIT m_device->pointerFrame(m_device.get());
        m_emitting = false;
        Q_EMIT pointerChanged();
    } else if (windowChanged) {
        redirection->pointer()->update();
    }
}
