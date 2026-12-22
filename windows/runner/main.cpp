#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <timeapi.h>
#include <charconv>

#include "flutter_window.h"
#include "utils.h"

namespace {
#if defined(AONIA_DESIGN_PREVIEW)
constexpr wchar_t kAppTitle[] = L"Aonia · 视觉预览";
constexpr wchar_t kAppMutex[] = L"Local\\Aonia.DesignPreview.Instance";
#else
constexpr wchar_t kAppTitle[] = L"aonia";
constexpr wchar_t kAppMutex[] = L"Local\\Aonia.Main.Instance";
#endif

enum class Launch { primary, forwarded, error };

class MainInstance {
 public:
  ~MainInstance() {
    if (owns_) ReleaseMutex(mutex_);
    if (mutex_) CloseHandle(mutex_);
  }

  Launch Start() {
    mutex_ = CreateMutexW(nullptr, FALSE, kAppMutex);
    if (!mutex_) return Launch::error;
    // The first process owns the mutex before it starts Flutter. Wait briefly
    // for its HWND, or take ownership if it exits before becoming ready.
    for (int attempt = 0; attempt < 100; ++attempt) {
      switch (WaitForSingleObject(mutex_, 50)) {
        case WAIT_OBJECT_0:
        case WAIT_ABANDONED:
          owns_ = true;
          return Launch::primary;
        case WAIT_TIMEOUT:
          break;
        default:
          return Launch::error;
      }
      const HWND window = FindWindowW(kAoniaWindowClass, kAppTitle);
      if (!window) continue;
      DWORD primary = 0;
      GetWindowThreadProcessId(window, &primary);
      if (primary) AllowSetForegroundWindow(primary);
      if (PostMessageW(window, kAoniaActivate, 0, 0)) return Launch::forwarded;
    }
    return Launch::error;
  }

 private:
  HANDLE mutex_ = nullptr;
  bool owns_ = false;
};
class HighResTimerGuard {
 public:
  HighResTimerGuard() : active_(timeBeginPeriod(1) == TIMERR_NOERROR) {}
  ~HighResTimerGuard() {
    if (active_) timeEndPeriod(1);
  }
 private:
  bool active_;
};
}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  auto arguments = GetCommandLineArguments();
  DWORD player_parent = 0;
  bool dynamic_island = false;
  if (!arguments.empty() &&
      (arguments.front() == "--aonia-floating-player" ||
       arguments.front() == "--aonia-dynamic-island")) {
    dynamic_island = arguments.front() == "--aonia-dynamic-island";
    if (arguments.size() != 2) return EXIT_FAILURE;
    const auto& parent = arguments.back();
    const auto end = parent.data() + parent.size();
    const auto parsed = std::from_chars(parent.data(), end, player_parent);
    if (parsed.ec != std::errc{} || parsed.ptr != end || !player_parent) return EXIT_FAILURE;
  }
  MainInstance main_instance;
  if (!player_parent && !dynamic_island) {
    const auto launch = main_instance.Start();
    if (launch != Launch::primary) {
      return launch == Launch::forwarded ? EXIT_SUCCESS : EXIT_FAILURE;
    }
  }
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!player_parent && !dynamic_island &&
      !::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
  HighResTimerGuard high_res_timer;

  flutter::DartProject project(L"data");

  if (player_parent || dynamic_island) {
    project.set_dart_entrypoint(dynamic_island ? "dynamicIslandMain" : "floatingMain");
    // Skia's ANGLE swapchain preserves per-pixel DWM transparency on Windows;
    // Impeller's OpenGLESSDF backend blanks transparent windows.
    project.set_impeller_switch(flutter::ImpellerSwitch::Disabled);
  } else {
    project.set_dart_entrypoint_arguments(std::move(arguments));
  }

  FlutterWindow window(project, player_parent, dynamic_island);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(
      dynamic_island ? aonia::kIslandWidth : player_parent ? 560 : 1140,
      dynamic_island ? aonia::kIslandHeight : player_parent ? 212 : 720);
  if (!window.Create(dynamic_island ? L"Aonia Dynamic Island"
                                    : player_parent ? L"Aonia Player" : kAppTitle,
                    origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    if (window.HandleWorkspaceShortcut(msg)) continue;
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
