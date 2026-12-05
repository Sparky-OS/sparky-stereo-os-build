/*
    SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
// One eye's copy of the room: the same world for both eyes, each with its own camera and its own view of a window
// that declares two views. Units are centimetres; the head stands at headHeight, looking down -Z, up +Y.
import QtQuick
import QtQuick3D
import org.kde.kwin as KWinComponents
import org.sparky.vrhome as VrHome

Node {
    id: room

    required property int eye                // 0 left, 1 right, -1 the one view of an output without eyes
    property quaternion headRotation: Qt.quaternion(1, 0, 0, 0)
    property real headHeight: 160
    property vector3d headPosition: Qt.vector3d(0, headHeight, 0)
    property real eyeSeparation: 0           // centimetres between the two cameras
    property real planeDistance: 100         // the zero-parallax plane, centimetres ahead of the head
    property real horizontalFov: 90          // degrees, of one eye's view
    property real aspect: 1                  // one eye's width / height
    property var layout                      // HomeLayout: the windows around the head
    property bool laserVisible: false
    property vector3d laserHit
    property vector3d laserHand

    readonly property alias camera: camera
    readonly property real planeWidth: 2 * planeDistance * Math.tan(horizontalFov * Math.PI / 360)

    Node {
        id: head
        position: room.headPosition
        rotation: room.headRotation

        // parallel axes, the frustum shifted so the two meet at the plane: a point at infinity is
        // eyeSeparation / planeWidth of the view apart, behind the screen
        FrustumCamera {
            id: camera
            x: room.eye === 0 ? -room.eyeSeparation / 2 : (room.eye === 1 ? room.eyeSeparation / 2 : 0)
            clipNear: 5
            clipFar: 5000
            left: clipNear * (-room.planeWidth / 2 - x) / room.planeDistance
            right: clipNear * (room.planeWidth / 2 - x) / room.planeDistance
            top: clipNear * (room.planeWidth / room.aspect / 2) / room.planeDistance
            bottom: -top
        }
    }

    DirectionalLight {
        eulerRotation.x: -50
        eulerRotation.y: 30
        brightness: 0.8
    }
    DirectionalLight {
        eulerRotation.x: -30
        eulerRotation.y: -150
        brightness: 0.35
    }

    // a plain room of 8 x 8 m, 3 m high
    component Wall: Model {
        source: "#Rectangle"
        property color colour: "#8c9094"
        materials: DefaultMaterial {
            diffuseColor: colour
            cullMode: Material.NoCulling
        }
    }
    Wall { eulerRotation.x: -90; scale: Qt.vector3d(8, 8, 1); colour: "#4b5157" }                                  // floor
    Model {                                                                                                        // ceiling, unlit
        y: 300; eulerRotation.x: 90; scale: Qt.vector3d(8, 8, 1); source: "#Rectangle"
        materials: DefaultMaterial { lighting: DefaultMaterial.NoLighting; diffuseColor: "#5a5e62"; cullMode: Material.NoCulling }
    }
    Wall { y: 150; z: -400; scale: Qt.vector3d(8, 3, 1); colour: "#9aa09a" }                                     // ahead
    Wall { y: 150; z: 400; eulerRotation.y: 180; scale: Qt.vector3d(8, 3, 1); colour: "#9aa09a" }                // behind
    Wall { y: 150; x: -400; eulerRotation.y: 90; scale: Qt.vector3d(8, 3, 1); colour: "#a8a49c" }                // left
    Wall { y: 150; x: 400; eulerRotation.y: -90; scale: Qt.vector3d(8, 3, 1); colour: "#a8a49c" }                // right
    // floor lines every metre, so the room has depth everywhere
    Repeater3D {
        model: 7
        Model {
            required property int index
            source: "#Cube"
            position: Qt.vector3d(0, 0.3, -300 + index * 100)
            scale: Qt.vector3d(8, 0.004, 0.012)
            materials: DefaultMaterial { diffuseColor: "#6d747b" }
        }
    }
    Repeater3D {
        model: 7
        Model {
            required property int index
            source: "#Cube"
            position: Qt.vector3d(-300 + index * 100, 0.3, 0)
            scale: Qt.vector3d(0.012, 0.004, 8)
            materials: DefaultMaterial { diffuseColor: "#6d747b" }
        }
    }
    // a table and a shelf, things to stand among
    Model { source: "#Cube"; position: Qt.vector3d(-150, 37, -150); scale: Qt.vector3d(1.2, 0.74, 0.7); materials: DefaultMaterial { diffuseColor: "#7d6e5d" } }
    Model { source: "#Cube"; position: Qt.vector3d(300, 90, 250); scale: Qt.vector3d(0.4, 1.8, 1.2); materials: DefaultMaterial { diffuseColor: "#6b7d73" } }

    // the desktop's windows, each on its own cylinder around the head at its place of the desktop (HomeLayout)
    Repeater3D {
        model: room.layout
        delegate: Model {
            id: screen
            required property var window
            required property rect rect
            required property real radius
            required property real anchorX
            required property real anchorY
            required property real anchorYaw
            required property real anchorTangent
            required property bool twoViews
            required property rect textureRect
            geometry: VrHome.CylinderPatch {
                rect: screen.rect
                textureRect: screen.textureRect
                radius: screen.radius
                pxPerRadian: room.layout.pxPerRadian
                anchorX: screen.anchorX
                anchorY: screen.anchorY
                anchorYaw: screen.anchorYaw
                anchorTangent: screen.anchorTangent
                headHeight: room.headHeight
            }
            materials: DefaultMaterial {
                lighting: DefaultMaterial.NoLighting
                cullMode: Material.NoCulling
                diffuseMap: Texture {
                    sourceItem: KWinComponents.WindowThumbnail {
                        id: thumbnail
                        client: screen.window
                        // Qt Quick 3D takes the thumbnail's own texture (the window's visible geometry, shadow included);
                        // the patch shows its frame part (textureRect)
                        width: Math.max(1, screen.rect.width)
                        height: Math.max(1, screen.rect.height)
                        // each eye its own view of a window with two
                        Binding {
                            target: thumbnail
                            property: "eye"
                            value: screen.twoViews && room.eye >= 0 ? room.eye + 1 : 0
                            when: "eye" in thumbnail
                        }
                    }
                }
            }
        }
    }

    // the laser: a beam from the hand to the dot where the ray meets something
    Model {
        visible: room.laserVisible
        source: "#Sphere"
        position: room.laserHit
        scale: Qt.vector3d(0.03, 0.03, 0.03)
        materials: DefaultMaterial { lighting: DefaultMaterial.NoLighting; diffuseColor: "#ffd800" }
    }
    Model {
        readonly property vector3d along: room.laserHit.minus(room.laserHand)
        readonly property real length: along.length()
        readonly property vector3d direction: length > 0 ? along.times(1 / length) : Qt.vector3d(0, 1, 0)
        readonly property vector3d axis: Qt.vector3d(0, 1, 0).crossProduct(direction)
        readonly property real angle: Math.acos(Math.max(-1, Math.min(1, direction.y)))
        readonly property real axisLength: axis.length()
        visible: room.laserVisible && length > 1
        source: "#Cylinder"
        position: room.laserHand.plus(along.times(0.5))
        rotation: axisLength > 1e-6 ? Qt.quaternion(Math.cos(angle / 2), axis.x / axisLength * Math.sin(angle / 2), axis.y / axisLength * Math.sin(angle / 2), axis.z / axisLength * Math.sin(angle / 2)) : Qt.quaternion(1, 0, 0, 0)
        scale: Qt.vector3d(0.006, length / 100, 0.006)
        materials: DefaultMaterial { lighting: DefaultMaterial.NoLighting; diffuseColor: "#ffd800" }
    }
}
