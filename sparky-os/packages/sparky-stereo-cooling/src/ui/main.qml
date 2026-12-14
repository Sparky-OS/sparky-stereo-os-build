// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: root

    function celsius(value) {
        return i18nc("a temperature in degrees Celsius", "%1 °C", Number(value).toLocaleString(Qt.locale(), "f", 1))
    }

    header: ColumnLayout {
        spacing: 0

        Kirigami.InlineMessage {
            id: stateMessage
            Layout.fillWidth: true
            position: Kirigami.InlineMessage.Position.Header
            visible: kcm.stateText.length > 0
            type: kcm.serviceState === 1 && kcm.loaded ? Kirigami.MessageType.Information
                 : kcm.serviceState === 0 || kcm.busy ? Kirigami.MessageType.Information : Kirigami.MessageType.Warning
            text: kcm.stateText
            actions: [
                Kirigami.Action {
                    visible: kcm.stateAction === "start"
                    icon.name: "system-run"
                    text: i18n("Start the Service")
                    onTriggered: kcm.startService()
                },
                Kirigami.Action {
                    visible: kcm.stateAction === "retry"
                    icon.name: "view-refresh"
                    text: kcm.serviceState === 1 ? i18n("Check Again") : i18n("Try Again")
                    onTriggered: kcm.retry()
                }
            ]
        }

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            position: Kirigami.InlineMessage.Position.Header
            visible: kcm.refusal.length > 0
            type: Kirigami.MessageType.Error
            text: kcm.refusal
            actions: [
                Kirigami.Action {
                    icon.name: "dialog-close"
                    text: i18n("Dismiss")
                    onTriggered: kcm.dismissRefusal()
                }
            ]
        }
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing
        visible: kcm.devices.length > 0

        Kirigami.FormLayout {
            Layout.fillWidth: true

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: i18n("Modes")
            }

            QQC2.Label {
                Layout.fillWidth: true
                Layout.maximumWidth: Kirigami.Units.gridUnit * 30
                visible: kcm.modes.length === 0
                wrapMode: Text.Wrap
                text: i18n("A mode keeps how every fan is driven, to bring it all back at once. None is saved yet.")
            }

            // one row of the form holding the list: rows a Repeater adds to a FormLayout later land after the rows below them
            ColumnLayout {
                Kirigami.FormData.label: i18n("Saved modes:")
                visible: kcm.modes.length > 0
                Repeater {
                model: kcm.modes
                delegate: RowLayout {
                    id: modeRow
                    required property var modelData
                    // the keyboard's focus comes back to this mode's buttons when the list is rebuilt (an applied mode's Apply is
                    // disabled then, so its Remove takes it)
                    Component.onCompleted: {
                        const key = kcm.focusKey()
                        if (key === "mode/" + modelData.uid + "/apply" || key === "mode/" + modelData.uid + "/remove") {
                            const back = key.endsWith("/apply") && applyButton.enabled ? applyButton : removeButton
                            Qt.callLater(() => back && back.forceActiveFocus(Qt.TabFocusReason))
                        }
                    }
                    QQC2.Label {
                        text: modelData.active ? i18nc("a saved mode that is in use now", "%1 (in use)", modelData.name) : modelData.name
                        font.bold: modelData.active
                    }
                    QQC2.Button {
                        id: applyButton
                        text: i18n("Apply")
                        // which mode, for a screen reader: the buttons of every mode say "Apply" and "Remove"
                        Accessible.name: i18nc("for a screen reader: the button that applies a saved mode", "Apply the mode %1", modelData.name)
                        icon.name: "dialog-ok-apply"
                        enabled: !modelData.active
                        onActiveFocusChanged: activeFocus ? kcm.focusGained("mode/" + modelData.uid + "/apply", applyButton) : Qt.callLater(lost => kcm.focusLost(lost), applyButton)
                        onClicked: kcm.applyMode(modelData.uid)
                    }
                    QQC2.Button {
                        id: removeButton
                        text: i18n("Remove")
                        Accessible.name: i18nc("for a screen reader: the button that removes a saved mode", "Remove the mode %1", modelData.name)
                        icon.name: "edit-delete"
                        onActiveFocusChanged: activeFocus ? kcm.focusGained("mode/" + modelData.uid + "/remove", removeButton) : Qt.callLater(lost => kcm.focusLost(lost), removeButton)
                        onClicked: {
                            // by keyboard the mode's row goes away with its buttons: the focus goes to the new mode's field
                            if (activeFocus) {
                                modeName.forceActiveFocus(Qt.TabFocusReason)
                            }
                            kcm.removeMode(modelData.uid)
                        }
                    }
                }
                }
            }

            RowLayout {
                Kirigami.FormData.label: i18n("New mode:")
                QQC2.TextField {
                    id: modeName
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                    maximumLength: 50
                    placeholderText: i18n("Name")
                    // the form's label beside it is not the field's own: a screen reader says this
                    Accessible.name: i18n("Name of the new mode")
                    onAccepted: saveMode.clicked()
                }
                QQC2.Button {
                    id: saveMode
                    text: i18n("Save the Current Settings")
                    icon.name: "document-save"
                    enabled: modeName.text.trim().length > 0
                    onClicked: {
                        kcm.saveMode(modeName.text)
                        modeName.text = ""
                    }
                }
            }
        }

        Repeater {
            model: kcm.devices
            delegate: Kirigami.FormLayout {
                id: device
                required property var modelData
                Layout.fillWidth: true

                Kirigami.Separator {
                    Kirigami.FormData.isSection: true
                    Kirigami.FormData.label: device.modelData.name
                }

                QQC2.Label {
                    visible: device.modelData.owner.length > 0 && device.modelData.fans.length > 0
                    Layout.maximumWidth: Kirigami.Units.gridUnit * 30
                    wrapMode: Text.Wrap
                    text: device.modelData.owner === "LACT"
                        ? i18n("LACT drives this graphics card's fan. Its fan curve is set in LACT, so this page only shows it.")
                        : i18n("%1 drives this device. Its fans and lights are set in %1, so this page only shows them.", device.modelData.owner)
                }

                Repeater {
                    model: device.modelData.temps
                    delegate: QQC2.Label {
                        required property var modelData
                        readonly property var value: kcm.live["T:" + device.modelData.uid + "/" + modelData.name]
                        Kirigami.FormData.label: i18nc("the label of a temperature sensor", "%1:", modelData.label)
                        text: value === undefined ? i18n("No reading") : root.celsius(value)
                    }
                }

                Repeater {
                    model: device.modelData.fans
                    delegate: FanControl {
                        required property var modelData
                        Kirigami.FormData.label: i18nc("the label of a fan", "%1:", modelData.label)
                        Layout.fillWidth: true
                        deviceUid: device.modelData.uid
                        deviceName: device.modelData.name
                        // the fan's state from its own map: a change of how it is driven updates this control, never rebuilds it
                        fan: kcm.fans[device.modelData.uid + "/" + modelData.name] ?? modelData
                    }
                }
            }
        }
    }
}
