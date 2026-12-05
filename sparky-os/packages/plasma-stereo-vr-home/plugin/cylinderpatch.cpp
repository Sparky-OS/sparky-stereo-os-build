/*
    SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "cylinderpatch.h"

#include <QVector3D>

#include <cmath>

CylinderPatch::CylinderPatch(QQuick3DObject *parent)
    : QQuick3DGeometry(parent)
{
    rebuild();
}

void CylinderPatch::setValue(qreal &member, qreal value)
{
    if (member != value) {
        member = value;
        rebuild();
        Q_EMIT changed();
    }
}

void CylinderPatch::setRect(const QRectF &rect)
{
    if (m_rect != rect) {
        m_rect = rect;
        rebuild();
        Q_EMIT changed();
    }
}

void CylinderPatch::setTextureRect(const QRectF &rect)
{
    if (m_textureRect != rect) {
        m_textureRect = rect;
        rebuild();
        Q_EMIT changed();
    }
}

void CylinderPatch::setRadius(qreal radius) { setValue(m_radius, radius); }
void CylinderPatch::setPxPerRadian(qreal value) { setValue(m_pxPerRadian, value); }
void CylinderPatch::setAnchorX(qreal value) { setValue(m_anchorX, value); }
void CylinderPatch::setAnchorY(qreal value) { setValue(m_anchorY, value); }
void CylinderPatch::setAnchorYaw(qreal value) { setValue(m_anchorYaw, value); }
void CylinderPatch::setAnchorTangent(qreal value) { setValue(m_anchorTangent, value); }
void CylinderPatch::setHeadHeight(qreal value) { setValue(m_headHeight, value); }

void CylinderPatch::rebuild()
{
    clear();
    if (m_rect.width() <= 0 || m_rect.height() <= 0 || m_radius <= 0 || m_pxPerRadian <= 0) {
        update();
        return;
    }
    // one column every 8 pixels of the desktop (at most a quarter of a degree at the default scale), at least one;
    // rows are straight on a cylinder, so the two edges are enough
    const int columns = std::max(1, int(std::ceil(m_rect.width() / 8.0)));
    struct Vertex {
        float x, y, z;
        float nx, ny, nz;
        float u, v;
    };
    QByteArray vertices;
    vertices.resize(sizeof(Vertex) * (columns + 1) * 2);
    auto *out = reinterpret_cast<Vertex *>(vertices.data());
    const qreal top = m_anchorTangent - (m_rect.top() - m_anchorY) / m_pxPerRadian;
    const qreal bottom = m_anchorTangent - (m_rect.bottom() - m_anchorY) / m_pxPerRadian;
    QVector3D minimum(1e9, 1e9, 1e9);
    QVector3D maximum(-1e9, -1e9, -1e9);
    for (int i = 0; i <= columns; ++i) {
        const qreal u = qreal(i) / columns;
        const qreal x = m_rect.left() + u * m_rect.width();
        const qreal yaw = m_anchorYaw - (x - m_anchorX) / m_pxPerRadian;
        const float px = float(-m_radius * std::sin(yaw));
        const float pz = float(-m_radius * std::cos(yaw));
        const float nx = float(std::sin(yaw));
        const float nz = float(std::cos(yaw));
        for (int row = 0; row < 2; ++row) {
            const qreal tangent = row == 0 ? top : bottom;
            const float py = float(m_headHeight + m_radius * tangent);
            const float tu = float(m_textureRect.x() + u * m_textureRect.width());
            const float tv = float(1 - (m_textureRect.y() + row * m_textureRect.height()));
            *out++ = Vertex{px, py, pz, nx, 0, nz, tu, tv};
            minimum = QVector3D(std::min(minimum.x(), px), std::min(minimum.y(), py), std::min(minimum.z(), pz));
            maximum = QVector3D(std::max(maximum.x(), px), std::max(maximum.y(), py), std::max(maximum.z(), pz));
        }
    }
    QByteArray indices;
    indices.resize(sizeof(quint32) * columns * 6);
    auto *index = reinterpret_cast<quint32 *>(indices.data());
    for (int i = 0; i < columns; ++i) {
        const quint32 a = i * 2, b = i * 2 + 1, c = i * 2 + 2, d = i * 2 + 3;
        *index++ = a; *index++ = b; *index++ = c;
        *index++ = c; *index++ = b; *index++ = d;
    }
    setStride(sizeof(Vertex));
    setPrimitiveType(QQuick3DGeometry::PrimitiveType::Triangles);
    addAttribute(QQuick3DGeometry::Attribute::PositionSemantic, 0, QQuick3DGeometry::Attribute::F32Type);
    addAttribute(QQuick3DGeometry::Attribute::NormalSemantic, 12, QQuick3DGeometry::Attribute::F32Type);
    addAttribute(QQuick3DGeometry::Attribute::TexCoord0Semantic, 24, QQuick3DGeometry::Attribute::F32Type);
    addAttribute(QQuick3DGeometry::Attribute::IndexSemantic, 0, QQuick3DGeometry::Attribute::U32Type);
    setVertexData(vertices);
    setIndexData(indices);
    setBounds(minimum, maximum);
    update();
}
