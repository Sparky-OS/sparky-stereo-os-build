# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
add_library(openrgbprotocol STATIC openrgbprotocol.cpp openrgbprotocol.h)
set_target_properties(openrgbprotocol PROPERTIES POSITION_INDEPENDENT_CODE ON)
target_include_directories(openrgbprotocol PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(openrgbprotocol PUBLIC Qt6::Core)

ecm_add_qml_module(sparkystereolightsqml URI "org.sparky.stereo.lights" VERSION 1.0 GENERATE_PLUGIN_SOURCE DEPENDENCIES QtCore)
target_sources(sparkystereolightsqml PRIVATE openrgblights.cpp openrgblights.h)
target_link_libraries(sparkystereolightsqml PRIVATE openrgbprotocol Qt6::Network Qt6::Qml KF6::ConfigCore KF6::I18n)
ecm_finalize_qml_module(sparkystereolightsqml)
