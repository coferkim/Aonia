cmake_minimum_required(VERSION 3.22.1)
project(aonia_fx LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

add_library(aonia_fx SHARED
    android_fx_jni.cpp
)

target_include_directories(aonia_fx PRIVATE
    "${CMAKE_CURRENT_SOURCE_DIR}/../../../../../../windows/runner/portable_audio_fx"
)

target_compile_options(aonia_fx PRIVATE
    -O3
    -fvisibility=hidden
    -Wall
    -Wextra
)
