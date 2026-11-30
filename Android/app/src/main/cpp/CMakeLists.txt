cmake_minimum_required(VERSION 3.22)
project(flusso_jni C CXX)

# Handy's engine (the same submodule the Mac app uses), CPU backend only.
set(TRANSCRIBE_SRC ${CMAKE_CURRENT_SOURCE_DIR}/../../../../../Vendor/transcribe.cpp)
set(TRANSCRIBE_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(TRANSCRIBE_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(TRANSCRIBE_BUILD_TOOLS OFF CACHE BOOL "" FORCE)
set(TRANSCRIBE_BUILD_SHARED OFF CACHE BOOL "" FORCE)
set(TRANSCRIBE_USE_SYSTEM_BLAS OFF CACHE BOOL "" FORCE)
set(TRANSCRIBE_INSTALL OFF CACHE BOOL "" FORCE)
set(GGML_NATIVE OFF CACHE BOOL "" FORCE)
# dotprod + fp16: every arm64 phone since ~2018. No i8mm, so ggml keeps
# tinyBLAS (the fast Q8_0 CPU path).
set(GGML_CPU_ARM_ARCH "armv8.2-a+dotprod+fp16" CACHE STRING "" FORCE)
set(CMAKE_BUILD_TYPE Release CACHE STRING "" FORCE)
add_subdirectory(${TRANSCRIBE_SRC} transcribe)
# transcribe.cpp points its public headers at CMAKE_SOURCE_DIR, which is
# this project when it is a subdirectory.
target_include_directories(transcribe PUBLIC ${TRANSCRIBE_SRC}/include)

add_library(flusso SHARED flusso_jni.cpp)
target_link_libraries(flusso PRIVATE transcribe log)
target_compile_options(flusso PRIVATE -O2)
