# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
add_library(openrgbprotocol STATIC openrgbprotocol.cpp openrgbprotocol.h)
set_target_properties(openrgbprotocol PROPERTIES POSITION_INDEPENDENT_CODE ON)
target_include_directories(openrgbprotocol PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(openrgbprotocol PUBLIC Qt6::Core)

# The module the three entries import: OpenRGB's and LACT's clients, the settings, and the views they share
ecm_add_qml_module(sparkystereolightsqml URI "org.sparky.stereo.lights" VERSION 1.0 GENERATE_PLUGIN_SOURCE
    DEPENDENCIES QtCore QtQuick)
target_sources(sparkystereolightsqml PRIVATE
    openrgblights.cpp openrgblights.h
    lactcard.cpp lactcard.h
    entrysettings.cpp entrysettings.h)
ecm_target_qml_sources(sparkystereolightsqml SOURCES
    qml/LightsStatus.qml
    qml/LightsView.qml
    qml/GraphicsCardStatus.qml
    qml/GraphicsCardView.qml
    qml/SettingsPage.qml)
target_link_libraries(sparkystereolightsqml PRIVATE openrgbprotocol Qt6::DBus Qt6::Network Qt6::Qml Qt6::Quick
    KF6::ConfigCore KF6::CoreAddons KF6::I18n)
ecm_finalize_qml_module(sparkystereolightsqml)
