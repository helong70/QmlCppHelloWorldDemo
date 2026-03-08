cmake_minimum_required(VERSION 3.16)
project(QmlCppHelloWorld LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)

find_package(Qt6 COMPONENTS Quick QUIET)
if (NOT Qt6_FOUND)
  find_package(Qt5 COMPONENTS Quick REQUIRED)
  set(QT_QUICK Qt5::Quick)
else()
  set(QT_QUICK Qt6::Quick)
endif()

if (Qt6_FOUND)
  qt6_add_resources(QT_RESOURCES qml.qrc)
else()
  qt5_add_resources(QT_RESOURCES qml.qrc)
endif()

add_executable(QmlCppHelloWorld src/main.cpp ${QT_RESOURCES})
target_link_libraries(QmlCppHelloWorld PRIVATE ${QT_QUICK})
