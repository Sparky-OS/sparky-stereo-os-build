# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
# SPDX-License-Identifier: GPL-2.0-or-later
# Plasma Stereo VR Home: the KWin effect (QML), its plugin org.sparky.vrhome, the shortcut and settings texts (po/)
# and the problems engine's sentences (lang/, turned into journal catalogs by the package build).
cmake_minimum_required(VERSION 3.22)
project(plasma-stereo-vr-home VERSION 0.2.0 LANGUAGES CXX)
find_package(ECM 6.0 REQUIRED NO_MODULE)
list(APPEND CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
# Qt first: KWin's package links Qt6::Widgets and KI18n's QML target Qt6::QmlIntegration without finding them
find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets Qml QmlIntegration Quick Quick3D)
find_package(KF6I18n REQUIRED)

add_subdirectory(plugin)
install(TARGETS vrhome DESTINATION ${KDE_INSTALL_QMLDIR}/org/sparky/vrhome)
install(FILES ${CMAKE_BINARY_DIR}/qml/org/sparky/vrhome/qmldir ${CMAKE_BINARY_DIR}/qml/org/sparky/vrhome/vrhome.qmltypes
        DESTINATION ${KDE_INSTALL_QMLDIR}/org/sparky/vrhome)
# the effect's package: its folder is named by its id
install(DIRECTORY effect/ DESTINATION ${KDE_INSTALL_DATADIR}/kwin/effects/plasmastereovrhome)
ki18n_install(po)
