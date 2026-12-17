cmake_minimum_required(VERSION 3.20)
project(both CXX)
set(CMAKE_CXX_STANDARD 17)
find_package(LiveKit CONFIG REQUIRED)
find_package(Python COMPONENTS Development.Embed Interpreter REQUIRED)
# a library, as a Python extension that uses the C++ SDK
add_library(cpp_side SHARED cpp_side.cpp)
target_link_libraries(cpp_side PRIVATE LiveKit::livekit)
set_target_properties(cpp_side PROPERTIES PREFIX "" WINDOWS_EXPORT_ALL_SYMBOLS ON)
# a C++ application that uses the C++ SDK and embeds Python
add_executable(cpp_app cpp_app.cpp cpp_side.cpp)
target_link_libraries(cpp_app PRIVATE LiveKit::livekit Python::Python)
