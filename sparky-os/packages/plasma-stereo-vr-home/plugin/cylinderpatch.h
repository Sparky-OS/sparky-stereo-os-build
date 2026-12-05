/*
    SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#pragma once

#include <QQuick3DGeometry>
#include <QRectF>

/**
 * A window's rectangle of the desktop drawn on a cylinder around the head (vertical axis through the head, centimetres,
 * the head at y = headHeight). Desktop x turns into an angle (pxPerRadian pixels a radian, x growing to the right turns
 * the point to the right), desktop y into the tangent of the elevation (pxPerRadian pixels per unit), each measured from
 * an anchor: the desktop point (anchorX, anchorY) stands at yaw anchorYaw (radians, positive to the left) and
 * tangent anchorTangent. So every window keeps its place and size of the desktop, whatever its radius.
 * Texture coordinates run across textureRect (the frame's part of the window's texture, 0 to 1 from its top left; the
 * whole texture by default), v = 1 at the texture's top as on Qt Quick 3D's own meshes.
 */
class CylinderPatch : public QQuick3DGeometry
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QRectF rect READ rect WRITE setRect NOTIFY changed)
    Q_PROPERTY(qreal radius READ radius WRITE setRadius NOTIFY changed)
    Q_PROPERTY(qreal pxPerRadian READ pxPerRadian WRITE setPxPerRadian NOTIFY changed)
    Q_PROPERTY(qreal anchorX READ anchorX WRITE setAnchorX NOTIFY changed)
    Q_PROPERTY(qreal anchorY READ anchorY WRITE setAnchorY NOTIFY changed)
    Q_PROPERTY(qreal anchorYaw READ anchorYaw WRITE setAnchorYaw NOTIFY changed)
    Q_PROPERTY(qreal anchorTangent READ anchorTangent WRITE setAnchorTangent NOTIFY changed)
    Q_PROPERTY(qreal headHeight READ headHeight WRITE setHeadHeight NOTIFY changed)
    Q_PROPERTY(QRectF textureRect READ textureRect WRITE setTextureRect NOTIFY changed)

public:
    explicit CylinderPatch(QQuick3DObject *parent = nullptr);

    QRectF rect() const { return m_rect; }
    void setRect(const QRectF &rect);
    qreal radius() const { return m_radius; }
    void setRadius(qreal radius);
    qreal pxPerRadian() const { return m_pxPerRadian; }
    void setPxPerRadian(qreal value);
    qreal anchorX() const { return m_anchorX; }
    void setAnchorX(qreal value);
    qreal anchorY() const { return m_anchorY; }
    void setAnchorY(qreal value);
    qreal anchorYaw() const { return m_anchorYaw; }
    void setAnchorYaw(qreal value);
    qreal anchorTangent() const { return m_anchorTangent; }
    void setAnchorTangent(qreal value);
    qreal headHeight() const { return m_headHeight; }
    void setHeadHeight(qreal value);
    QRectF textureRect() const { return m_textureRect; }
    void setTextureRect(const QRectF &rect);

Q_SIGNALS:
    void changed();

private:
    void setValue(qreal &member, qreal value);
    void rebuild();

    QRectF m_rect;
    qreal m_radius = 200;
    qreal m_pxPerRadian = 1000;
    qreal m_anchorX = 0;
    qreal m_anchorY = 0;
    qreal m_anchorYaw = 0;
    qreal m_anchorTangent = 0;
    qreal m_headHeight = 160;
    QRectF m_textureRect{0, 0, 1, 1};
};
