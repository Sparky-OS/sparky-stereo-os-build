// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// One fan: its speed and duty, live; and, where the service can drive it, how it is driven.
ColumnLayout {
    id: control

    property string deviceUid
    property string deviceName
    property var fan
    readonly property var reading: kcm.live["F:" + deviceUid + "/" + fan.name]
    readonly property int rpm: reading === undefined ? -1 : reading[0]
    readonly property real duty: reading === undefined ? -1 : reading[1]
    readonly property bool foreign: fan.mode === "profile"
    readonly property int sourceIndex: kcm.sources.findIndex(s => s.device === fan.sourceDevice && s.temp === fan.sourceTemp)
    // The ways a fan can be driven; a profile made in another program is shown first while the fan follows it
    readonly property var choices: (foreign ? [{ value: "profile", text: i18nc("a fan following a profile made in another program", "The profile “%1”", fan.profileName) }] : []).concat([
        { value: "default", text: i18n("As the board drives it") },
        { value: "fixed", text: i18n("At a fixed speed") },
        { value: "curve", text: i18n("Following a temperature") }
    ])

    spacing: Kirigami.Units.smallSpacing

    // A change rebuilds the page's controls; each control that can take the keyboard's focus has a key of its own, and the new
    // control with the key of the one that had the focus takes it back (kcm.focusGained, focusLost, focusKey)
    readonly property string keyBase: deviceUid + "/" + fan.name + "/"
    function keepFocus(item, key, focused, detail) {
        if (focused) {
            kcm.focusGained(key, item, detail || 0)
        } else {
            const lost = item
            Qt.callLater(() => kcm.focusLost(lost))
        }
    }
    function takeFocusBack(item, key) {
        if (kcm.focusKey() === key) {
            const back = item
            Qt.callLater(() => back && back.forceActiveFocus(Qt.TabFocusReason))
        }
    }

    QQC2.Label {
        text: control.rpm >= 0 && control.duty >= 0
            ? i18nc("a fan's speed and duty", "%1 RPM, %2 %", control.rpm.toLocaleString(Qt.locale(), "f", 0), Math.round(control.duty))
            : control.rpm >= 0 ? i18nc("a fan's speed", "%1 RPM", control.rpm.toLocaleString(Qt.locale(), "f", 0))
            : control.duty >= 0 ? i18nc("a fan's duty", "%1 %", Math.round(control.duty))
            : i18n("No reading")
    }

    QQC2.Label {
        visible: control.fan.control === "readonly"
        Layout.maximumWidth: Kirigami.Units.gridUnit * 30
        wrapMode: Text.Wrap
        text: i18n("The board reports this fan's speed but does not let any program set it.")
    }

    QQC2.ComboBox {
        id: how
        visible: control.fan.control === "free"
        Layout.preferredWidth: Kirigami.Units.gridUnit * 16
        // which fan this is, for a screen reader and on hovering (the form's label alone says "fan1" in several devices)
        property string toolTipText: i18nc("the tooltip of a fan's choice: the fan, then its device", "How %1 of %2 is driven", control.fan.label, control.deviceName)
        Accessible.name: toolTipText
        QQC2.ToolTip.text: toolTipText
        QQC2.ToolTip.visible: hovered
        onActiveFocusChanged: control.keepFocus(how, control.keyBase + "how", activeFocus)
        Component.onCompleted: control.takeFocusBack(how, control.keyBase + "how")
        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        textRole: "text"
        valueRole: "value"
        model: control.choices
        // from the model itself: indexOfValue() is read before the model is set and stays -1
        currentIndex: control.choices.findIndex(c => c.value === control.fan.mode)
        onActivated: index => {
            const value = control.choices[index].value
            if (value === control.fan.mode) {
                return
            }
            if (value === "default") {
                kcm.setDefault(control.deviceUid, control.fan.name)
            } else if (value === "fixed") {
                kcm.setFixed(control.deviceUid, control.fan.name, Math.max(control.fan.minDuty, Math.min(control.fan.maxDuty, control.duty >= 0 ? Math.round(control.duty) : 50)))
            } else if (value === "curve") {
                kcm.setCurve(control.deviceUid, control.fan.name, control.fan.points, control.fan.sourceDevice, control.fan.sourceTemp)
            }
        }
    }

    QQC2.Label {
        visible: control.fan.control === "free" && control.foreign
        Layout.maximumWidth: Kirigami.Units.gridUnit * 30
        wrapMode: Text.Wrap
        text: i18n("This fan follows a profile made in another program. Choosing another way here replaces it for this fan only.")
    }

    RowLayout {
        visible: control.fan.control === "free" && control.fan.mode === "fixed"
        QQC2.Slider {
            id: slider
            Layout.preferredWidth: Kirigami.Units.gridUnit * 14
            from: control.fan.minDuty
            to: control.fan.maxDuty
            stepSize: 1
            value: control.fan.fixed
            Accessible.name: i18nc("for a screen reader: the fixed speed of a fan; the fan, then its device", "Fixed speed of %1 of %2", control.fan.label, control.deviceName)
            onActiveFocusChanged: control.keepFocus(slider, control.keyBase + "speed", activeFocus)
            Component.onCompleted: control.takeFocusBack(slider, control.keyBase + "speed")
            function commit() {
                if (Math.round(value) !== control.fan.fixed) {
                    kcm.setFixed(control.deviceUid, control.fan.name, Math.round(value))
                }
            }
            // a drag goes to the service when the handle is let go; arrow keys go once they rest for a moment
            onPressedChanged: if (!pressed) commit()
            onMoved: if (!pressed) settle.restart()
            Timer {
                id: settle
                interval: 500
                onTriggered: slider.commit()
            }
        }
        QQC2.Label {
            text: i18nc("a duty in percent", "%1 %", Math.round(slider.value))
        }
    }

    ColumnLayout {
        visible: control.fan.control === "free" && control.fan.mode === "curve"
        Layout.fillWidth: true

        RowLayout {
            QQC2.Label {
                text: i18n("Temperature:")
            }
            QQC2.ComboBox {
                id: source
                Layout.preferredWidth: Kirigami.Units.gridUnit * 22
                onActiveFocusChanged: control.keepFocus(source, control.keyBase + "source", activeFocus)
                Component.onCompleted: control.takeFocusBack(source, control.keyBase + "source")
                // which fan's curve this temperature leads, for a screen reader (the label beside it says only "Temperature:")
                Accessible.name: i18nc("for a screen reader: the temperature a fan's curve follows; the fan, then its device", "Temperature that %1 of %2 follows", control.fan.label, control.deviceName)
                model: kcm.sources.map(s => s.text)
                currentIndex: control.sourceIndex
                onActivated: index => kcm.setCurve(control.deviceUid, control.fan.name, control.fan.points, kcm.sources[index].device, kcm.sources[index].temp)
            }
        }

        CurveEditor {
            id: curve
            focusKey: control.keyBase + "curve"
            fanName: control.fan.label
            deviceName: control.deviceName
            Layout.preferredWidth: Kirigami.Units.gridUnit * 22
            Layout.preferredHeight: Kirigami.Units.gridUnit * 12
            points: control.fan.points
            minDuty: control.fan.minDuty
            maxDuty: control.fan.maxDuty
            current: {
                const t = kcm.live["T:" + control.fan.sourceDevice + "/" + control.fan.sourceTemp]
                return t === undefined ? -1 : t
            }
            onEdited: points => kcm.setCurve(control.deviceUid, control.fan.name, points, control.fan.sourceDevice, control.fan.sourceTemp)
        }
    }
}
