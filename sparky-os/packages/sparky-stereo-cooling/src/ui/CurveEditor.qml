// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

// A fan curve on a graph: temperature across (0 to 100 °C), duty up (0 to 100 %). A point is dragged with the mouse; the curve
// goes to the service when the point is let go. By keyboard: Tab reaches the graph, Left and Right choose a point, Up and Down
// change its duty (Page Up and Page Down by ten), Shift with Left and Right moves it along the temperatures; the curve goes to the
// service once the keys rest for half a second. The service's own limits for the fan (its least and greatest duty) hold the points.
Item {
    id: editor

    property string fanName
    property string deviceName
    // the key that brings the keyboard's focus and the chosen point back when the page rebuilds its controls (see FanControl.qml)
    property string focusKey
    property var points: []
    property int minDuty: 0
    property int maxDuty: 100
    property real current: -1
    signal edited(var points)

    property var working: points.map(p => [p[0], p[1]])
    // The curve in words, for a screen reader (and a test that reads the page)
    readonly property string text: working.map(p => pointText(p)).join(", ")
    // the point the keys move (the first one when the graph takes the focus)
    property int selected: 0
    readonly property var selectedPoint: working.length > 0 ? working[Math.min(selected, working.length - 1)] : null
    function pointText(p) {
        return i18nc("a point of a fan curve: a temperature and a duty", "%1 °C: %2 %", p[0], p[1])
    }
    activeFocusOnTab: true
    Accessible.role: Accessible.Chart
    Accessible.focusable: true
    Accessible.name: i18nc("for a screen reader: a fan's curve; the fan, then its device", "Curve of %1 of %2", fanName, deviceName)
    // what a screen reader adds: the point the keys move now, how to move it, and the whole curve
    Accessible.description: (selectedPoint ? pointText(selectedPoint) + ". " : "")
        + i18n("Left and Right choose a point, Up and Down change its speed, Page Up and Page Down by ten, Shift with Left and Right moves it along the temperatures.")
        + " " + text
    property int dragging: -1
    readonly property real pad: Kirigami.Units.gridUnit * 2
    readonly property real plotWidth: width - pad * 1.5
    readonly property real plotHeight: height - pad * 1.5

    onPointsChanged: if (dragging < 0 && !settle.running) {
        working = points.map(p => [p[0], p[1]])
        canvas.requestPaint()
    }
    onCurrentChanged: canvas.requestPaint()
    onActiveFocusChanged: {
        canvas.requestPaint()
        if (activeFocus) {
            kcm.focusGained(focusKey, editor, selected)
        } else {
            const lost = editor
            Qt.callLater(() => kcm.focusLost(lost))
        }
    }
    onSelectedChanged: {
        canvas.requestPaint()
        if (activeFocus) {
            kcm.focusGained(focusKey, editor, selected)
        }
    }
    Component.onCompleted: if (focusKey.length > 0 && kcm.focusKey() === focusKey) {
        selected = Math.max(0, Math.min(kcm.focusDetail(), points.length - 1))
        const back = editor
        Qt.callLater(() => back && back.forceActiveFocus(Qt.TabFocusReason))
    }

    // a key moves the chosen point; the curve goes to the service when the keys rest
    function nudge(dt, dd) {
        const i = Math.min(selected, working.length - 1)
        if (i < 0) {
            return
        }
        const pts = working.map(p => [p[0], p[1]])
        const low = i > 0 ? pts[i - 1][0] + 1 : 0
        const high = i < pts.length - 1 ? pts[i + 1][0] - 1 : 100
        pts[i] = [Math.max(low, Math.min(high, pts[i][0] + dt)), Math.max(minDuty, Math.min(maxDuty, pts[i][1] + dd))]
        working = pts
        canvas.requestPaint()
        settle.restart()
    }
    Keys.onPressed: event => {
        const shift = event.modifiers & Qt.ShiftModifier
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
            const step = event.key === Qt.Key_Left ? -1 : 1
            if (shift) {
                nudge(step, 0)
            } else {
                selected = Math.max(0, Math.min(working.length - 1, selected + step))
            }
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
            nudge(0, event.key === Qt.Key_Up ? 1 : -1)
        } else if (event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown) {
            nudge(0, event.key === Qt.Key_PageUp ? 10 : -10)
        } else {
            return
        }
        event.accepted = true
    }
    Timer {
        id: settle
        interval: 500
        onTriggered: editor.edited(editor.working.map(p => [p[0], p[1]]))
    }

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
                if (editor.activeFocus && i === editor.selected) {
                    // the point the keys move: a ring around it
                    ctx.strokeStyle = Kirigami.Theme.focusColor
                    ctx.lineWidth = 2
                    ctx.beginPath()
                    ctx.arc(editor.px(pts[i][0]), editor.py(pts[i][1]), 10, 0, 2 * Math.PI)
                    ctx.stroke()
                }
            }
        }
    }

    // the graph has the keyboard's focus: a frame, as the style draws one around a focused control
    Rectangle {
        anchors.fill: parent
        visible: editor.activeFocus
        color: "transparent"
        border.color: Kirigami.Theme.focusColor
        border.width: 1
        radius: Kirigami.Units.cornerRadius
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
            if (best >= 0) {
                editor.selected = best
            }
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
