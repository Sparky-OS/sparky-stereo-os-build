# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
plasma_add_applet(org.sparky.stereo.graphicscard
    QML_SOURCES
        qml/main.qml
        qml/config.qml
        qml/configGeneral.qml
    GENERATE_APPLET_CLASS
)
