# SPDX-License-Identifier: GPL-3.0-or-later
# The recipe's own tools (not built by the package): cmake -S tools -B BUILD && cmake --build BUILD
cmake_minimum_required(VERSION 3.20)
project(weather-icon-tools CXX)
set(CMAKE_CXX_STANDARD 20)
find_package(Qt6 REQUIRED COMPONENTS Gui Quick)
find_package(StereoLayer REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(JXL REQUIRED IMPORTED_TARGET libjxl)
add_executable(weather-loop-frames weather-loop-frames.cpp)
target_link_libraries(weather-loop-frames Qt6::Gui Stereo::Layer PkgConfig::JXL)
add_executable(strengthen-weather-loop strengthen-weather-loop.cpp)
target_link_libraries(strengthen-weather-loop Qt6::Gui Stereo::Layer PkgConfig::JXL)
