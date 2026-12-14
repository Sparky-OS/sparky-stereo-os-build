// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

// A fan curve on a graph: temperature across (0 to 100 °C), duty up (0 to 100 %). A point is dragged with the mouse; the curve
// goes to the service when the point is let go. The service's own limits for the fan (its least and greatest duty) hold the points.
Item {
    id: editor

    property var points: []
    property int minDuty: 0
    property int maxDuty: 100
    property real current: -1
    signal edited(var points)

    property var working: points.map(p => [p[0], p[1]])
    // The curve in words, for a screen reader (and a test that reads the page)
    readonly property string text: working.map(p => i18nc("a point of a fan curve: a temperature and a duty", "%1 °C: %2 %", p[0], p[1])).join(", ")
    Accessible.role: Accessible.Chart
    Accessible.name: text
    property int dragging: -1
    readonly property real pad: Kirigami.Units.gridUnit * 2
    readonly property real plotWidth: width - pad * 1.5
    readonly property real plotHeight: height - pad * 1.5

    onPointsChanged: if (dragging < 0) {
        working = points.map(p => [p[0], p[1]])
        canvas.requestPaint()
    }
    onCurrentChanged: canvas.requestPaint()

    function px(t) {
        return pad + Math.max(0, Math.min(100, t)) / 100 * plotWidth
    }
    function py(d) {
        return height - pad + (-Math.max(0, Math.min(100, d)) / 100) * plotHeight
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.font = Kirigami.Theme.smallFont.pointSize + "pt sans-serif"
            ctx.strokeStyle = Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.2)
            ctx.fillStyle = Kirigami.Theme.textColor
            ctx.lineWidth = 1
            for (let v = 0; v <= 100; v += 20) {
                ctx.beginPath(); ctx.moveTo(editor.px(v), editor.py(0)); ctx.lineTo(editor.px(v), editor.py(100)); ctx.stroke()
                ctx.beginPath(); ctx.moveTo(editor.px(0), editor.py(v)); ctx.lineTo(editor.px(100), editor.py(v)); ctx.stroke()
                ctx.textAlign = v === 0 ? "left" : v === 100 ? "right" : "center"
                ctx.fillText(i18nc("a temperature on the graph's axis", "%1 °C", v), editor.px(v), editor.height - editor.pad / 3)
                ctx.textAlign = "left"
                ctx.fillText(i18nc("a duty on the graph's axis", "%1 %", v), 2, editor.py(v) + 4)
            }
            if (editor.current >= 0) {
                ctx.strokeStyle = Kirigami.Theme.negativeTextColor
                ctx.beginPath(); ctx.moveTo(editor.px(editor.current), editor.py(0)); ctx.lineTo(editor.px(editor.current), editor.py(100)); ctx.stroke()
            }
            const pts = editor.working
            if (pts.length === 0) {
                return
            }
            ctx.strokeStyle = Kirigami.Theme.highlightColor
            ctx.lineWidth = 2
            ctx.beginPath()
            ctx.moveTo(editor.px(0), editor.py(pts[0][1]))
            for (const p of pts) {
                ctx.lineTo(editor.px(p[0]), editor.py(p[1]))
            }
            ctx.lineTo(editor.px(100), editor.py(pts[pts.length - 1][1]))
            ctx.stroke()
            ctx.fillStyle = Kirigami.Theme.highlightColor
            for (let i = 0; i < pts.length; ++i) {
                ctx.beginPath()
                ctx.arc(editor.px(pts[i][0]), editor.py(pts[i][1]), i === editor.dragging ? 7 : 5, 0, 2 * Math.PI)
                ctx.fill()
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        // the page scrolls: without this its flickable takes a vertical drag away from the point
        preventStealing: true
        onCanceled: {
            editor.dragging = -1
            editor.working = editor.points.map(p => [p[0], p[1]])
            canvas.requestPaint()
        }
        onPressed: mouse => {
            let best = -1, distance = Kirigami.Units.gridUnit
            for (let i = 0; i < editor.working.length; ++i) {
                const d = Math.hypot(editor.px(editor.working[i][0]) - mouse.x, editor.py(editor.working[i][1]) - mouse.y)
                if (d < distance) {
                    best = i
                    distance = d
                }
            }
            editor.dragging = best
            mouse.accepted = best >= 0
            canvas.requestPaint()
        }
        onPositionChanged: mouse => {
            const i = editor.dragging
            if (i < 0) {
                return
            }
            const pts = editor.working
            const low = i > 0 ? pts[i - 1][0] + 1 : 0
            const high = i < pts.length - 1 ? pts[i + 1][0] - 1 : 100
            const t = Math.round((mouse.x - editor.pad) / editor.plotWidth * 100)
            const d = Math.round((editor.height - editor.pad - mouse.y) / editor.plotHeight * 100)
            pts[i] = [Math.max(low, Math.min(high, t)), Math.max(editor.minDuty, Math.min(editor.maxDuty, d))]
            editor.working = pts
            canvas.requestPaint()
        }
        onReleased: {
            if (editor.dragging >= 0) {
                editor.dragging = -1
                editor.edited(editor.working.map(p => [p[0], p[1]]))
                canvas.requestPaint()
            }
        }
    }
}
