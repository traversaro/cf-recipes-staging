cmake_minimum_required(VERSION 3.16)
project(llama-consumer CXX)
set(CMAKE_CXX_STANDARD 17)

find_package(llama 1.0 REQUIRED)

add_executable(llama-consumer llama-consumer.cpp)
target_link_libraries(llama-consumer PRIVATE llama)
