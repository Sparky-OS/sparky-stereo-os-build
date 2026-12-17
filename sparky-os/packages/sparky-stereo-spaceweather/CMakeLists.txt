# SPDX-License-Identifier: GPL-3.0-or-later
cmake_minimum_required(VERSION 3.25)
project(sparky-stereo-spaceweather VERSION 0.1.2 LANGUAGES CXX)

find_package(ECM 6.30 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)
include(ECMQmlModule)
find_package(Qt6 6.8 REQUIRED COMPONENTS Core DBus Network Qml Test)
find_package(KF6 6.30 REQUIRED COMPONENTS Config I18n)

add_compile_definitions(SPACEWEATHER_VERSION="${PROJECT_VERSION}" TRANSLATION_DOMAIN="sparky-stereo-spaceweather")

add_library(spaceweathercore STATIC src/core.cpp)
set_target_properties(spaceweathercore PROPERTIES POSITION_INDEPENDENT_CODE ON)
target_link_libraries(spaceweathercore PUBLIC Qt6::Core KF6::ConfigCore)

add_executable(sparky-stereo-spaceweather src/fetcher.cpp)
target_link_libraries(sparky-stereo-spaceweather PRIVATE spaceweathercore Qt6::DBus Qt6::Network KF6::I18n)
install(TARGETS sparky-stereo-spaceweather DESTINATION ${KDE_INSTALL_LIBEXECDIR})

ecm_add_qml_module(spaceweatherplugin URI org.sparky.spaceweather GENERATE_PLUGIN_SOURCE)
target_sources(spaceweatherplugin PRIVATE src/qml/spaceweatheritems.cpp src/qml/spaceweatheritems.h)
target_include_directories(spaceweatherplugin PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src/qml)
target_link_libraries(spaceweatherplugin PRIVATE spaceweathercore Qt6::Qml Qt6::DBus KF6::I18n)
ecm_finalize_qml_module(spaceweatherplugin DESTINATION ${KDE_INSTALL_QMLDIR})

configure_file(data/sparky-stereo-spaceweather.service.in sparky-stereo-spaceweather.service @ONLY)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/sparky-stereo-spaceweather.service data/sparky-stereo-spaceweather.timer
        DESTINATION ${KDE_INSTALL_SYSTEMDUSERUNITDIR})

ki18n_install(po)

if(BUILD_TESTING)
    add_executable(tst_spaceweather tests/tst_spaceweather.cpp src/qml/spaceweatheritems.cpp)
    target_link_libraries(tst_spaceweather PRIVATE spaceweathercore Qt6::Qml Qt6::DBus Qt6::Test KF6::I18n)
    target_compile_definitions(tst_spaceweather PRIVATE FIXTURES="${CMAKE_CURRENT_SOURCE_DIR}/tests/fixtures")
    add_test(NAME tst_spaceweather COMMAND tst_spaceweather)
endif()
