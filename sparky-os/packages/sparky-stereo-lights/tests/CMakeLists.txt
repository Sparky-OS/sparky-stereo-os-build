# SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
# SPDX-License-Identifier: GPL-2.0-or-later
add_executable(protocoltest protocoltest.cpp)
target_link_libraries(protocoltest PRIVATE openrgbprotocol Qt6::Test)
target_compile_definitions(protocoltest PRIVATE FIXTURES="${CMAKE_CURRENT_SOURCE_DIR}/fixtures")
add_test(NAME protocoltest COMMAND protocoltest)
