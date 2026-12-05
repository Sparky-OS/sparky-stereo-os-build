/*
    SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <core/output.h>
#include <window.h>

#include <QAbstractListModel>
#include <QHash>
#include <QPointer>
#include <QQmlEngine>
#include <QRectF>
#include <QTimer>
#include <QVariantMap>
#include <QVector3D>

/**
 * Where the desktop's windows stand around the head. The desktop is drawn on a cylinder around the head: the centre of
 * the person's main screen (the first output of KWin's order that does not show the home, or the first of all when
 * every output shows it) straight ahead at the head's height, the other outputs' windows at their places beside it,
 * pxPerRadian pixels of the desktop a radian of yaw to the right, and the same pixels per unit of the elevation's
 * tangent downwards. So every window is a screen at its own place and size of the desktop, and its menus, tooltips and
 * dialogs stand at their own place on it. Each window is drawn on its own cylinder, the window above another a
 * layerStep nearer, so a window's transients stand in front of it. The launcher's windows (KRunner, an applet's
 * pop-up) stand in front of the person instead: the yaw and tangent of the view when they appear, their transients
 * with them.
 */
class HomeLayout : public QAbstractListModel
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QList<KWin::LogicalOutput *> homeScreens READ homeScreens WRITE setHomeScreens NOTIFY homeScreensChanged)
    Q_PROPERTY(qreal radius READ radius WRITE setRadius NOTIFY parametersChanged)
    Q_PROPERTY(qreal layerStep READ layerStep WRITE setLayerStep NOTIFY parametersChanged)
    Q_PROPERTY(qreal pxPerRadian READ pxPerRadian WRITE setPxPerRadian NOTIFY parametersChanged)
    Q_PROPERTY(qreal headHeight READ headHeight WRITE setHeadHeight NOTIFY parametersChanged)
    Q_PROPERTY(qreal viewYaw READ viewYaw WRITE setViewYaw NOTIFY viewChanged)
    Q_PROPERTY(qreal viewPitch READ viewPitch WRITE setViewPitch NOTIFY viewChanged)
    Q_PROPERTY(QRectF desktop READ desktop NOTIFY layoutChanged)
    Q_PROPERTY(bool running READ running WRITE setRunning NOTIFY runningChanged)

public:
    enum Roles {
        WindowRole = Qt::UserRole + 1,
        RectRole,
        RadiusRole,
        AnchorXRole,
        AnchorYRole,
        AnchorYawRole,
        AnchorTangentRole,
        TwoViewsRole,
        InFrontRole,
        TextureRectRole,
    };

    explicit HomeLayout(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QList<KWin::LogicalOutput *> homeScreens() const { return m_homeScreens; }
    void setHomeScreens(const QList<KWin::LogicalOutput *> &screens);
    qreal radius() const { return m_radius; }
    void setRadius(qreal value);
    qreal layerStep() const { return m_layerStep; }
    void setLayerStep(qreal value);
    qreal pxPerRadian() const { return m_pxPerRadian; }
    void setPxPerRadian(qreal value);
    qreal headHeight() const { return m_headHeight; }
    void setHeadHeight(qreal value);
    qreal viewYaw() const { return m_viewYaw; }
    void setViewYaw(qreal value);
    qreal viewPitch() const { return m_viewPitch; }
    void setViewPitch(qreal value);
    QRectF desktop() const { return m_desktop; }
    bool running() const { return m_running; }
    void setRunning(bool running);

    /**
     * The first window the ray from @a origin along @a direction (centimetres, the room's frame) meets, front to back:
     * { hit, window, global (the desktop point), scene (the point in the room), distance }; hit false when it meets none.
     */
    Q_INVOKABLE QVariantMap cast(const QVector3D &origin, const QVector3D &direction) const;
    /// The room's point that shows @a global of @a window (on the window's own cylinder).
    Q_INVOKABLE QVector3D scenePoint(KWin::Window *window, const QPointF &global) const;
    /// The desktop point straight along a ray from the head's axis at @a yaw (radians, to the left) and @a tangent of
    /// the elevation, on the desktop's own cylinder.
    Q_INVOKABLE QPointF desktopPoint(qreal yaw, qreal tangent) const;
    /// Whether the window's surface declares two views (stereo content).
    Q_INVOKABLE bool declaresTwoViews(KWin::Window *window) const;
    /// Whether KWin's environment sets @a name, one of the rig's switches (rigswitches.h); any other name is refused.
    Q_INVOKABLE bool environment(const QString &name) const;
    /// The number KWin's environment gives @a name, one of the rig's switches, or @a fallback.
    Q_INVOKABLE qreal environmentNumber(const QString &name, qreal fallback) const;
    Q_INVOKABLE void log(const QString &line) const;

Q_SIGNALS:
    void homeScreensChanged();
    void parametersChanged();
    void viewChanged();
    void layoutChanged();
    void runningChanged();

private:
    struct Entry {
        QPointer<KWin::Window> window;
        QRectF rect;
        // the frame's part of the window's texture, which holds its visible geometry (shadow included), 0 to 1 from
        // the top left
        QRectF textureRect{0, 0, 1, 1};
        qreal radius = 0;
        qreal anchorX = 0;
        qreal anchorY = 0;
        qreal anchorYaw = 0;
        qreal anchorTangent = 0;
        bool twoViews = false;
        bool inFront = false;
        int order = 0;
    };
    struct Anchor {
        qreal x, y, yaw, tangent;
    };
    void schedule();
    void rebuild();
    void watch(KWin::Window *window);
    bool shown(KWin::Window *window) const;
    bool standsInFront(KWin::Window *window) const;
    KWin::Window *root(KWin::Window *window) const;

    QList<KWin::LogicalOutput *> m_homeScreens;
    qreal m_radius = 200;
    qreal m_layerStep = 0.005;
    qreal m_pxPerRadian = 1000;
    qreal m_headHeight = 160;
    qreal m_viewYaw = 0;
    qreal m_viewPitch = 0;
    QRectF m_desktop;
    bool m_running = false;
    QList<Entry> m_entries;
    QHash<KWin::Window *, Anchor> m_inFront;
    QList<QPointer<KWin::Window>> m_watched;
    QTimer m_timer;
};
