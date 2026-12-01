# Row 1016's two-daemon proof (tests/sparky-stereo-hotspot): built inside a copy of KDE Connect's tree as its
# tests/hotspotasker folder (tools/kdc-build.sh in the lane adds the subdirectory), never installed.
kcoreaddons_add_plugin(kdeconnect_hotspotasker SOURCES askerplugin.cpp INSTALL_NAMESPACE kdeconnect-asker)
target_link_libraries(kdeconnect_hotspotasker kdeconnectcore KF6::CoreAddons)
# its own folder, so the asker loads this plugin and none of the computer's
set_target_properties(kdeconnect_hotspotasker PROPERTIES LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/asker-plugins/kdeconnect)
add_executable(hotspot-asker asker.cpp)
target_link_libraries(hotspot-asker kdeconnectcore KF6::CoreAddons Qt::Core Qt::Network)
