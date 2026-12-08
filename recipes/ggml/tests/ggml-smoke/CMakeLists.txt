cmake_minimum_required(VERSION 3.16)
project(ggml-smoke CXX)

set(CMAKE_CXX_STANDARD 17)

# Only the core library and its CMake config are needed to build a consumer:
# backends are dynamically loaded at runtime and need not be installed at build time.
find_package(ggml 1.0 REQUIRED)

add_executable(ggml-smoke ggml-smoke.cpp)
target_link_libraries(ggml-smoke PRIVATE ggml::ggml ggml::ggml-base)
