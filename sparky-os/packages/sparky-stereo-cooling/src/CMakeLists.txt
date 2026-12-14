# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-3.0-or-later
add_library(sparkystereocooling STATIC httpresponse.cpp httpresponse.h coolingservice.cpp coolingservice.h owners.cpp owners.h)
set_target_properties(sparkystereocooling PROPERTIES POSITION_INDEPENDENT_CODE ON)
target_include_directories(sparkystereocooling PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(sparkystereocooling PUBLIC Qt6::Core Qt6::DBus Qt6::Network)

kcmutils_add_qml_kcm(kcm_sparkystereo_cooling SOURCES coolingkcm.cpp coolingkcm.h)
target_link_libraries(kcm_sparkystereo_cooling PRIVATE sparkystereocooling KF6::CoreAddons KF6::I18n KF6::KCMUtils Qt6::Quick Qt6::DBus)
