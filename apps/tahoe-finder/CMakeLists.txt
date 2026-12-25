cmake_minimum_required(VERSION 3.22)
project(tahoe-finder VERSION 1.0.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

find_package(Qt6 REQUIRED COMPONENTS
    Core
    DBus
    Gui
    Qml
    Quick
    QuickControls2
    Svg
    Multimedia
    Concurrent
    Test
)
find_package(PkgConfig REQUIRED)
pkg_check_modules(POPPLER_QT6 REQUIRED IMPORTED_TARGET poppler-qt6)

set(FINDER_CORE_SOURCES
    src/theme.h
    src/theme.cpp
    src/tagstore.h
    src/tagstore.cpp
    src/thumbprovider.h
    src/thumbprovider.cpp
    src/filemodel.h
    src/filemodel.cpp
    src/finderbackend.h
    src/finderbackend.cpp
    src/portalchooser.h
    src/portalchooser.cpp
    src/filemanagerservice.h
    src/filemanagerservice.cpp
)

add_library(tahoe_finder_core STATIC ${FINDER_CORE_SOURCES})
target_include_directories(tahoe_finder_core PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_compile_options(tahoe_finder_core PRIVATE -Wall -Wextra -Wno-unused-parameter)
target_link_libraries(tahoe_finder_core PUBLIC
    Qt6::Core
    Qt6::DBus
    Qt6::Gui
    Qt6::Qml
    Qt6::Quick
    Qt6::QuickControls2
    Qt6::Svg
    Qt6::Multimedia
    Qt6::Concurrent
    PkgConfig::POPPLER_QT6
)

add_executable(tahoe-finder
    src/main.cpp
    src/resources.qrc
)
target_compile_options(tahoe-finder PRIVATE -Wall -Wextra -Wno-unused-parameter)
target_link_libraries(tahoe-finder PRIVATE tahoe_finder_core)

install(TARGETS tahoe-finder RUNTIME DESTINATION bin)
install(FILES share/tahoe-finder.desktop DESTINATION share/applications)

enable_testing()
add_executable(tahoe_finder_tests
    tests/finder_tests.cpp
    src/resources.qrc
)
target_compile_options(tahoe_finder_tests PRIVATE -Wall -Wextra -Wno-unused-parameter)
target_link_libraries(tahoe_finder_tests PRIVATE tahoe_finder_core Qt6::Test)
add_test(NAME tahoe_finder_tests COMMAND tahoe_finder_tests)
