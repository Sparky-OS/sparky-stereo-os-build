/*
    SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
// Plasma Stereo VR Home: the desktop's windows around the head, one world seen by two cameras. It is on the output of a
// phone connected in VR mode from the phone's registration to its leaving (every other output stays the desktop), and
// on an untracked output (a monitor, a 3D television) from its shortcut to the next press. The laser is KWin's own
// pointer; the keyboard stays with the focused window; the home takes only its own shortcuts.
import QtQuick
import QtQuick3D
import org.kde.kwin as KWinComponents
import org.sparky.vrhome as VrHome

KWinComponents.SceneEffect {
    id: effect

    stereo: true
    // the home leaves the keyboard and the mouse to the desktop (the rig's red "exclusive" takes them, as every
    // QuickSceneEffect did)
    exclusive: layout.environment("VRH_EXCLUSIVE")

    // The person's options, with their defaults (contents/config/main.xml): the monitor's field of view and the cone
    // the free laser moves in, both in degrees.
    readonly property real monitorFov: effect.configuration.MonitorFieldOfView ?? 60
    readonly property real coneHalfAngle: effect.configuration.LaserCone ?? 30
    // A rig number until the viewer's own field reaches the computer (the phone's panel reply names its lens profile
    // to KRdp, and nothing of it reaches KWin).
    readonly property real headsetFov: 90
    // Defaults of this home (no option yet): the zero-parallax plane (the runtime's default screen plane), the head's
    // height, the desktop's cylinder, the hand's place, the key step, the mouse's gains.
    readonly property real planeDistance: 100
    readonly property real headHeight: 160
    readonly property real keyStep: 15
    readonly property real aimGain: 0.05       // degrees of the free laser per pixel of the mouse's motion
    readonly property real turnGain: 0.1       // degrees of the body's turn per pixel, the fixed hand
    readonly property vector3d handOffset: Qt.vector3d(18, -35, -15)

    // ---- where the home is
    property int outputsSerial: 0
    Connections {
        target: KWinComponents.Workspace
        function onScreensChanged() { effect.outputsSerial++; }
    }
    readonly property var trackedOutput: {
        effect.outputsSerial;
        return headPose.registered && !layout.environment("VRH_NO_BIND") ? VrHome.VrOutput.outputForPoseId(headPose.outputId) : null;
    }
    property var untrackedOutputs: []
    readonly property var homeScreens: {
        const list = [];
        for (const output of untrackedOutputs) {
            if (KWinComponents.Workspace.screens.includes(output)) list.push(output);
        }
        if (trackedOutput && !list.includes(trackedOutput)) list.push(trackedOutput);
        return list;
    }
    // the rig's red "allscreens": every output, as before the screens property
    screens: layout.environment("VRH_ALL_SCREENS") ? KWinComponents.Workspace.screens : homeScreens
    visible: homeScreens.length > 0
    onTrackedOutputChanged: {
        if (trackedOutput) {
            log("VR home: the phone's pose source belongs to " + VrHome.VrOutput.name(trackedOutput) + " (output id " + headPose.outputId + "): the home is on it");
        } else if (headPose.registered) {
            log("VR home: a pose source is registered for the output id " + headPose.outputId + ", which no output carries: nothing changes");
        } else {
            log("VR home: no pose source: no output shows the home by the phone");
        }
    }
    onHomeScreensChanged: {
        log("VR home: shown on [" + homeScreens.map(o => VrHome.VrOutput.name(o)).join(", ") + "]");
        Qt.callLater(effect.castLaser);
    }
    // the output whose head carries the laser: the tracked one first
    readonly property var laserOutput: trackedOutput ? trackedOutput : (homeScreens.length > 0 ? homeScreens[0] : null)

    function log(line) { layout.log(line); }

    // ---- the head, the body and the hand
    VrHome.HeadPose {
        id: headPose
        active: !layout.environment("VRH_NO_POSE")
        outputName: effect.trackedOutput ? VrHome.VrOutput.name(effect.trackedOutput) : ""
    }
    // "free": the laser moves in a cone around the view and the head is free (the state at start);
    // "fixed": the hand is fixed on the centre of the view and the mouse turns the body, as a game's mouse look
    property string hand: "free"
    property real torsoYaw: 0       // degrees, positive to the left
    property real torsoPitch: 0     // degrees, positive up
    property real keyYaw: 0
    property real keyPitch: 0
    property vector2d aim: Qt.vector2d(0, 0)   // the free laser's turn in the cone, degrees (yaw left, pitch up)

    readonly property quaternion torsoRotation: Quaternion.fromEulerAngles(torsoPitch, torsoYaw, 0)
    function headRotationOf(output) {
        const head = (output && output === trackedOutput) ? headPose.orientation : Quaternion.fromEulerAngles(keyPitch, keyYaw, 0);
        return torsoRotation.times(head);
    }
    readonly property quaternion laserHead: { headPose.orientation; keyYaw; keyPitch; return headRotationOf(laserOutput); }
    readonly property vector3d viewForward: laserHead.times(Qt.vector3d(0, 0, -1))

    // ---- the windows around the head
    VrHome.HomeLayout {
        id: layout
        running: effect.visible
        homeScreens: effect.homeScreens
        headHeight: effect.headHeight
        // centimetres between a window and the one stacked on it. Measured (rig part layers, AMD and NVIDIA): the stack
        // draws in its order at every step from -0.5 to 2 cm, so the order comes from drawing order; 0.005 cm is ten times
        // what a 24-bit depth buffer resolves at 200 cm, so the order also holds where the depth test decides (a window
        // patch without alpha). VRH_LAYER_STEP sets it for the rig.
        layerStep: layout.environmentNumber("VRH_LAYER_STEP", 0.005)
        viewYaw: Math.atan2(-effect.viewForward.x, -effect.viewForward.z)
        viewPitch: Math.asin(Math.max(-1, Math.min(1, effect.viewForward.y)))
        onLayoutChanged: Qt.callLater(effect.castLaser)
    }
    readonly property QtObject homeLayout: layout

    // ---- the laser: KWin's own pointer
    VrHome.LaserInput {
        id: laser
        active: effect.visible && !layout.environment("VRH_NO_LASER")
        onRelativeMotion: delta => effect.moved(delta)
    }
    property bool laserHit: false
    property vector3d laserScene
    property var laserWindow: null
    readonly property vector3d laserHand: Qt.vector3d(0, headHeight, 0).plus(laserHead.times(handOffset))

    function rayDirection() {
        if (hand === "fixed") {
            return viewForward;
        }
        return laserHead.times(Quaternion.fromEulerAngles(aim.y, aim.x, 0)).times(Qt.vector3d(0, 0, -1));
    }
    // aim the laser; inside the mouse's own motion (moving false) the limiter gives KWin the new place
    function castLaser(moving) {
        if (!effect.visible) return;
        const direction = rayDirection();
        const origin = Qt.vector3d(0, headHeight, 0);
        const result = layout.cast(origin, direction);
        laserHit = result.hit;
        laserWindow = result.hit ? result.window : null;
        // a ray from the head's axis meets every cylinder at the same yaw and tangent, so where it meets no window
        // the pointer still follows it across the desktop, over no window, and the laser ends on the home's cylinder
        const across = Math.sqrt(direction.x * direction.x + direction.z * direction.z);
        laserScene = result.hit ? result.scene
            : origin.plus(direction.times(Math.min(layout.radius / Math.max(across, 1e-6), 2 * layout.radius)));
        const global = result.hit ? result.global
            : layout.desktopPoint(Math.atan2(-direction.x, -direction.z), across > 1e-6 ? direction.y / across : 0);
        if (moving === false) {
            laser.setTarget(global, laserWindow);
        } else {
            laser.aimAt(global, laserWindow);
        }
        const pointerOutput = KWinComponents.Workspace.screenAt(global);
        laser.cursorHidden = pointerOutput !== null && homeScreens.includes(pointerOutput);
    }
    function moved(delta) {
        if (hand === "fixed") {
            torsoYaw -= delta.x * turnGain;
            torsoPitch = Math.max(-80, Math.min(80, torsoPitch - delta.y * turnGain));
        } else {
            aim = Qt.vector2d(Math.max(-coneHalfAngle, Math.min(coneHalfAngle, aim.x - delta.x * aimGain)),
                              Math.max(-coneHalfAngle, Math.min(coneHalfAngle, aim.y - delta.y * aimGain)));
        }
        castLaser(false);
    }
    onLaserHeadChanged: castLaser()

    // ---- the home's own shortcuts (KWin's global shortcuts, changeable in System Settings)
    KWinComponents.ShortcutHandler {
        name: "Plasma Stereo VR Home"
        text: i18nd("plasma-stereo-vr-home", "Toggle Plasma Stereo VR Home on this screen")
        sequence: "Meta+Ctrl+H"
        onActivated: effect.toggleHere()
    }
    KWinComponents.ShortcutHandler {
        name: "Plasma Stereo VR Home: hand"
        text: i18nd("plasma-stereo-vr-home", "Plasma Stereo VR Home: switch between the free laser and the fixed hand")
        sequence: "Meta+Ctrl+Alt+H"
        onActivated: effect.switchHand()
    }
    KWinComponents.ShortcutHandler {
        name: "Plasma Stereo VR Home: look left"
        text: i18nd("plasma-stereo-vr-home", "Plasma Stereo VR Home: look left")
        sequence: "Meta+Ctrl+Alt+Left"
        onActivated: effect.look(effect.keyStep, 0)
    }
    KWinComponents.ShortcutHandler {
        name: "Plasma Stereo VR Home: look right"
        text: i18nd("plasma-stereo-vr-home", "Plasma Stereo VR Home: look right")
        sequence: "Meta+Ctrl+Alt+Right"
        onActivated: effect.look(-effect.keyStep, 0)
    }
    KWinComponents.ShortcutHandler {
        name: "Plasma Stereo VR Home: look up"
        text: i18nd("plasma-stereo-vr-home", "Plasma Stereo VR Home: look up")
        sequence: "Meta+Ctrl+Alt+Up"
        onActivated: effect.look(0, effect.keyStep)
    }
    KWinComponents.ShortcutHandler {
        name: "Plasma Stereo VR Home: look down"
        text: i18nd("plasma-stereo-vr-home", "Plasma Stereo VR Home: look down")
        sequence: "Meta+Ctrl+Alt+Down"
        onActivated: effect.look(0, -effect.keyStep)
    }
    KWinComponents.ShortcutHandler {
        name: "Plasma Stereo VR Home: face the desktop"
        text: i18nd("plasma-stereo-vr-home", "Plasma Stereo VR Home: face the desktop")
        sequence: "Meta+Ctrl+Alt+Home"
        onActivated: effect.faceDesktop()
    }

    function toggleHere() {
        const output = KWinComponents.Workspace.activeScreen;
        if (!output) return;
        if (output === trackedOutput) {
            log("VR home: " + VrHome.VrOutput.name(output) + " shows the home while its phone is connected; the shortcut leaves it");
            return;
        }
        const list = untrackedOutputs.slice();
        const at = list.indexOf(output);
        if (at >= 0) list.splice(at, 1); else list.push(output);
        untrackedOutputs = list;
        log("VR home: the shortcut " + (at >= 0 ? "ends" : "starts") + " the home on " + VrHome.VrOutput.name(output));
    }
    function switchHand() {
        if (layout.environment("VRH_NO_TOGGLE")) {
            log("VR home: the hand's shortcut does nothing (VRH_NO_TOGGLE)");
            return;
        }
        hand = hand === "free" ? "fixed" : "free";
        aim = Qt.vector2d(0, 0);
        log("VR home: the hand is " + (hand === "free" ? "the free laser in a cone of " + coneHalfAngle + " degrees" : "fixed on the centre of the view, the mouse turns the body"));
        castLaser();
    }
    function look(yaw, pitch) {
        keyYaw += yaw;
        keyPitch = Math.max(-80, Math.min(80, keyPitch + pitch));
        log("VR home: head of the untracked outputs turned by keys to yaw " + keyYaw + " pitch " + keyPitch);
    }
    function faceDesktop() {
        torsoYaw = 0; torsoPitch = 0; keyYaw = 0; keyPitch = 0; aim = Qt.vector2d(0, 0);
        log("VR home: facing the desktop");
        castLaser();
    }
    // the rig's reading of the state, by D-Bus-free means: the log
    function state() {
        return "hand " + hand + " torso " + torsoYaw.toFixed(4) + "," + torsoPitch.toFixed(4) + " keys " + keyYaw + "," + keyPitch
            + " aim " + aim.x.toFixed(4) + "," + aim.y.toFixed(4) + " pointer " + laser.pointer.x.toFixed(2) + "," + laser.pointer.y.toFixed(2)
            + " window " + (laserWindow ? laserWindow.caption : "none");
    }
    Timer {
        interval: 200
        repeat: true
        running: effect.visible && layout.environment("VRH_LOG_STATE")
        onTriggered: effect.log("VR home state: " + effect.state())
    }

    delegate: Item {
        id: view

        readonly property var output: KWinComponents.SceneView.screen
        readonly property bool twoEyes: KWinComponents.SceneView.stereo
        readonly property bool headset: VrHome.VrOutput.isHeadset(output)
        readonly property real eyeWidth: twoEyes ? width / 2 : width
        readonly property real fov: headset ? effect.headsetFov : effect.monitorFov
        readonly property real sunkFraction: VrHome.VrOutput.sunkLimit(output) / 1920
        readonly property real planeWidth: 2 * effect.planeDistance * Math.tan(fov * Math.PI / 360)
        readonly property real eyeSeparation: twoEyes ? sunkFraction * planeWidth : 0
        readonly property quaternion headRotation: { headPose.orientation; effect.keyYaw; effect.keyPitch; effect.torsoRotation; return effect.headRotationOf(output); }

        Component.onCompleted: {
            effect.log("VR home on " + VrHome.VrOutput.name(output) + ": " + (headset ? "headset (head from the pose stream)" : "no head tracking (head from the shortcuts)")
                + ", " + (twoEyes ? "two eyes of " : "one view of ") + eyeWidth + "x" + height
                + ", sunk limit " + VrHome.VrOutput.sunkLimit(output).toFixed(3) + " px of a 1920 view"
                + ", SceneView.stereoSunk " + KWinComponents.SceneView.stereoSunk.toFixed(3) + " px of this " + KWinComponents.SceneView.screen.geometry.width + " view"
                + ", plane " + effect.planeDistance + " cm, field " + fov + " degrees, eye separation " + eyeSeparation.toFixed(4) + " cm");
            if (headset) {
                headPose.watchRendering(view);
                headPose.watchOutput(output);
            }
        }

        Repeater {
            id: eyes
            model: view.twoEyes ? 2 : 1
            View3D {
                required property int index
                x: index * view.eyeWidth
                width: view.eyeWidth
                height: view.height
                camera: room.camera
                environment: SceneEnvironment {
                    backgroundMode: SceneEnvironment.Color
                    clearColor: "#202428"
                    tonemapMode: SceneEnvironment.TonemapModeNone
                }
                Room {
                    id: room
                    eye: view.twoEyes ? index : -1
                    headRotation: view.headRotation
                    headHeight: effect.headHeight
                    eyeSeparation: view.eyeSeparation
                    planeDistance: effect.planeDistance
                    horizontalFov: view.fov
                    aspect: view.eyeWidth / view.height
                    layout: effect.homeLayout
                    laserVisible: laser.active && view.output === effect.laserOutput
                    laserHit: effect.laserScene
                    laserHand: effect.laserHand
                }
            }
        }
    }
}
