// SPDX-License-Identifier: GPL-3.0-or-later
// status-probe.qml: the module's SpaceWeatherStatus in a QML engine without a window, as the Weather Icons page holds it
// (run.sh, case C18); one line each time what the page shows changes: the effective switch and the error line
import QtQml
import org.sparky.spaceweather

QtObject {
    property SpaceWeatherStatus status: SpaceWeatherStatus {
        onChanged: console.log("enabled " + enabled + ", lastError '" + lastError + "'")
    }
    Component.onCompleted: console.log("loaded: enabled " + status.enabled + ", lastError '" + status.lastError + "'")
}
