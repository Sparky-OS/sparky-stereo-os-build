/* SPDX-License-Identifier: GPL-3.0-or-later */
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kcmutils as KCMUtils
import org.kde.kirigami as Kirigami

KCMUtils.ScrollViewKCM {
    id: root
    readonly property var details: kcm.data
    readonly property var latest: details.latest || null
    readonly property var recorded: (details.history || []).filter(row => root.waitForBoot(row) !== null)
    readonly property int comparableCount: latest
        ? recorded.filter(row => row.boot_id !== latest.boot_id && row.automatic_login === latest.automatic_login).length
        : 0
    readonly property string reason: {
        const problem = (details.problems || []).find(item => item.key === "measurement");
        return problem ? (problem.text || problem.output || kcm.label("no-record")) : kcm.label("no-record");
    }

    function waitForBoot(row) {
        if (!row.usable_from_kernel_us)
            return null;
        if (row.automatic_login)
            return row.usable_from_kernel_us;
        return row.greeter_from_kernel_us
             ? row.greeter_from_kernel_us + row.usable_from_kernel_us - row.session_from_kernel_us
             : null;
    }

    function moment(value) {
        return value === null || value === undefined ? kcm.label("unmeasured") : kcm.seconds(value);
    }

    function finding(item) {
        switch (item.kind) {
        case "slow-boot": return kcm.label("slow-boot").arg(kcm.seconds(item.duration_us)).arg(kcm.seconds(item.baseline_us));
        case "slow-unit": return kcm.label("slow-unit").arg(item.unit).arg(kcm.seconds(item.duration_us)).arg(kcm.seconds(item.baseline_us));
        case "drive-timeout": return kcm.label("drive-timeout").arg(item.source).arg(item.mount);
        default: return kcm.label("failed-unit").arg(item.unit);
        }
    }

    header: Kirigami.InlineMessage {
        padding: Kirigami.Units.smallSpacing
        text: kcm.error
        visible: text.length > 0
        showCloseButton: true
    }
    view: Flickable {
        id: content
        contentWidth: width
        contentHeight: body.implicitHeight + 2 * inset
        readonly property real inset: Kirigami.Units.largeSpacing
        clip: true
        ColumnLayout {
            id: body
            x: content.inset
            y: content.inset
            width: Math.max(0, content.width - 2 * content.inset)
            spacing: Kirigami.Units.largeSpacing

            RowLayout {
                Layout.fillWidth: true
                Kirigami.Heading { level: 2; text: kcm.label("last-start"); Layout.fillWidth: true }
                QQC2.Button {
                    text: kcm.label("plot")
                    icon.name: "view-statistics"
                    onClicked: kcm.plot()
                }
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: !root.latest
                text: root.reason
                type: Kirigami.MessageType.Information
            }
            ColumnLayout {
                Layout.fillWidth: true
                visible: !!root.latest
                Repeater {
                    model: !root.latest ? [] : [
                        {key: "firmware", value: root.moment(root.latest.firmware_us)},
                        {key: "loader", value: root.moment(root.latest.loader_us)},
                        {key: "kernel", value: root.moment(root.latest.kernel_us)},
                        {key: "initrd", value: root.moment(root.latest.initrd_us)},
                        {key: "greeter", value: root.latest.automatic_login ? kcm.label("automatic") : root.moment(root.latest.greeter_from_kernel_us)},
                        {key: "sign-in", value: root.moment(root.latest.session_from_kernel_us)},
                        {key: "shell", value: root.moment(root.latest.desktop_from_kernel_us)},
                        {key: "splash", value: root.moment(root.latest.splash_from_kernel_us)},
                        {key: "ready", value: root.moment(root.latest.usable_from_kernel_us)}
                    ]
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        QQC2.Label { text: kcm.label(modelData.key); Layout.fillWidth: true; wrapMode: Text.Wrap }
                        QQC2.Label { text: modelData.value }
                    }
                }
            }

            Kirigami.Heading { level: 2; text: kcm.label("history") }
            QQC2.Label {
                Layout.fillWidth: true
                text: kcm.label("history-help")
                wrapMode: Text.WordWrap
            }
            Repeater {
                model: root.recorded.slice().reverse()
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    QQC2.Label {
                        text: new Date(modelData.realtime_us / 1000).toLocaleString(Qt.locale(), Locale.ShortFormat)
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                    }
                    QQC2.ProgressBar {
                        Layout.fillWidth: true
                        from: 0
                        to: Math.max(...root.recorded.map(row => root.waitForBoot(row)), 1)
                        value: root.waitForBoot(modelData)
                        Accessible.name: kcm.label("history")
                    }
                    QQC2.Label { text: kcm.seconds(root.waitForBoot(modelData)) }
                }
            }

            Kirigami.Heading { level: 2; text: kcm.label("findings") }
            QQC2.Label {
                Layout.fillWidth: true
                visible: !!root.latest && !root.latest.findings?.length
                text: kcm.label(root.comparableCount < 10 ? "collecting" : "no-findings")
                wrapMode: Text.WordWrap
            }
            Repeater {
                model: root.latest?.findings || []
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    QQC2.Label {
                        Layout.fillWidth: true
                        text: root.finding(modelData)
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                    }
                    QQC2.Button {
                        text: kcm.label("details")
                        onClicked: {
                            dialog.finding = modelData;
                            dialog.open();
                        }
                    }
                }
            }

            Kirigami.Heading { level: 2; text: kcm.label("services") }
            Repeater {
                model: (root.latest?.path || []).filter(unit => unit.unit.endsWith(".service"))
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    ColumnLayout {
                        Layout.fillWidth: true
                        QQC2.Label { Layout.fillWidth: true; text: modelData.unit; textFormat: Text.PlainText; wrapMode: Text.Wrap }
                        QQC2.Label {
                            Layout.fillWidth: true
                            text: kcm.label("unit:" + modelData.unit) || kcm.label("no-description")
                            wrapMode: Text.WordWrap
                        }
                    }
                    QQC2.Label { text: root.moment(modelData.duration_us) }
                }
            }
        }
    }
    Connections {
        target: kcm
        function onPlotReady(url) {
            plotImage.source = url;
            plotDialog.open();
        }
    }
    QQC2.Dialog {
        id: plotDialog
        parent: QQC2.Overlay.overlay
        anchors.centerIn: parent
        width: parent ? parent.width - 2 * Kirigami.Units.largeSpacing : 600
        height: parent ? parent.height - 2 * Kirigami.Units.largeSpacing : 400
        title: kcm.label("plot")
        modal: true
        standardButtons: QQC2.Dialog.Close
        contentItem: QQC2.ScrollView {
            Image {
                id: plotImage
                fillMode: Image.Pad
                Accessible.name: kcm.label("plot")
            }
        }
    }
    QQC2.Dialog {
        id: dialog
        parent: QQC2.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        width: Math.min(parent?.width - 2 * Kirigami.Units.largeSpacing, Kirigami.Units.gridUnit * 39)
        property var finding: null
        readonly property bool canRepair: finding?.kind === "drive-timeout" && !kcm.repaired()
        title: kcm.label("details")
        contentItem: ColumnLayout {
            QQC2.Label {
                Layout.fillWidth: true
                text: dialog.finding ? root.finding(dialog.finding) : ""
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
            }
            QQC2.Label {
                Layout.fillWidth: true
                visible: text.length > 0
                text: dialog.finding?.evidence || ""
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
            }
            QQC2.Label {
                Layout.fillWidth: true
                visible: dialog.finding?.baseline_us !== undefined
                text: kcm.label("spread").arg(kcm.seconds(dialog.finding?.spread_us || 0)).arg(dialog.finding?.samples || 0)
                wrapMode: Text.WordWrap
            }
            QQC2.Label {
                Layout.fillWidth: true
                visible: dialog.canRepair
                text: kcm.label("repair-explain")
                wrapMode: Text.WordWrap
            }
            QQC2.Label {
                Layout.fillWidth: true
                visible: dialog.canRepair
                text: kcm.label("line").arg(dialog.finding?.line || 0)
            }
            Repeater {
                model: dialog.canRepair ? [
                    {label: "before", value: dialog.finding.before},
                    {label: "after", value: dialog.finding.after}
                ] : []
                delegate: ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    QQC2.Label { text: kcm.label(modelData.label) }
                    QQC2.TextArea {
                        Layout.fillWidth: true
                        text: modelData.value
                        textFormat: TextEdit.PlainText
                        wrapMode: TextEdit.Wrap
                        readOnly: true
                        selectByMouse: true
                    }
                }
            }
            RowLayout {
                Layout.alignment: Qt.AlignRight
                QQC2.Button { text: kcm.label("close"); onClicked: dialog.close() }
                QQC2.Button {
                    text: kcm.label("repair")
                    visible: dialog.canRepair
                    enabled: !kcm.busy
                    onClicked: {
                        kcm.repair(dialog.finding.line, dialog.finding.digest);
                        dialog.close();
                    }
                }
            }
        }
    }
}
