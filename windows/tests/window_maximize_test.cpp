#include "../runner/window_maximize.h"

#include <cstdlib>
#include <iostream>
#include <string>

namespace {

void Check(bool ok, const char* message) {
  if (!ok) {
    std::cerr << message << '\n';
    std::exit(EXIT_FAILURE);
  }
}

bool SameRect(const RECT& a, const RECT& b) {
  return a.left == b.left && a.top == b.top && a.right == b.right &&
         a.bottom == b.bottom;
}

void TestWorkAreaMath() {
  const RECT monitor{0, 0, 1920, 1080};
  const RECT visible_taskbar{0, 0, 1920, 1032};

  // Visible taskbar: rcWork already excludes taskbar, must stay unchanged.
  Check(SameRect(aonia::AdjustWorkAreaForAutoHideTaskbar(
                     monitor, visible_taskbar, true, ABE_BOTTOM, true),
                 visible_taskbar),
        "visible taskbar work area should not be altered");

  // Auto-hide taskbar on bottom of this monitor reserves 1px.
  const RECT bottom_inset{0, 0, 1920, 1079};
  Check(SameRect(aonia::AdjustWorkAreaForAutoHideTaskbar(
                     monitor, monitor, true, ABE_BOTTOM, true),
                 bottom_inset),
        "auto-hide bottom taskbar should inset bottom by 1px");

  // Auto-hide taskbar on a different monitor should not inset this monitor.
  Check(SameRect(aonia::AdjustWorkAreaForAutoHideTaskbar(
                     monitor, monitor, true, ABE_BOTTOM, false),
                 monitor),
        "auto-hide taskbar on another monitor should not inset this monitor");

  // ApplyMaximizedMinMaxInfo maps secondary monitor rcWork relative to monitor.
  const RECT sec_monitor{1920, 0, 4480, 1440};
  const RECT sec_work{1920, 48, 4480, 1440};
  MINMAXINFO info{};
  info.ptMaxTrackSize = {1920, 1080};
  aonia::ApplyMaximizedMinMaxInfo(info, sec_monitor, sec_work);
  Check(info.ptMaxPosition.x == 0 && info.ptMaxPosition.y == 48,
        "secondary monitor ptMaxPosition should be relative to rcMonitor");
  Check(info.ptMaxSize.x == 2560 && info.ptMaxSize.y == 1392,
        "secondary monitor ptMaxSize should match rcWork size");
  Check(info.ptMaxTrackSize.x == 2560 && info.ptMaxTrackSize.y == 1392,
        "ptMaxTrackSize should expand to fit maximized work area");
}

bool fullscreen = false;
int resize_events = 0;
LRESULT CALLBACK TestWndProc(HWND hwnd, UINT msg, WPARAM wparam, LPARAM lparam) {
  if (msg == WM_SIZE) ++resize_events;
  if (fullscreen && msg == WM_NCCALCSIZE && wparam) return 0;
  if (fullscreen) return DefWindowProc(hwnd, msg, wparam, lparam);
  if (msg == WM_GETMINMAXINFO) {
    DefWindowProc(hwnd, msg, wparam, lparam);
    auto* limits = reinterpret_cast<MINMAXINFO*>(lparam);
    const HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
    MONITORINFO mi{sizeof(MONITORINFO)};
    if (monitor && GetMonitorInfo(monitor, &mi)) {
      const RECT work = aonia::MaximizedWorkArea(hwnd);
      aonia::ApplyMaximizedMinMaxInfo(*limits, mi.rcMonitor, work);
    }
    return 0;
  }
  if (msg == WM_NCCALCSIZE && wparam) {
    auto* params = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
    if (IsZoomed(hwnd)) {
      params->rgrc[0] = aonia::MaximizedWorkAreaForRect(params->rgrc[0]);
      return 0;
    }
    const LONG top = params->rgrc[0].top;
    DefWindowProc(hwnd, msg, wparam, lparam);
    params->rgrc[0].top = top;
    return 0;
  }
  return DefWindowProc(hwnd, msg, wparam, lparam);
}

void CheckPlayerExit(HWND hwnd) {
  const BOOL zoomed = IsZoomed(hwnd);
  aonia::FullscreenFrame frame;
  RECT screen{};
  Check(frame.Capture(hwnd, screen), "capture player frame");
  RECT original_client{};
  GetClientRect(hwnd, &original_client);
  fullscreen = true;
  Check(frame.Enter(hwnd, screen), "apply fullscreen");
  RECT rect{};
  GetWindowRect(hwnd, &rect);
  Check(SameRect(rect, screen), "fullscreen must cover the monitor");
  resize_events = 0;
  fullscreen = false;
  frame.Restore(hwnd);
  Check(resize_events <= 1, "exit must resize the surface at most once");
  Check(IsZoomed(hwnd) == zoomed, "exit must preserve maximize state");
  GetWindowRect(hwnd, &rect);
  Check(SameRect(rect, frame.bounds), "exit must recover the original bounds");
  GetClientRect(hwnd, &rect);
  Check(SameRect(rect, original_client), "exit must recover client dimensions");
  WINDOWPLACEMENT after{sizeof(WINDOWPLACEMENT)};
  GetWindowPlacement(hwnd, &after);
  Check(SameRect(after.rcNormalPosition, frame.placement.rcNormalPosition),
        "fullscreen must not overwrite the previous restore target");
}

void TestLiveFramelessMaximize(bool hidden) {
  constexpr wchar_t kClass[] = L"Aonia.TestMaximizeWindow";
  WNDCLASSW wc{};
  wc.lpfnWndProc = TestWndProc;
  wc.hInstance = GetModuleHandleW(nullptr);
  wc.lpszClassName = kClass;
  Check(RegisterClassW(&wc) != 0, "RegisterClassW failed");

  HWND hwnd = CreateWindowW(
      kClass, L"Aonia Maximize Test",
      WS_OVERLAPPEDWINDOW | WS_CLIPCHILDREN,
      100, 100, 800, 600, nullptr, nullptr, wc.hInstance, nullptr);
  Check(hwnd != nullptr, "CreateWindowW failed");
  Check((GetWindowLongPtrW(hwnd, GWL_STYLE) & WS_CAPTION) == WS_CAPTION,
        "frameless top-level window must keep WS_CAPTION for native DWM animations");

  SetWindowPos(hwnd, nullptr, 0, 0, 0, 0, SWP_FRAMECHANGED | SWP_NOMOVE |
               SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
  CheckPlayerExit(hwnd);
  if (hidden) {
    const auto style = GetWindowLongPtr(hwnd, GWL_STYLE);
    Check(aonia::FullscreenFrame::Apply(hwnd, style | WS_MAXIMIZE,
                                       aonia::MaximizedWorkArea(hwnd)),
          "hidden test maximize");
  } else {
    ShowWindow(hwnd, SW_SHOWNOACTIVATE);
    ShowWindow(hwnd, SW_MAXIMIZE);
  }

  Check(IsZoomed(hwnd) != FALSE, "window should report IsZoomed after SW_MAXIMIZE");
  const RECT expected = aonia::MaximizedWorkArea(hwnd);
  RECT client_rect{};
  GetClientRect(hwnd, &client_rect);
  POINT top_left{client_rect.left, client_rect.top};
  POINT bottom_right{client_rect.right, client_rect.bottom};
  ClientToScreen(hwnd, &top_left);
  ClientToScreen(hwnd, &bottom_right);
  const RECT screen_client{top_left.x, top_left.y, bottom_right.x, bottom_right.y};

  // For WS_OVERLAPPEDWINDOW, Windows places the invisible resize frame outside
  // the monitor edges while WM_NCCALCSIZE maps the visible client area to the
  // exact monitor work area (never covering the taskbar).
  Check(SameRect(screen_client, expected),
        "maximized visible client rect must equal monitor work area (not fullscreen)");

  CheckPlayerExit(hwnd);
  if (!hidden) {
    ShowWindow(hwnd, SW_RESTORE);
    Check(IsZoomed(hwnd) == FALSE, "window should leave zoomed state on SW_RESTORE");
  }

  DestroyWindow(hwnd);
  UnregisterClassW(kClass, wc.hInstance);
}

}  // namespace

int main(int argc, char** argv) {
  TestWorkAreaMath();
  TestLiveFramelessMaximize(argc > 1 && std::string(argv[1]) == "--hidden");
  return EXIT_SUCCESS;
}
