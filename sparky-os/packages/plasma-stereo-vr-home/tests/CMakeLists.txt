# SPDX-FileCopyrightText: 2026 Daniel Campos Ramos <Capitain_Jack@yahoo.com>
# SPDX-License-Identifier: GPL-2.0-or-later
# The home's head pose rows (row 1301, continuation 3; row 1308): the plugin's own HeadPose and Problems, built alone
# with ASan and UBSan, on a real socket and the real problems engine. Not part of the package's build (the top
# CMakeLists.txt does not add this folder): it is configured by hand, as the edition's rig does:
#   cmake -S tests -B /tmp/rows -G Ninja [-DHOME_PLUGIN_DIR=/an/older/plugin] && cmake --build /tmp/rows
#   /tmp/rows/headpose-rows time
#   /tmp/rows/headpose-rows message SCHEDULE     (in a session bus with the notifier running; the schedules are listed
#   in headpose-rows.cpp, messageRows: three-drops, late-first-pose, stood-400, five-stops-2s, late-first-pose-2s,
#   short-then-2s, stop-1.6s, stop-10s, five-stops-1.3s)
# HOME_PLUGIN_DIR lets the same rows run on another generation's plugin sources (0.2.0's, for the red).
cmake_minimum_required(VERSION 3.22)
project(vrhome-rows LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(HOME_PLUGIN_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../plugin" CACHE PATH "the plugin's sources to test")
find_package(ECM 6.0 REQUIRED NO_MODULE)
list(APPEND CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Widgets Qml QmlIntegration Quick Quick3D)
find_package(KWin REQUIRED)
add_executable(headpose-rows headpose-rows.cpp ${HOME_PLUGIN_DIR}/headpose.h ${HOME_PLUGIN_DIR}/headpose.cpp ${HOME_PLUGIN_DIR}/problems.cpp)
target_include_directories(headpose-rows PRIVATE ${HOME_PLUGIN_DIR})
target_link_libraries(headpose-rows PRIVATE Qt6::Quick KWin::kwin)
target_compile_options(headpose-rows PRIVATE -Wall -Wextra -Werror -fsanitize=address,undefined -fno-omit-frame-pointer)
target_link_options(headpose-rows PRIVATE -fsanitize=address,undefined)
