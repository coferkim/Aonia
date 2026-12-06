#include "flutter_window.h"
#include "account_protection.h"
#include "mv_player.h"
#include "recognition.h"
#include "verify_webview.h"
#include "window_maximize.h"

#include <optional>
#include <algorithm>
#include <vector>
#include <commctrl.h>
#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <winrt/Windows.Networking.Connectivity.h>
#include <windowsx.h>

#include "flutter/generated_plugin_registrant.h"

namespace {
bool UnmeteredNetwork() {
  using namespace winrt::Windows::Networking::Connectivity;
  try {
    const auto connection = NetworkInformation::GetInternetConnectionProfile();
    if (!connection || connection.GetNetworkConnectivityLevel() !=
                           NetworkConnectivityLevel::InternetAccess) return false;
    const auto cost = connection.GetConnectionCost();
    return cost && cost.NetworkCostType() == NetworkCostType::Unrestricted &&
           !cost.Roaming() && !cost.OverDataLimit() && !cost.ApproachingDataLimit();
  } catch (const winrt::hresult_error&) {
    return false;
  }
}

struct ParentWindow {
  DWORD pid;
  HWND window;
};

BOOL CALLBACK FindParentWindow(HWND window, LPARAM data) {
  auto parent = reinterpret_cast<ParentWindow*>(data);
  DWORD pid = 0;
  GetWindowThreadProcessId(window, &pid);
  if (pid != parent->pid || !IsWindowVisible(window) || GetWindow(window, GW_OWNER)) return TRUE;
  parent->window = window;
  return FALSE;
}

void PositionPlayer(HWND window, DWORD parent_pid) {
  ParentWindow parent{parent_pid, nullptr};
  EnumWindows(FindParentWindow, reinterpret_cast<LPARAM>(&parent));
  MONITORINFO monitor{sizeof(MONITORINFO)};
  GetMonitorInfo(MonitorFromWindow(parent.window, MONITOR_DEFAULTTOPRIMARY), &monitor);
  const RECT area = monitor.rcWork;
  RECT frame = area;
  if (parent.window && !IsIconic(parent.window)) GetWindowRect(parent.window, &frame);
  const auto dpi = GetDpiForWindow(parent.window ? parent.window : window);
  const LONG width = std::min<LONG>(area.right - area.left, MulDiv(520, dpi, 96));
  const LONG height = std::min<LONG>(area.bottom - area.top, MulDiv(192, dpi, 96));
  const LONG left = std::clamp((frame.left + frame.right - width) / 2, area.left, area.right - width);
  const LONG top = std::clamp((frame.top + frame.bottom - height) / 2, area.top, area.bottom - height);
  SetWindowPos(window, HWND_TOPMOST, left, top, width, height, SWP_NOACTIVATE);
}

LRESULT PlayerResizeEdge(HWND window, LPARAM location) {
  if (IsZoomed(window)) return HTCLIENT;
  RECT bounds{};
  GetWindowRect(window, &bounds);
  const LONG edge = MulDiv(6, GetDpiForWindow(window), 96);
  const LONG horizontal = GET_X_LPARAM(location), vertical = GET_Y_LPARAM(location);
  const bool left = horizontal < bounds.left + edge, right = horizontal >= bounds.right - edge;
  if (vertical < bounds.top + edge) return left ? HTTOPLEFT : right ? HTTOPRIGHT : HTTOP;
  if (vertical >= bounds.bottom - edge) return left ? HTBOTTOMLEFT : right ? HTBOTTOMRIGHT : HTBOTTOM;
  return left ? HTLEFT : right ? HTRIGHT : HTCLIENT;
}

LRESULT CALLBACK PlayerViewProc(HWND view, UINT message, WPARAM wparam, LPARAM lparam,
                                UINT_PTR subclass, DWORD_PTR floating) {
  if (floating && message == WM_ERASEBKGND) return 1;
  if (message == WM_NCHITTEST) {
    const HWND parent = GetParent(view);
    const LRESULT edge = PlayerResizeEdge(parent, lparam);
    if (floating && edge != HTCLIENT) return HTTRANSPARENT;
    if (!floating && !IsZoomed(parent) && (GetWindowLongPtr(parent, GWL_STYLE) & WS_THICKFRAME) &&
        (edge == HTTOP || edge == HTTOPLEFT || edge == HTTOPRIGHT)) return HTTRANSPARENT;
  }
  if (message == WM_NCDESTROY) RemoveWindowSubclass(view, PlayerViewProc, subclass);
  return DefSubclassProc(view, message, wparam, lparam);
}

int MonitorRefreshRate(HWND window) {
  MONITORINFOEXW monitor{};
  monitor.cbSize = sizeof(monitor);
  const HMONITOR handle = MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST);
  if (!handle || !GetMonitorInfoW(handle, &monitor)) return 60;
  DEVMODEW mode{};
  mode.dmSize = sizeof(mode);
  if (!EnumDisplaySettingsW(monitor.szDevice, ENUM_CURRENT_SETTINGS, &mode) ||
      mode.dmDisplayFrequency <= 1) {
    return 60;
  }
  return std::clamp<int>(static_cast<int>(mode.dmDisplayFrequency), 60, 480);
}

struct WindowAccentPolicy {
  int accent_state;
  int accent_flags;
  uint32_t gradient_color;  // ABGR
  int animation_id;
};

struct WindowCompositionAttribData {
  int attrib;
  PVOID data;
  SIZE_T size;
};

using SetWindowCompositionAttributeFn = BOOL(WINAPI*)(HWND, WindowCompositionAttribData*);

// Configures true per-pixel alpha transparency for the floating player so
// underlying windows/desktop content remains live and visible even when
// unfocused, with Flutter painting arbitrary smooth pill corners up to
// height / 2 (exact semicircles at minimum height).
bool EnableTransparentGlassWindow(HWND window, bool dark) {
  const MARGINS margins{-1, -1, -1, -1};
  DwmExtendFrameIntoClientArea(window, &margins);

  constexpr DWORD kUseImmersiveDarkMode = 20;
  constexpr DWORD kWindowCornerPreference = 33;
  constexpr DWORD kBorderColor = 34;
  constexpr DWORD kSystemBackdropType = 38;
  constexpr DWORD kCornerDoNotRound = 1;  // Let Flutter render large pill AA corners
  constexpr DWORD kNoBorder = 0xfffffffe; // DWMWA_COLOR_NONE
  constexpr DWORD kBackdropNone = 1;      // Avoid Win11 opaque inactive fallback

  const BOOL dark_attr = dark ? TRUE : FALSE;
  DwmSetWindowAttribute(window, kUseImmersiveDarkMode, &dark_attr, sizeof(dark_attr));
  DwmSetWindowAttribute(window, kBorderColor, &kNoBorder, sizeof(kNoBorder));
  DwmSetWindowAttribute(window, kWindowCornerPreference, &kCornerDoNotRound, sizeof(kCornerDoNotRound));
  DwmSetWindowAttribute(window, kSystemBackdropType, &kBackdropNone, sizeof(kBackdropNone));

  // Clear any legacy accent policy so DirectComposition premultiplied alpha
  // composites cleanly over the real desktop at 165Hz without resize flicker.
  static const auto set_wca = reinterpret_cast<SetWindowCompositionAttributeFn>(
      GetProcAddress(GetModuleHandleW(L"user32.dll"), "SetWindowCompositionAttribute"));
  if (set_wca) {
    WindowAccentPolicy policy{};
    policy.accent_state = 2;  // ACCENT_ENABLE_TRANSPARENTGRADIENT
    policy.accent_flags = 2;
    policy.gradient_color = 0x00000000;  // Fully transparent backing
    WindowCompositionAttribData data{19, &policy, sizeof(policy)};
    set_wca(window, &data);
  }
  return true;
}
}

FlutterWindow::FlutterWindow(const flutter::DartProject& project, DWORD player_parent)
    : project_(project), player_parent_(player_parent) {}

FlutterWindow::~FlutterWindow() {}

void FlutterWindow::ApplyPlayerBackdrop(HWND window) {
  if (!player_parent_) return;
  player_native_backdrop_ = EnableTransparentGlassWindow(window, player_dark_);
  player_native_corner_dip_ = 44;
}

void FlutterWindow::UpdatePlayerRegion(HWND window) {
  if (!player_parent_ || IsIconic(window)) return;
  RECT bounds{};
  if (!GetWindowRect(window, &bounds)) return;
  const LONG width = bounds.right - bounds.left;
  const LONG height = bounds.bottom - bounds.top;
  if (width <= 0 || height <= 0) return;

  const int raw_radius = IsZoomed(window)
      ? 0
      : MulDiv(player_native_corner_dip_, GetDpiForWindow(window), 96);
  const int radius = std::min<int>(raw_radius, static_cast<int>(std::min(width, height) / 2));
  if (region_size_.cx == width && region_size_.cy == height && region_radius_ == radius) return;

  HRGN region = nullptr;
  if (radius > 0) {
    region = CreateRoundRectRgn(0, 0, width + 1, height + 1, radius * 2, radius * 2);
    if (!region) return;
  }
  if (!SetWindowRgn(window, region, IsWindowVisible(window))) {
    if (region) DeleteObject(region);
    return;
  }
  region_size_ = {width, height};
  region_radius_ = radius;
}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  SetWindowPos(GetHandle(), nullptr, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE |
               SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
  if (player_parent_) {
    ApplyPlayerBackdrop(GetHandle());
    PositionPlayer(GetHandle(), player_parent_);
  }
  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  if (!player_parent_) {
    RegisterPlugins(flutter_controller_->engine());
    tray_ = std::make_unique<TrayIcon>(GetHandle());
    taskbar_player_ = std::make_unique<TaskbarPlayer>(GetHandle(), flutter_controller_->engine()->messenger());
    account_channel_ = AccountProtection(flutter_controller_->engine()->messenger());
    recognition_channel_ = RecognitionChannel(GetHandle(), flutter_controller_->engine()->messenger());
    mv_channel_ = MvPlayerChannel(GetHandle(), flutter_controller_->engine()->messenger());
    verify_channel_ = VerifyWebViewChannel(GetHandle(), flutter_controller_->engine()->messenger());
    network_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
        flutter_controller_->engine()->messenger(), "aonia/network", &flutter::StandardMethodCodec::GetInstance());
    network_channel_->SetMethodCallHandler([](const auto& call, auto result) {
      if (call.method_name() == "unmetered") result->Success(flutter::EncodableValue(UnmeteredNetwork()));
      else result->NotImplemented();
    });
  }
  const HWND view = flutter_controller_->view()->GetNativeWindow();
  SetChildContent(view);
  SetWindowSubclass(view, PlayerViewProc, 1, player_parent_ != 0);
  display_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "aonia/display",
      &flutter::StandardMethodCodec::GetInstance());
  display_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "refreshRate") {
      result->Success(flutter::EncodableValue(MonitorRefreshRate(GetHandle())));
      return;
    }
    result->NotImplemented();
  });
  last_monitor_ = MonitorFromWindow(GetHandle(), MONITOR_DEFAULTTONEAREST);

  window_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "aonia/window",
      &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    const auto window = GetHandle();
    const auto& name = call.method_name();
    if (name == "state") {
      result->Success(flutter::EncodableValue(fullscreen_ ? 2 : IsZoomed(window) ? 1 : 0));
      return;
    } else if (name == "refreshRate") {
      result->Success(flutter::EncodableValue(MonitorRefreshRate(window)));
      return;
    } else if (name == "minimize") {
      ShowWindow(window, SW_MINIMIZE);
    } else if (name == "maximize" && !fullscreen_) {
      ShowWindow(window, IsZoomed(window) ? SW_RESTORE : SW_MAXIMIZE);
    } else if (name == "showPlayer" && player_parent_ && call.arguments()) {
      const auto corner = std::get_if<int32_t>(call.arguments());
      if (!corner) {
        result->Error("corner", "Expected a corner radius in logical pixels");
        return;
      }
      ApplyPlayerBackdrop(window);
      UpdatePlayerRegion(window);
      ShowWindow(window, SW_SHOWNOACTIVATE);
      result->Success(flutter::EncodableValue(player_native_corner_dip_));
      return;
    } else if (name == "playerEdge" && player_parent_ && call.arguments()) {
      const auto colors = std::get_if<std::vector<flutter::EncodableValue>>(call.arguments());
      if (!colors || (colors->size() != 2 && colors->size() != 3)) {
        result->Error("colors", "Expected [topLeft, bottomRight] ARGB values");
        return;
      }
      if (colors->size() == 3) {
        if (const auto dark = std::get_if<bool>(&(*colors)[2])) {
          if (*dark != player_dark_) {
            player_dark_ = *dark;
            ApplyPlayerBackdrop(window);
          }
        }
      }
    } else if (name == "allowDock" && player_parent_) {
      AllowSetForegroundWindow(player_parent_);
    } else if (name == "raise") {
      if (tray_) tray_->Restore();
      else {
        if (IsIconic(window)) ShowWindow(window, SW_RESTORE);
        SetForegroundWindow(window);
      }
    } else if ((name == "drag" || (name == "resize" && player_parent_)) && !fullscreen_) {
      ReleaseCapture();
      POINT cursor;
      GetCursorPos(&cursor);
      PostMessage(window, WM_NCLBUTTONDOWN, name == "resize" ? HTBOTTOMLEFT : HTCAPTION, MAKELPARAM(cursor.x, cursor.y));
    } else if (name == "close") {
      PostMessage(window, WM_CLOSE, 0, 0);
    } else if (name == "quit" && tray_) {
      tray_->Quit();
    } else if (name == "fullscreen" && call.arguments()) {
      const auto value = std::get_if<bool>(call.arguments());
      if (value && *value != fullscreen_) {
        fullscreen_ = *value;
        constexpr DWORD corner_preference_attribute = 33;
        if (fullscreen_) {
          placement_.length = sizeof(WINDOWPLACEMENT);
          GetWindowPlacement(window, &placement_);
          stored_style_ = GetWindowLongPtr(window, GWL_STYLE);
          MONITORINFO monitor{sizeof(MONITORINFO)};
          GetMonitorInfo(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST), &monitor);
          const auto& rect = monitor.rcMonitor;
          constexpr DWORD do_not_round = 1;
          DwmSetWindowAttribute(window, corner_preference_attribute, &do_not_round, sizeof(do_not_round));
          SetWindowLongPtr(window, GWL_STYLE,
                           stored_style_ & ~(WS_OVERLAPPEDWINDOW | WS_MAXIMIZE));
          SetWindowPos(window, HWND_TOP, rect.left, rect.top, rect.right - rect.left,
                       rect.bottom - rect.top, SWP_FRAMECHANGED | SWP_NOOWNERZORDER);
        } else {
          constexpr DWORD default_round = 0;
          DwmSetWindowAttribute(window, corner_preference_attribute, &default_round, sizeof(default_round));
          SetWindowLongPtr(window, GWL_STYLE, stored_style_ & ~WS_MAXIMIZE);
          SetWindowPlacement(window, &placement_);
          SetWindowPos(window, nullptr, 0, 0, 0, 0, SWP_FRAMECHANGED | SWP_NOMOVE |
                       SWP_NOSIZE | SWP_NOZORDER | SWP_NOOWNERZORDER);
        }
      }
    } else {
      result->NotImplemented();
      return;
    }
    result->Success();
  });

  if (!player_parent_) flutter_controller_->engine()->SetNextFrameCallback([this]() { Show(); });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  tray_.reset();
  if (recognition_channel_) recognition_channel_->SetMethodCallHandler(nullptr);
  recognition_channel_.reset();
  if (mv_channel_) mv_channel_->SetMethodCallHandler(nullptr);
  mv_channel_.reset();
  if (verify_channel_) verify_channel_->SetMethodCallHandler(nullptr);
  verify_channel_.reset();
  if (network_channel_) network_channel_->SetMethodCallHandler(nullptr);
  network_channel_.reset();
  if (display_channel_) display_channel_->SetMethodCallHandler(nullptr);
  display_channel_.reset();
  taskbar_player_.reset();
  account_channel_.reset();
  window_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::NotifyDisplayRefresh(HWND window) {
  if (!display_channel_) return;
  display_channel_->InvokeMethod(
      "displayChanged",
      std::make_unique<flutter::EncodableValue>(MonitorRefreshRate(window)));
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == kAoniaActivate && tray_) {
    tray_->Restore();
    return 0;
  }
  if (tray_ && tray_->Handle(message, wparam, lparam)) return 0;
  if (taskbar_player_ && taskbar_player_->Handle(message, wparam, lparam)) {
    return message == WM_APPCOMMAND ? TRUE : 0;
  }
  if (player_parent_) {
    if (message == WM_ERASEBKGND) return 1;
    if (message == WM_NCCALCSIZE) return 0;
    if (message == WM_NCHITTEST) return PlayerResizeEdge(hwnd, lparam);
    if (message == WM_ENTERSIZEMOVE || message == WM_EXITSIZEMOVE) {
      player_moving_ = (message == WM_ENTERSIZEMOVE);
      if (window_channel_) {
        window_channel_->InvokeMethod("playerMoving", std::make_unique<flutter::EncodableValue>(player_moving_));
      }
    }
    if (message == WM_SIZE || message == WM_DPICHANGED) {
      UpdatePlayerRegion(hwnd);
      if (message == WM_SIZE) {
        const LRESULT res = Win32Window::MessageHandler(hwnd, message, wparam, lparam);
        if (flutter_controller_) flutter_controller_->ForceRedraw();
        return res;
      }
    }
  }
  if (player_parent_ && message == WM_GETMINMAXINFO) {
    const auto dpi = GetDpiForWindow(hwnd);
    auto limits = reinterpret_cast<MINMAXINFO*>(lparam);
    limits->ptMinTrackSize = {MulDiv(236, dpi, 96), MulDiv(88, dpi, 96)};
    return 0;
  }
  if (!player_parent_ && !fullscreen_ && message == WM_GETMINMAXINFO) {
    DefWindowProc(hwnd, message, wparam, lparam);
    auto* limits = reinterpret_cast<MINMAXINFO*>(lparam);
    const HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
    MONITORINFO mi{sizeof(MONITORINFO)};
    if (monitor && GetMonitorInfo(monitor, &mi)) {
      const RECT work = aonia::MaximizedWorkArea(hwnd);
      aonia::ApplyMaximizedMinMaxInfo(*limits, mi.rcMonitor, work);
    }
    return 0;
  }
  if (message == WM_NCCALCSIZE && wparam) {
    if (fullscreen_) return 0;
    auto params = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
    if (IsZoomed(hwnd)) {
      params->rgrc[0] = aonia::MaximizedWorkAreaForRect(params->rgrc[0]);
      return 0;
    }
    const LONG top = params->rgrc[0].top;
    DefWindowProc(hwnd, message, wparam, lparam);
    params->rgrc[0].top = top;
    return 0;
  }
  if (message == WM_NCHITTEST && !fullscreen_ && !IsZoomed(hwnd)) {
    RECT bounds;
    GetWindowRect(hwnd, &bounds);
    const int edge = MulDiv(8, GetDpiForWindow(hwnd), 96);
    const int horizontal = GET_X_LPARAM(lparam), vertical = GET_Y_LPARAM(lparam);
    if (vertical >= bounds.top && vertical < bounds.top + edge) {
      return horizontal < bounds.left + edge ? HTTOPLEFT :
             horizontal >= bounds.right - edge ? HTTOPRIGHT : HTTOP;
    }
  }
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_SIZE:
      if (!player_parent_ && !fullscreen_ &&
          (wparam == SIZE_MAXIMIZED || wparam == SIZE_RESTORED)) {
        constexpr DWORD corner_preference_attribute = 33;
        const DWORD preference = (wparam == SIZE_MAXIMIZED) ? 1 : 0;
        DwmSetWindowAttribute(hwnd, corner_preference_attribute, &preference,
                              sizeof(preference));
      }
      break;
    case WM_FONTCHANGE:
      if (flutter_controller_ && flutter_controller_->engine()) flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case WM_DISPLAYCHANGE:
      NotifyDisplayRefresh(hwnd);
      break;
    case WM_MOVE: {
      const HMONITOR current = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
      if (current && current != last_monitor_) {
        last_monitor_ = current;
        NotifyDisplayRefresh(hwnd);
      }
      break;
    }
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
