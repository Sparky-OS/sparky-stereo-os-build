/*
    SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <core/inputdevice.h>
#include <window.h>

#include <QObject>
#include <QPointF>
#include <QPointer>
#include <QQmlEngine>

#include <memory>

/// The laser's input device: a pointer of KWin's own, so its motion goes through KWin's input pipeline.
class LaserDevice : public KWin::InputDevice
{
    Q_OBJECT

public:
    explicit LaserDevice(QObject *parent = nullptr);

    QString name() const override;
    bool isEnabled() const override;
    void setEnabled(bool enabled) override;
    bool isKeyboard() const override;
    bool isPointer() const override;
    bool isTouchpad() const override;
    bool isTouch() const override;
    bool isTabletTool() const override;
    bool isTabletPad() const override;
    bool isTabletModeSwitch() const override;
    bool isLidSwitch() const override;

private:
    bool m_enabled = true;
};

/**
 * The laser is KWin's own pointer. While active, the point the ray meets is the pointer's place: the head turning moves
 * the pointer through the laser's input device (KWin's input pipeline, so focus, raise, decorations, drags and the wheel
 * follow KWin's rules and the person's settings), the window the ray meets is the hovered window (KWin's hovered window
 * finder), and the mouse's own motion does not move the pointer: it is handed to the home as relativeMotion, which aims
 * the laser or turns the body, and the pointer goes where the ray then meets (KWin's pointer position limiter).
 * Buttons and the wheel of every device go their usual way, to the hovered window at the pointer's place.
 */
class LaserInput : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(bool cursorHidden READ cursorHidden WRITE setCursorHidden NOTIFY cursorHiddenChanged)
    Q_PROPERTY(QPointF pointer READ pointer NOTIFY pointerChanged)

public:
    explicit LaserInput(QObject *parent = nullptr);
    ~LaserInput() override;

    bool active() const;
    void setActive(bool active);
    bool cursorHidden() const;
    void setCursorHidden(bool hidden);
    QPointF pointer() const;

    /// The ray meets @a window at @a global (desktop coordinates), or nothing (a null window): the pointer goes there
    /// through the laser's device.
    Q_INVOKABLE void aimAt(const QPointF &global, KWin::Window *window);
    /// The same, without moving the pointer now: for relativeMotion's handler, whose return the limiter gives KWin.
    Q_INVOKABLE void setTarget(const QPointF &global, KWin::Window *window);
    /// The output holding the pointer.
    Q_INVOKABLE KWin::LogicalOutput *pointerOutput() const;

Q_SIGNALS:
    void activeChanged();
    void cursorHiddenChanged();
    void pointerChanged();
    /// The mouse (or any device of the person) moved by @a delta, accelerated, in pixels. Emitted from inside KWin's
    /// pointer handling: the handler sets the new target with setTarget() and must not move the pointer itself.
    void relativeMotion(const QPointF &delta);

private:
    void start();
    void stop();

    bool m_active = false;
    bool m_cursorHidden = false;
    bool m_emitting = false;
    QPointF m_target;
    QPointer<KWin::Window> m_window;
    std::unique_ptr<LaserDevice> m_device;
};
