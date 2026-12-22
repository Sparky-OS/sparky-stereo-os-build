// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later
// The devices found on the network, each as it names itself, with its Throw: Cast devices and televisions (DLNA) in one
// list, from the same daemon data.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.ScrollViewKCM {
    id: root
    property bool opened: false

    Connections {
        target: kcm
        function onDevicesChanged() {
            if (root.opened || kcm.openDevice.length === 0) {
                return
            }
            for (const device of kcm.devices) {
                if (device.id === kcm.openDevice) {
                    root.opened = true
                    kcm.loadInfo(device.id)
                    kcm.push("DevicePage.qml", {"device": device})
                    return
                }
            }
        }
    }

    header: ColumnLayout {
        spacing: Kirigami.Units.smallSpacing
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: !kcm.serviceRunning
            type: Kirigami.MessageType.Error
            text: i18ndc("sparky-stereo-throw", "@info the daemon is not on the session bus", "The Throw service is not running (org.sparky.Throw).")
        }
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: kcm.lastError.length > 0
            type: Kirigami.MessageType.Error
            text: kcm.lastError
        }
        Kirigami.InlineMessage {
            // the daemon cannot search for televisions, with its reason
            readonly property string why: ((kcm.searching || {}).televisions || {}).error || ""
            Layout.fillWidth: true
            visible: kcm.serviceRunning && why.length > 0
            type: Kirigami.MessageType.Error
            text: i18ndc("sparky-stereo-throw", "@info televisions cannot be searched; %1 why", "This computer cannot search for televisions. %1", why)
        }
        Kirigami.InlineMessage {
            readonly property var tv: (kcm.searching || {}).televisions || {}
            Layout.fillWidth: true
            visible: kcm.serviceRunning && tv.networkUp === false && !tv.error
            type: Kirigami.MessageType.Information
            text: i18ndc("sparky-stereo-throw", "@info no network interface is up", "No network is up, so no television can be found. They are searched for when a network comes up.")
        }
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: kcm.serviceRunning && !!((kcm.searching || {}).televisions || {}).moreThanListed
            type: Kirigami.MessageType.Information
            text: i18ndc("sparky-stereo-throw", "@info the list of televisions is full", "More televisions were announced on the network than are listed here.")
        }
    }

    view: ListView {
        id: list
        model: kcm.devices
        delegate: QQC2.ItemDelegate {
            id: item
            required property var modelData
            width: ListView.view.width
            contentItem: RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon {
                    source: item.modelData.kind === "dlna" ? "video-television" : item.modelData.video ? "video-display" : "audio-speakers"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                    Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    QQC2.Label {
                        text: item.modelData.name
                        font.bold: true
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                    QQC2.Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        opacity: 0.7
                        // the model and the table's few words about it: short and whole (the device's page says it at length); a
                        // television says its kind, its maker and its model
                        text: item.modelData.kind === "dlna"
                              ? i18ndc("sparky-stereo-throw", "@info a television's kind, then its maker and model; %1 the kind, %2 maker and model", "%1 — %2",
                                       item.modelData.kindLabel || "", [item.modelData.manufacturer, item.modelData.model].filter(w => !!w).join(" "))
                              : !item.modelData.short || item.modelData.short === item.modelData.model ? item.modelData.model
                              : i18ndc("sparky-stereo-throw", "@info a Cast device's model and what the model name tells; %1 model, %2 generation", "%1 — %2", item.modelData.model, item.modelData.short)
                    }
                    QQC2.Label {
                        Layout.fillWidth: true
                        // a failure is said whole: it wraps rather than run under the buttons
                        wrapMode: Text.Wrap
                        opacity: 0.7
                        text: item.modelData.state === "throwing" && item.modelData.pausedOnTelevision
                              ? i18ndc("sparky-stereo-throw", "@info:status the person paused the Throw on the television", "Paused on the television.")
                              : item.modelData.state === "throwing" && !!item.modelData.warning ? item.modelData.warning
                              : item.modelData.state === "throwing" ? i18ndc("sparky-stereo-throw", "@info:status a Throw runs; %1 is the Cast device's name", "Throwing to %1.", item.modelData.name)
                              : item.modelData.state === "starting" ? i18ndc("sparky-stereo-throw", "@info:status a Throw is being set up", "Starting…")
                              : (item.modelData.state === "failed" || item.modelData.state === "stopped") && !!item.modelData.said ? item.modelData.said
                              : item.modelData.state === "failed" ? (item.modelData.detail || "")
                              : !!item.modelData.planError ? item.modelData.planError
                              : !item.modelData.mode ? item.modelData.address
                              : i18ndc("sparky-stereo-throw", "@info a Cast device's address and the mode its Throw uses; %1 address, %2 mode", "%1 · %2", item.modelData.address, item.modelData.mode)
                    }
                }
                QQC2.Button {
                    visible: item.modelData.state === "throwing" && !!item.modelData.warning && !!item.modelData.video
                    icon.name: "preferences-desktop-display"
                    text: i18ndc("sparky-stereo-throw", "@action:button open the network screen settings", "Display Settings…")
                    onClicked: kcm.openDisplaySettings()
                }
                QQC2.Button {
                    enabled: !item.modelData.planError
                    // a speaker or a group gets the sound alone
                    visible: item.modelData.state !== "throwing" && item.modelData.state !== "starting"
                    icon.name: "video-display"
                    text: i18ndc("sparky-stereo-throw", "@action:button start a Throw to this device", "Throw")
                    Accessible.name: i18ndc("sparky-stereo-throw", "@action:button start a Throw to this device; %1 its name", "Throw to %1", item.modelData.name)
                    onClicked: kcm.throwTo(item.modelData.id)
                }
                QQC2.Button {
                    visible: item.modelData.state === "throwing" || item.modelData.state === "starting"
                    icon.name: "media-playback-stop"
                    text: i18ndc("sparky-stereo-throw", "@action:button end the running Throw", "Stop Throwing")
                    Accessible.name: i18ndc("sparky-stereo-throw", "@action:button end the running Throw; %1 the device's name", "Stop Throwing to %1", item.modelData.name)
                    onClicked: kcm.stop(item.modelData.id)
                }
                QQC2.Button {
                    icon.name: "go-next"
                    text: i18ndc("sparky-stereo-throw", "@action:button open this device's page", "Details")
                    display: QQC2.AbstractButton.IconOnly
                    Accessible.name: i18ndc("sparky-stereo-throw", "@action:button open this device's page; %1 its name", "Details of %1", item.modelData.name)
                    QQC2.ToolTip.text: text
                    QQC2.ToolTip.visible: hovered
                    onClicked: {
                        kcm.loadInfo(item.modelData.id)
                        kcm.push("DevicePage.qml", {"device": item.modelData})
                    }
                }
            }
        }

        Kirigami.PlaceholderMessage {
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.gridUnit * 4
            visible: list.count === 0 && kcm.serviceRunning && !((kcm.searching || {}).televisions || {}).error
            icon.name: "network-wireless"
            text: i18ndc("sparky-stereo-throw", "@info no Cast device or television announced itself", "No Cast device or television found on this network.")
            explanation: i18ndc("sparky-stereo-throw", "@info where devices come from", "A Chromecast, a Google TV, a TV with Google Cast built in or a television that plays from the network (DLNA) appears here by itself when it is switched on and on the same network as this computer.")
        }
    }
}
