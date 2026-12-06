cmake_minimum_required(VERSION 3.14)
project(runner LANGUAGES CXX)

include(FetchContent)
if(POLICY CMP0135)
  cmake_policy(SET CMP0135 NEW)
endif()
FetchContent_Declare(aonia_webview_sdk
  URL https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/1.0.2903.40/microsoft.web.webview2.1.0.2903.40.nupkg
  URL_HASH SHA256=ef128016dd1e51c59178c827ed5b8aa3322c57afa8675d930f8109505542ad74)
FetchContent_MakeAvailable(aonia_webview_sdk)
set(AONIA_WEBVIEW2_NOTICES
  "${aonia_webview_sdk_SOURCE_DIR}/LICENSE.txt"
  "${aonia_webview_sdk_SOURCE_DIR}/NOTICE.txt"
  PARENT_SCOPE)

add_executable(aonia_updater WIN32 update_helper.cpp)
target_compile_features(aonia_updater PRIVATE cxx_std_17)
target_compile_options(aonia_updater PRIVATE /utf-8 /EHsc /MT)
target_link_libraries(aonia_updater PRIVATE version.lib shell32.lib)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME} WIN32
  "fx_player.cpp"
  "flutter_window.cpp"
  "recognition.cpp"
  "mv_player.cpp"
  "verify_webview.cpp"
  "playback_capture.cpp"
  "media_session.cpp"
  "taskbar_player.cpp"
  "tray_icon.cpp"
  "main.cpp"
  "utils.cpp"
  "win32_window.cpp"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
  "Runner.rc"
  "runner.exe.manifest"
)

# Apply the standard set of build settings. This can be removed for applications
add_dependencies(${BINARY_NAME} aonia_updater)
if (AONIA_DESIGN_PREVIEW)
  target_compile_definitions(${BINARY_NAME} PRIVATE AONIA_DESIGN_PREVIEW)
endif()
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add preprocessor definitions for the build version.
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION=\"${FLUTTER_VERSION}\"")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MAJOR=${FLUTTER_VERSION_MAJOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MINOR=${FLUTTER_VERSION_MINOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_PATCH=${FLUTTER_VERSION_PATCH}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_BUILD=${FLUTTER_VERSION_BUILD}")

# Disable Windows macros that collide with C++ standard library functions.
target_compile_definitions(${BINARY_NAME} PRIVATE "NOMINMAX")

# Add dependency libraries and include directories. Add any application-specific
# dependencies here.
target_link_libraries(${BINARY_NAME} PRIVATE flutter flutter_wrapper_app)
target_include_directories(${BINARY_NAME} SYSTEM PRIVATE "${aonia_webview_sdk_SOURCE_DIR}/build/native/include")
if(FLUTTER_TARGET_PLATFORM STREQUAL "windows-arm64" OR CMAKE_VS_PLATFORM_NAME STREQUAL "ARM64")
  set(WEBVIEW2_ARCH "arm64")
else()
  set(WEBVIEW2_ARCH "x64")
endif()
target_link_libraries(${BINARY_NAME} PRIVATE "${aonia_webview_sdk_SOURCE_DIR}/build/native/${WEBVIEW2_ARCH}/WebView2LoaderStatic.lib" shlwapi.lib version.lib oleaut32.lib)
target_link_libraries(${BINARY_NAME} PRIVATE "dwmapi.lib" "crypt32.lib" "comctl32.lib" "shell32.lib" "gdiplus.lib" "ole32.lib" "uuid.lib" "winmm.lib")
# 实时音效播放引擎：MediaFoundation + WASAPI
target_link_libraries(${BINARY_NAME} PRIVATE "mfplat.lib" "mf.lib" "mfreadwrite.lib" "mfuuid.lib")
target_compile_features(${BINARY_NAME} PRIVATE cxx_std_20)
target_link_libraries(${BINARY_NAME} PRIVATE runtimeobject.lib)
target_compile_options(${BINARY_NAME} PRIVATE /utf-8)
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")

# Run the Flutter tool portions of the build. This must not be removed.
add_dependencies(${BINARY_NAME} flutter_assemble)
