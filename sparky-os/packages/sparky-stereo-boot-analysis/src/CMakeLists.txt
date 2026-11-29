# SPDX-License-Identifier: GPL-3.0-or-later
kcmutils_add_qml_kcm(kcm_sparkystereo_boot SOURCES bootkcm.cpp DISABLE_DESKTOP_FILE_GENERATION)
target_include_directories(kcm_sparkystereo_boot PRIVATE ${PROJECT_BINARY_DIR})
target_link_libraries(kcm_sparkystereo_boot PRIVATE KF6::KCMUtils KF6::CoreAddons Qt6::Core Qt6::Gui Qt6::Quick)
set(metadata ${PROJECT_BINARY_DIR}/kcm_sparkystereo_boot.json)
set(desktop ${CMAKE_CURRENT_BINARY_DIR}/kcm_sparkystereo_boot.desktop)
add_custom_command(OUTPUT ${desktop}
    COMMAND KF6::kcmdesktopfilegenerator ${metadata} ${desktop}
    DEPENDS ${metadata} VERBATIM)
add_custom_target(boot-desktop-file ALL DEPENDS ${desktop})
install(FILES ${desktop} DESTINATION ${KDE_INSTALL_APPDIR})
