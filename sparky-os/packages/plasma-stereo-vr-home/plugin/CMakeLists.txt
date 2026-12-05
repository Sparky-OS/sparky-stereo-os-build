# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
# SPDX-License-Identifier: GPL-2.0-or-later
# org.sparky.vrhome: what Plasma Stereo VR Home needs from inside KWin's process: the head pose of the paired phone
# and the output it belongs to, the desktop's windows around the head, the laser as KWin's own pointer, the output's
# depth limits, and the problems engine.
cmake_minimum_required(VERSION 3.22)
project(vrhome LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets Qml Quick Quick3D)   # Widgets: KWin::kwin links it
find_package(KWin REQUIRED)
qt_standard_project_setup(REQUIRES 6.8)
qt_add_library(vrhome SHARED)
set_target_properties(vrhome PROPERTIES POSITION_INDEPENDENT_CODE ON)
qt_add_qml_module(vrhome
    URI org.sparky.vrhome
    VERSION 1.0
    PLUGIN_TARGET vrhome
    OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/qml/org/sparky/vrhome
    SOURCES headpose.h headpose.cpp vroutput.h vroutput.cpp laser.h laser.cpp homelayout.h homelayout.cpp
            cylinderpatch.h cylinderpatch.cpp problems.h problems.cpp rigswitches.h rigswitches.cpp
)
target_link_libraries(vrhome PRIVATE Qt6::Quick Qt6::Quick3D KWin::kwin)
# the problems engine's private library, loaded by its path as KWin loads it
set(VRHOME_PROBLEMS_LIBRARY "/usr/lib/${CMAKE_LIBRARY_ARCHITECTURE}/sparky-stereo-problems/libsparky-stereo-problems.so.0" CACHE STRING "libsparky-stereo-problems")
target_compile_definitions(vrhome PRIVATE VRHOME_PROBLEMS_LIBRARY="${VRHOME_PROBLEMS_LIBRARY}")
# a KWin source tree with this home's KWin changes, for a build before its kwin-dev is installed (the rig)
if(KWIN_SOURCE_DIR)
    target_include_directories(vrhome BEFORE PRIVATE ${KWIN_SOURCE_DIR}/src)
endif()
