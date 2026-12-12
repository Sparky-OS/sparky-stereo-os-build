// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Daniel Campos Ramos
#include <QApplication>
#include <QMouseEvent>
#include <QOpenGLFunctions>
#include <QOpenGLWidget>
#include <QPushButton>
#include <QScreen>
#include <QTimer>
#include <QWindow>
#include <qpa/qplatformnativeinterface.h>
#include <stereo-declare.h>

class Area : public QOpenGLWidget, protected QOpenGLFunctions
{
public:
    explicit Area(QWidget *parent) : QOpenGLWidget(parent)
    {
        QSurfaceFormat stereo;
        stereo.setStereo(true);
        setFormat(stereo);
        setGeometry(64, 80, 768, 480);
        connect(&timer, &QTimer::timeout, this, [this] {
            auto *native = QGuiApplication::platformNativeInterface();
            auto *surface = static_cast<wl_surface *>(
                    native->nativeResourceForWindow("surface", window()->windowHandle()));
            if (surface && !stereo_depth_wayland_get_limits(surface, &limits)) {
                timer.stop();
                update();
            }
        });
    }

    void initializeGL() override
    {
        initializeOpenGLFunctions();
        auto *native = QGuiApplication::platformNativeInterface();
        auto *display = static_cast<wl_display *>(native->nativeResourceForIntegration("wl_display"));
        stereo_declare_wayland_init(display, nullptr);
        timer.start(100);
    }

    void mousePressEvent(QMouseEvent *event) override
    {
        qInfo() << "area click" << event->position();
    }

    void paintGL() override
    {
        GLint viewport[4];
        glGetIntegerv(GL_VIEWPORT, viewport);
        const bool right = currentTargetBuffer() == RightBuffer;
        const int w = viewport[2], h = viewport[3];
        const qreal dpr = devicePixelRatioF();
        const qreal scale = property("_q_stereo_render_scale").toReal();
        if (size() != QSize(768, 480) || windowHandle()->size() != size()
                || QSize(w, h) != size() * (dpr * scale))
            qFatal("Geometry or eye viewport changed unexpectedly");
        glClearColor(0, 0, 0, 1);
        glClear(GL_COLOR_BUFFER_BIT);
        if (timer.isActive())
            return;

        stereo_depth_limits pixels = {};
        if (stereo_depth_limits_for_buffer(&limits, screen()->geometry().width() * dpr,
                                           w, width() * dpr, &pixels))
            qFatal("Cannot convert screen limits");
        qInfo("eye %d %dx%d shown %dx%d dpr %.2f limits %.2f %.2f", int(right), w, h,
              width(), height(), dpr, limits.sunk, limits.popped);
        glEnable(GL_SCISSOR_TEST);
        glClearColor(1, 1, 1, 1);
        const auto bar = [this, h](int x, int y, int width, int height) {
            glScissor(x, h - y - height, width, height);
            glClear(GL_COLOR_BUFFER_BIT);
        };
        // A reference at screen depth and two markers at the delivered limits.
        bar(w / 2, h / 8, 16, h / 16);
        bar(w / 2 + (right ? qRound(pixels.sunk) : 0), h / 4, 16, h / 16);
        bar(w / 2 - (right ? qRound(pixels.popped) : 0), h / 2, 16, h / 16);

        // Thin lines cover half of every third output pixel. Sample at eye pixel centres.
        for (int x = 0; x < w; ++x) {
            const int halfPixel = int((2 * x + 1) / scale);
            if (halfPixel % 6 == 0)
                bar(x, 3 * h / 4, 1, h / 8);
        }
        glDisable(GL_SCISSOR_TEST);
    }

private:
    QTimer timer;
    stereo_depth_limits limits = {};
};

int main(int argc, char **argv)
{
    QApplication app(argc, argv);
    if (argc != 2)
        return 2;
    QWidget parent;
    Area area(&parent);
    QPushButton button("Neighbour", &parent);
    button.setGeometry(856, 80, 176, 96);
    QObject::connect(&button, &QPushButton::clicked, [] { qInfo("neighbour click"); });
    const int percent = app.arguments().at(1).toInt();
    area.setProperty("_q_stereo_render_scale", percent / 100.0);
    parent.showFullScreen();
    if (percent == 100) {
        // Also exercise changing just the target on an already visible window.
        QTimer::singleShot(750, &area, [&area] { area.setProperty("_q_stereo_render_scale", 2.0); });
        QTimer::singleShot(1250, &area, [&area] { area.setProperty("_q_stereo_render_scale", 1.0); });
    }
    QTimer::singleShot(2000, &area, [&area] {
        const QSize expected = area.size() * (area.devicePixelRatioF()
                * area.property("_q_stereo_render_scale").toReal());
        for (auto eye : { QOpenGLWidget::LeftBuffer, QOpenGLWidget::RightBuffer }) {
            if (area.grabFramebuffer(eye).size() != expected)
                qFatal("Wrong readback size");
        }
        qInfo("readback passed");
        area.update();
    });
    return app.exec();
}
