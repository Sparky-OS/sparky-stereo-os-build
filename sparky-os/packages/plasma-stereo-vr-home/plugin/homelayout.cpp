/*
    SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include "homelayout.h"
#include "rigswitches.h"

#include <scene/surfaceitem.h>
#include <scene/windowitem.h>
#include <virtualdesktops.h>
#include <workspace.h>

#include <QLoggingCategory>

#include <cmath>

Q_LOGGING_CATEGORY(VRHOME_LAYOUT, "org.sparky.vrhome", QtWarningMsg)

namespace
{
qreal wrap(qreal angle)
{
    while (angle > M_PI) {
        angle -= 2 * M_PI;
    }
    while (angle <= -M_PI) {
        angle += 2 * M_PI;
    }
    return angle;
}
}

HomeLayout::HomeLayout(QObject *parent)
    : QAbstractListModel(parent)
{
    RigSwitches::name(); // a set switch is never silent: named once each time the home loads
    m_timer.setSingleShot(true);
    m_timer.setInterval(0);
    connect(&m_timer, &QTimer::timeout, this, &HomeLayout::rebuild);
    if (KWin::Workspace *workspace = KWin::workspace()) {
        connect(workspace, &KWin::Workspace::stackingOrderChanged, this, &HomeLayout::schedule);
        connect(workspace, &KWin::Workspace::windowAdded, this, &HomeLayout::schedule);
        connect(workspace, &KWin::Workspace::windowRemoved, this, &HomeLayout::schedule);
        connect(workspace, &KWin::Workspace::outputsChanged, this, &HomeLayout::schedule);
        connect(workspace, &KWin::Workspace::outputOrderChanged, this, &HomeLayout::schedule);
    }
    connect(KWin::VirtualDesktopManager::self(), &KWin::VirtualDesktopManager::currentChanged, this, &HomeLayout::schedule);
}

int HomeLayout::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : m_entries.count();
}

QVariant HomeLayout::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_entries.count()) {
        return {};
    }
    const Entry &entry = m_entries[index.row()];
    switch (role) {
    case WindowRole:
        return QVariant::fromValue(entry.window.data());
    case RectRole:
        return entry.rect;
    case RadiusRole:
        return entry.radius;
    case AnchorXRole:
        return entry.anchorX;
    case AnchorYRole:
        return entry.anchorY;
    case AnchorYawRole:
        return entry.anchorYaw;
    case AnchorTangentRole:
        return entry.anchorTangent;
    case TwoViewsRole:
        return entry.twoViews;
    case InFrontRole:
        return entry.inFront;
    case TextureRectRole:
        return entry.textureRect;
    }
    return {};
}

QHash<int, QByteArray> HomeLayout::roleNames() const
{
    return {
        {WindowRole, "window"},
        {RectRole, "rect"},
        {RadiusRole, "radius"},
        {AnchorXRole, "anchorX"},
        {AnchorYRole, "anchorY"},
        {AnchorYawRole, "anchorYaw"},
        {AnchorTangentRole, "anchorTangent"},
        {TwoViewsRole, "twoViews"},
        {InFrontRole, "inFront"},
        {TextureRectRole, "textureRect"},
    };
}

void HomeLayout::setHomeScreens(const QList<KWin::LogicalOutput *> &screens)
{
    if (m_homeScreens != screens) {
        m_homeScreens = screens;
        schedule();
        Q_EMIT homeScreensChanged();
    }
}

#define HOME_SETTER(name, member)        \
    void HomeLayout::name(qreal value)   \
    {                                    \
        if (member != value) {           \
            member = value;              \
            schedule();                  \
            Q_EMIT parametersChanged();  \
        }                                \
    }
HOME_SETTER(setRadius, m_radius)
HOME_SETTER(setLayerStep, m_layerStep)
HOME_SETTER(setPxPerRadian, m_pxPerRadian)
HOME_SETTER(setHeadHeight, m_headHeight)

void HomeLayout::setViewYaw(qreal value)
{
    if (m_viewYaw != value) {
        m_viewYaw = value;
        Q_EMIT viewChanged();
    }
}

void HomeLayout::setViewPitch(qreal value)
{
    if (m_viewPitch != value) {
        m_viewPitch = value;
        Q_EMIT viewChanged();
    }
}

void HomeLayout::setRunning(bool running)
{
    if (m_running != running) {
        m_running = running;
        if (!running) {
            m_inFront.clear();
        }
        schedule();
        Q_EMIT runningChanged();
    }
}

void HomeLayout::schedule()
{
    if (!m_timer.isActive()) {
        m_timer.start();
    }
}

void HomeLayout::watch(KWin::Window *window)
{
    for (const auto &watched : std::as_const(m_watched)) {
        if (watched == window) {
            return;
        }
    }
    m_watched.append(window);
    connect(window, &KWin::Window::frameGeometryChanged, this, &HomeLayout::schedule);
    connect(window, &KWin::Window::shadowChanged, this, &HomeLayout::schedule);
    connect(window, &KWin::Window::minimizedChanged, this, &HomeLayout::schedule);
    connect(window, &KWin::Window::hiddenChanged, this, &HomeLayout::schedule);
    connect(window, &KWin::Window::desktopsChanged, this, &HomeLayout::schedule);
    connect(window, &KWin::Window::readyForPaintingChanged, this, &HomeLayout::schedule);
    connect(window, &KWin::Window::transientChanged, this, &HomeLayout::schedule);
}

bool HomeLayout::shown(KWin::Window *window) const
{
    // the rig's red "notransients": menus, tooltips and dialogs left out
    static const bool noTransients = qEnvironmentVariableIsSet("VRH_NO_TRANSIENTS");
    if (noTransients && window && (window->transientFor() || window->isPopupWindow())) {
        return false;
    }
    return window && !window->isDeleted() && !window->isDesktop() && !window->isMinimized() && !window->isHidden()
        && window->isOnCurrentDesktop() && window->readyForPainting() && window->windowItem() && !window->isOutline();
}

KWin::Window *HomeLayout::root(KWin::Window *window) const
{
    KWin::Window *top = window;
    for (int depth = 0; top && top->transientFor() && depth < 32; ++depth) {
        top = top->transientFor();
    }
    return top;
}

bool HomeLayout::standsInFront(KWin::Window *window) const
{
    // the desktop's launcher: KRunner (a layer-shell window of the krunner program) and an applet's pop-up (the
    // launcher's menu, the tray's pop-ups)
    static const bool noFront = qEnvironmentVariableIsSet("VRH_NO_FRONT"); // the rig's red "nofront"
    return !noFront && window && (window->isAppletPopup() || window->resourceClass() == QLatin1String("krunner"));
}

void HomeLayout::rebuild()
{
    // straight ahead: the person's main screen, the first output of KWin's order that does not show the home (or the
    // first of all when every output shows it); the other outputs' windows stand at their places beside it
    QRectF desktop;
    if (KWin::Workspace *workspace = KWin::workspace()) {
        const QList<KWin::LogicalOutput *> order = workspace->outputOrder();
        for (KWin::LogicalOutput *output : order) {
            if (!m_homeScreens.contains(output)) {
                desktop = output->geometryF();
                break;
            }
        }
        if (desktop.isEmpty() && !order.isEmpty()) {
            desktop = order.first()->geometryF();
        }
    }
    const bool desktopChanged = desktop != m_desktop;
    m_desktop = desktop;

    QList<KWin::Window *> stack;
    if (m_running && KWin::workspace()) {
        for (KWin::Window *window : KWin::workspace()->stackingOrder()) {
            watch(window);
            if (shown(window)) {
                stack.append(window);
            }
        }
    }
    // the launcher's windows take the view's direction the first time they are seen
    QHash<KWin::Window *, Anchor> inFront;
    for (KWin::Window *window : std::as_const(stack)) {
        if (!window->transientFor() && standsInFront(window)) {
            const auto known = m_inFront.constFind(window);
            if (known != m_inFront.cend()) {
                inFront.insert(window, *known);
            } else {
                const QPointF centre = window->frameGeometry().center();
                const Anchor anchor{centre.x(), centre.y(), m_viewYaw, std::tan(m_viewPitch)};
                inFront.insert(window, anchor);
                qCInfo(VRHOME_LAYOUT, "VR home: \"%s\" (%s) stands in front of the person: yaw %.4f rad, tangent %.4f",
                       qPrintable(window->caption()), qPrintable(window->resourceClass()), anchor.yaw, anchor.tangent);
            }
        }
    }
    m_inFront = inFront;

    QList<Entry> wanted;
    for (int i = 0; i < stack.count(); ++i) {
        KWin::Window *window = stack[i];
        Entry entry;
        entry.window = window;
        entry.rect = window->frameGeometry();
        // a window's texture is its visible geometry, shadow included: its frame is the part the screen shows
        const QRectF visible = window->visibleGeometry();
        if (visible.width() > 0 && visible.height() > 0) {
            entry.textureRect = QRectF((entry.rect.x() - visible.x()) / visible.width(), (entry.rect.y() - visible.y()) / visible.height(),
                                       entry.rect.width() / visible.width(), entry.rect.height() / visible.height());
        }
        entry.radius = m_radius - m_layerStep * i;
        entry.order = i;
        entry.twoViews = declaresTwoViews(window);
        const auto anchor = m_inFront.constFind(root(window));
        if (anchor != m_inFront.cend()) {
            entry.inFront = true;
            entry.anchorX = anchor->x;
            entry.anchorY = anchor->y;
            entry.anchorYaw = anchor->yaw;
            entry.anchorTangent = anchor->tangent;
        } else {
            entry.anchorX = m_desktop.center().x();
            entry.anchorY = m_desktop.center().y();
        }
        wanted.append(entry);
    }

    // update the model in place: rows that went, rows that stay (changed), rows that came
    for (int row = m_entries.count() - 1; row >= 0; --row) {
        const auto found = std::find_if(wanted.cbegin(), wanted.cend(), [&](const Entry &e) {
            return e.window == m_entries[row].window;
        });
        if (found == wanted.cend() || !m_entries[row].window) {
            beginRemoveRows(QModelIndex(), row, row);
            m_entries.removeAt(row);
            endRemoveRows();
        }
    }
    for (const Entry &entry : std::as_const(wanted)) {
        const auto found = std::find_if(m_entries.begin(), m_entries.end(), [&](const Entry &e) {
            return e.window == entry.window;
        });
        if (found != m_entries.end()) {
            const bool changed = found->rect != entry.rect || found->textureRect != entry.textureRect || found->radius != entry.radius || found->anchorX != entry.anchorX
                || found->anchorY != entry.anchorY || found->anchorYaw != entry.anchorYaw
                || found->anchorTangent != entry.anchorTangent || found->twoViews != entry.twoViews || found->inFront != entry.inFront;
            if (found->radius != entry.radius && entry.window) {
                qCInfo(VRHOME_LAYOUT, "VR home: \"%s\" now at radius %.4f cm", qPrintable(entry.window->caption()), entry.radius);
            }
            if (found->rect != entry.rect && entry.window) {
                qCInfo(VRHOME_LAYOUT, "VR home: \"%s\" is at %.0f,%.0f %.0fx%.0f", qPrintable(entry.window->caption()), entry.rect.x(),
                       entry.rect.y(), entry.rect.width(), entry.rect.height());
            }
            *found = entry;
            if (changed) {
                const QModelIndex index = this->index(found - m_entries.begin());
                Q_EMIT dataChanged(index, index);
            }
        } else {
            beginInsertRows(QModelIndex(), m_entries.count(), m_entries.count());
            m_entries.append(entry);
            endInsertRows();
            qCInfo(VRHOME_LAYOUT, "VR home: screen for \"%s\" at %.0f,%.0f %.0fx%.0f, radius %.4f cm%s%s",
                   qPrintable(entry.window->caption()), entry.rect.x(), entry.rect.y(), entry.rect.width(), entry.rect.height(),
                   entry.radius, entry.twoViews ? ", two views" : "", entry.inFront ? ", in front of the person" : "");
        }
    }
    if (desktopChanged) {
        qCInfo(VRHOME_LAYOUT, "VR home: straight ahead is the screen at %.0f,%.0f %.0fx%.0f", m_desktop.x(), m_desktop.y(),
               m_desktop.width(), m_desktop.height());
    }
    Q_EMIT layoutChanged();
}

QVariantMap HomeLayout::cast(const QVector3D &origin, const QVector3D &direction) const
{
    // front to back: the entry drawn nearest first
    QList<const Entry *> order;
    for (const Entry &entry : m_entries) {
        order.append(&entry);
    }
    std::sort(order.begin(), order.end(), [](const Entry *a, const Entry *b) {
        return a->order > b->order;
    });
    const double ox = origin.x(), oy = origin.y(), oz = origin.z();
    const double dx = direction.x(), dy = direction.y(), dz = direction.z();
    const double a = dx * dx + dz * dz;
    for (const Entry *entry : std::as_const(order)) {
        if (!entry->window || a < 1e-12) {
            continue;
        }
        // the ray meets the window's cylinder (vertical axis through the head) ahead of the origin, which is inside
        const double r = entry->radius;
        const double b = 2 * (ox * dx + oz * dz);
        const double c = ox * ox + oz * oz - r * r;
        const double discriminant = b * b - 4 * a * c;
        if (discriminant < 0) {
            continue;
        }
        const double s = (-b + std::sqrt(discriminant)) / (2 * a);
        if (s <= 0) {
            continue;
        }
        const QVector3D point(float(ox + s * dx), float(oy + s * dy), float(oz + s * dz));
        const double yaw = std::atan2(-double(point.x()), -double(point.z()));
        const double tangent = (double(point.y()) - m_headHeight) / r;
        const QPointF global(entry->anchorX - wrap(yaw - entry->anchorYaw) * m_pxPerRadian,
                             entry->anchorY - (tangent - entry->anchorTangent) * m_pxPerRadian);
        if (entry->rect.contains(global)) {
            return {
                {QStringLiteral("hit"), true},
                {QStringLiteral("window"), QVariant::fromValue(entry->window.data())},
                {QStringLiteral("global"), global},
                {QStringLiteral("scene"), point},
                {QStringLiteral("distance"), s},
            };
        }
    }
    return {{QStringLiteral("hit"), false}};
}

QVector3D HomeLayout::scenePoint(KWin::Window *window, const QPointF &global) const
{
    for (const Entry &entry : m_entries) {
        if (entry.window == window) {
            const qreal yaw = entry.anchorYaw - (global.x() - entry.anchorX) / m_pxPerRadian;
            const qreal tangent = entry.anchorTangent - (global.y() - entry.anchorY) / m_pxPerRadian;
            return QVector3D(float(-entry.radius * std::sin(yaw)), float(m_headHeight + entry.radius * tangent),
                             float(-entry.radius * std::cos(yaw)));
        }
    }
    return {};
}

QPointF HomeLayout::desktopPoint(qreal yaw, qreal tangent) const
{
    return QPointF(m_desktop.center().x() - wrap(yaw) * m_pxPerRadian, m_desktop.center().y() - tangent * m_pxPerRadian);
}

bool HomeLayout::declaresTwoViews(KWin::Window *window) const
{
    if (!window || !window->windowItem() || !window->windowItem()->surfaceItem()) {
        return false;
    }
    return window->windowItem()->surfaceItem()->stereoContent() != KWin::StereoContentNone;
}

bool HomeLayout::environment(const QString &name) const
{
    if (!RigSwitches::known(name)) {
        qCWarning(VRHOME_LAYOUT) << "the home asks for" << name << "which is not one of the rig's switches";
        return false;
    }
    return qEnvironmentVariableIsSet(name.toLocal8Bit().constData());
}

qreal HomeLayout::environmentNumber(const QString &name, qreal fallback) const
{
    if (!RigSwitches::known(name)) {
        qCWarning(VRHOME_LAYOUT) << "the home asks for" << name << "which is not one of the rig's switches";
        return fallback;
    }
    bool ok = false;
    const qreal value = qEnvironmentVariable(name.toLocal8Bit().constData()).toDouble(&ok);
    return ok ? value : fallback;
}

void HomeLayout::log(const QString &line) const
{
    qCInfo(VRHOME_LAYOUT).noquote() << line;
}
