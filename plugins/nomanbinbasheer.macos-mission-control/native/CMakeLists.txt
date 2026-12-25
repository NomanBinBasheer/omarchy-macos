cmake_minimum_required(VERSION 3.27)
project(missioncontrol CXX)
set(CMAKE_CXX_STANDARD 26)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

add_compile_options(-Wall -Wextra -Wno-unused-parameter -Wno-missing-field-initializers)

find_package(PkgConfig REQUIRED)
pkg_check_modules(deps REQUIRED IMPORTED_TARGET hyprland libdrm libinput libudev pangocairo pixman-1 wayland-server xkbcommon lua)
add_library(missioncontrol SHARED main.cpp)
set_target_properties(missioncontrol PROPERTIES PREFIX "")
# Only the headers: every symbol comes from the running Hyprland.
target_include_directories(missioncontrol SYSTEM PRIVATE ${deps_INCLUDE_DIRS})

enable_testing()
add_executable(swipe-test tests/swipe.cpp)
add_test(NAME swipe COMMAND swipe-test)

# Only for a throwaway Hyprland; never installed.
add_library(probe SHARED EXCLUDE_FROM_ALL tests/probe.cpp)
set_target_properties(probe PROPERTIES PREFIX "")
target_include_directories(probe SYSTEM PRIVATE ${deps_INCLUDE_DIRS})
