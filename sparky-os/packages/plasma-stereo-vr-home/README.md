Plasma Stereo VR Home: the desktop's windows around your head, drawn by KWin.

Copyright (C) 2026 Daniel Ramos (Capitain Jack), see the copyright file.

This program is free software: you can redistribute it and/or modify it under the GNU General Public License, version 2 or any later version.

What it does:
-------------
- On the panel of a phone connected in VR mode, from the moment the phone sends where the head looks until it stops for good, the windows of the desktop stand on a cylinder around the head.
  Every other screen keeps showing the desktop.
  A panel that sends no head direction (the Flat Headset) is left as it is.
- On any other screen the home starts and ends with Meta+Ctrl+H, as the Cube does.
- The laser is KWin's own pointer.
  Focus follows it by the person's focus policy, the keyboard types into the focused window, menus, sub-menus, tooltips and dialogs open at their own place in front of their window, and a window moves by its title bar.
  KRunner and the panel's launcher open in front of the person; a program started from them gets its own screen in the home.
- Two hands, switched with Meta+Ctrl+Alt+H: the free laser (the mouse turns the laser inside a cone, the head looks around freely) and the fixed hand (the hand stays on the centre of the view and the mouse turns the body, which is also how a screen without head tracking looks around).
  Meta+Ctrl+Alt+arrows turn the view in steps, and Meta+Ctrl+Alt+Home turns it back to the desktop.
- When the phone stops sending, the view keeps its last direction; after one second the problems engine (sparky-stereo-problems) lists the problem on the Problems page, in the person's language, without a notification.
  When the stop has lasted one and a half seconds it is told with a notification: the first such stop of a phone session, and again only a stop that comes after the head was followed for a minute since the phone last sent again.
  A stop that was told stays listed, and its notification on the screen, at least five seconds, also when the phone sends again sooner; any other stop goes away by itself when the phone sends again.
- A head direction is taken only when its time is known within 50 ms and it is at most 100 ms old; one taken a moment ahead of the computer's clock, within that 50 ms, is taken as new (the rule of the pose socket, the same in KRdp and the OpenXR runtime).

Settings (System Settings, Desktop Effects, Plasma Stereo VR Home):
-------------
- The field of view on a screen without head tracking, 60 degrees by default.
  A phone's field of view belongs to its lenses and is not set here.
- The laser's cone, 30 degrees each side of the view by default.

The rig's switches:
-------------
The edition's proof rig sets these variables in KWin's environment for its controls; a person sets none of them.
Each one that is set is named once in KWin's log when the home loads ("the rig's switch NAME=VALUE is set"), and the home reads no other name.
- VRH_EXCLUSIVE: the home grabs the keyboard and the mouse, as every scene effect did before.
- VRH_ALL_SCREENS: the home draws on every screen.
- VRH_NO_BIND: the head pose is not bound to its phone's screen.
- VRH_NO_POSE: the head pose is not read.
- VRH_NO_LASER: no laser; the pointer is the mouse's alone.
- VRH_NO_TOGGLE: the hand's shortcut does nothing.
- VRH_NO_TRANSIENTS: menus, tooltips and dialogs are left out of the home.
- VRH_NO_FRONT: the launcher stands at its desktop place.
- VRH_NO_PROBLEMS: a stopped head pose is not kept by the problems engine.
- VRH_LAYER_STEP: the step between stacked screens, in cm (0.005 without it).
- VRH_LOG_STATE: the home's state is written to KWin's log while it shows.

The rows of tests/ (the head pose's time rule and how often a stopped pose is told) are built apart from the package, against a built plugin: tests/CMakeLists.txt with HOME_PLUGIN_DIR.

Credits:
-------------
KWin's scene effects (QuickSceneEffect, SceneView) and its input; the Cube's way of starting by a shortcut (Vlad Zahorodnii); the hovered-window finder and the pointer position limiter of KWin merge request 8671 (Stanislav Aleksandrov), carried in the edition's KWin; Plasma's KRunner; the problems engine.
