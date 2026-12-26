#include "flutter_window.h"

#include "fx_player.h"
#include "account_protection.h"
#include "mv_player.h"
#include "recognition.h"
#include "verify_webview.h"
#include "window_maximize.h"

#include <optional>
#include <algorithm>
#include <cmath>
#include <string>
#include <vector>
#include <commctrl.h>
#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <winrt/Windows.Networking.Connectivity.h>
#include <windowsx.h>

#include "flutter/generated_plugin_registrant.h"

namespace {
std::wstring Utf16FromUtf8(const std::string& utf8) {
  if (utf8.empty()) return {};
  const int needed = MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
  if (needed <= 0) return {};
  std::wstring out(static_cast<size_t>(needed), L'\0');
  MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), out.data(), needed);
  return out;
}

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

void PositionDynamicIsland(HWND window, DWORD parent_pid) {
  ParentWindow parent{parent_pid, nullptr};
  EnumWindows(FindParentWindow, reinterpret_cast<LPARAM>(&parent));
  const HMONITOR monitor = MonitorFromWindow(
      parent.window ? parent.window : window, MONITOR_DEFAULTTOPRIMARY);
  MONITORINFO info{sizeof(MONITORINFO)};
  GetMonitorInfo(monitor, &info);
  const RECT area = info.rcMonitor;
  const UINT dpi = GetDpiForWindow(parent.window ? parent.window : window);
  const LONG width = std::min<LONG>(area.right - area.left, MulDiv(aonia::kIslandWidth, dpi, 96));
  const LONG height = std::min<LONG>(area.bottom - area.top, MulDiv(aonia::kIslandHeight, dpi, 96));
  const LONG left = area.left + ((area.right - area.left) - width) / 2;
  SetWindowPos(window, HWND_TOPMOST, left, area.top, width, height,
               SWP_NOACTIVATE);
}

// Restrict only the stationary island, never resize Flutter's swapchain
// during the morph. HTTRANSPARENT alone cannot pass clicks across processes.
void SetIslandRegion(HWND window, aonia::IslandRegion state) {
  if (state == aonia::IslandRegion::moving) {
    SetWindowRgn(window, nullptr, TRUE);
    return;
  }
  RECT frame{};
  GetClientRect(window, &frame);
  const LONG cx = frame.right / 2;
  const auto dip = [frame](int value) {
    return std::min(MulDiv(value, frame.right, aonia::kIslandWidth),
                    MulDiv(value, frame.bottom, aonia::kIslandHeight));
  };
  // Match the compact Flutter silhouette. The top edge is cut by the screen
  // border, the sides taper inward, and the lower corners stay rounded.
  HRGN region;
  if (state == aonia::IslandRegion::compact) {
    // Match _IslandShape(0) in Flutter. Keep the screen edge square and form
    // each lower side from a true quarter-circle into the flat bottom.
    const double scale = static_cast<double>(frame.right) / aonia::kIslandWidth;
    const auto point = [cx, scale](double x, double y) {
      return POINT{cx + static_cast<LONG>(
                           std::lround((x - aonia::kIslandWidth / 2.0) * scale)),
                   static_cast<LONG>(std::lround(y * scale))};
    };
    std::vector<POINT> points;
    points.reserve(54);
    points.push_back(point(134, 0));
    points.push_back(point(266, 0));
    const auto cubic = [&points, &point](double x0, double y0, double x1,
                                         double y1, double x2, double y2,
                                         double x3, double y3) {
      constexpr int samples = 12;
      for (int i = 1; i <= samples; ++i) {
        const double t = static_cast<double>(i) / samples;
        const double u = 1 - t;
        const double x = u * u * u * x0 + 3 * u * u * t * x1 +
                         3 * u * t * t * x2 + t * t * t * x3;
        const double y = u * u * u * y0 + 3 * u * u * t * y1 +
                         3 * u * t * t * y2 + t * t * t * y3;
        points.push_back(point(x, y));
      }
    };
    cubic(266, 0, 266, 8.2843, 259.2843, 15, 251, 15);
    points.push_back(point(149, 15));
    cubic(149, 15, 140.7157, 15, 134, 8.2843, 134, 0);
    region = CreatePolygonRgn(points.data(), static_cast<int>(points.size()), WINDING);
  } else {
    // During the morph keep the small trigger connected to the expanded card.
    region = CreateRoundRectRgn(cx - dip(66) - 1, 0, cx + dip(66) + 2,
                                dip(15) + 2, dip(15), dip(15));
  }
  if (state == aonia::IslandRegion::expanded) {
    HRGN panel = CreateRoundRectRgn(cx - dip(200) - 1, dip(aonia::kIslandGap),
                                    cx + dip(200) + 2, dip(aonia::kIslandHeight) + 2,
                                    dip(80), dip(80));
    if (panel) {
      if (region) CombineRgn(region, region, panel, RGN_OR);
      DeleteObject(panel);
    }
  }
  if (region && !SetWindowRgn(window, region, TRUE)) DeleteObject(region);
}

bool IsPlayerResizeHit(LRESULT edge) {
  switch (edge) {
    case HTLEFT:
    case HTRIGHT:
    case HTTOP:
    case HTBOTTOM:
    case HTTOPLEFT:
    case HTTOPRIGHT:
    case HTBOTTOMLEFT:
    case HTBOTTOMRIGHT:
      return true;
    default:
      return false;
  }
}

bool PointInsideRoundedRect(LONG x, LONG y, const RECT& bounds, LONG radius) {
  if (x < bounds.left || x >= bounds.right || y < bounds.top || y >= bounds.bottom) {
    return false;
  }
  if (radius <= 0) return true;
  const LONG dx = x < bounds.left + radius
      ? (bounds.left + radius - x)
      : (x >= bounds.right - radius ? (x - (bounds.right - radius - 1)) : 0);
  const LONG dy = y < bounds.top + radius
      ? (bounds.top + radius - y)
      : (y >= bounds.bottom - radius ? (y - (bounds.bottom - radius - 1)) : 0);
  if (dx == 0 || dy == 0) return true;
  return static_cast<int64_t>(dx) * dx + static_cast<int64_t>(dy) * dy <=
         static_cast<int64_t>(radius) * radius;
}

LRESULT PlayerResizeEdge(HWND window, LPARAM location, bool floating = false, int corner_dip = 44) {
  if (IsZoomed(window)) return HTCLIENT;
  RECT bounds{};
  GetWindowRect(window, &bounds);
  const UINT dpi = GetDpiForWindow(window);
  const LONG edge = MulDiv(6, dpi, 96);
  const LONG horizontal = GET_X_LPARAM(location), vertical = GET_Y_LPARAM(location);
  if (floating) {
    const LONG width = bounds.right - bounds.left;
    const LONG height = bounds.bottom - bounds.top;
    const LONG radius = std::min<LONG>(
        MulDiv(corner_dip, dpi, 96),
        std::min<LONG>(width, height) / 2);
    if (!PointInsideRoundedRect(horizontal, vertical, bounds, radius)) {
      return HTNOWHERE;
    }
  }
  const bool left = horizontal < bounds.left + edge, right = horizontal >= bounds.right - edge;
  if (vertical < bounds.top + edge) return left ? HTTOPLEFT : right ? HTTOPRIGHT : HTTOP;
  if (vertical >= bounds.bottom - edge) return left ? HTBOTTOMLEFT : right ? HTBOTTOMRIGHT : HTBOTTOM;
  return left ? HTLEFT : right ? HTRIGHT : HTCLIENT;
}

LRESULT CALLBACK PlayerViewProc(HWND view, UINT message, WPARAM wparam, LPARAM lparam,
                                UINT_PTR subclass, DWORD_PTR floating) {
  // Flutter paints the entire swap chain. A GDI erase while the view is
  // resizing can expose the window class brush between the two Flutter frames.
  if (message == WM_ERASEBKGND) return 1;
  if (message == WM_NCHITTEST) {
    const HWND parent = GetParent(view);
    const LRESULT edge = PlayerResizeEdge(parent, lparam, floating != 0);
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

// Configures clean per-pixel alpha transparency for the floating player without
// legacy SetWindowRgn clipping or undocumented Win10 WCA accent policies, which
// otherwise desynchronize from DirectComposition and leave ghost trails on Win11
// window drags.
bool EnableTransparentGlassWindow(HWND window, bool dark) {
  const MARGINS margins{-1, -1, -1, -1};
  DwmExtendFrameIntoClientArea(window, &margins);

  constexpr DWORD kTransitionsForceDisabled = 3;
  constexpr DWORD kUseImmersiveDarkMode = 20;
  constexpr DWORD kWindowCornerPreference = 33;
  constexpr DWORD kBorderColor = 34;
  constexpr DWORD kSystemBackdropType = 38;
  constexpr DWORD kCornerDoNotRound = 1;  // Let Flutter render large pill AA corners
  constexpr DWORD kNoBorder = 0xfffffffe; // DWMWA_COLOR_NONE
  constexpr DWORD kBackdropNone = 1;      // Avoid Win11 opaque inactive fallback

  const BOOL disable_transitions = TRUE;
  const BOOL dark_attr = dark ? TRUE : FALSE;
  DwmSetWindowAttribute(window, kTransitionsForceDisabled, &disable_transitions, sizeof(disable_transitions));
  DwmSetWindowAttribute(window, kUseImmersiveDarkMode, &dark_attr, sizeof(dark_attr));
  DwmSetWindowAttribute(window, kBorderColor, &kNoBorder, sizeof(kNoBorder));
  DwmSetWindowAttribute(window, kWindowCornerPreference, &kCornerDoNotRound, sizeof(kCornerDoNotRound));
  DwmSetWindowAttribute(window, kSystemBackdropType, &kBackdropNone, sizeof(kBackdropNone));

  // Explicitly disable legacy WCA accent layers (ACCENT_DISABLED = 0) so DWM
  // composites only Flutter's premultiplied RGBA surface with zero drag trails.
  static const auto set_wca = reinterpret_cast<SetWindowCompositionAttributeFn>(
      GetProcAddress(GetModuleHandleW(L"user32.dll"), "SetWindowCompositionAttribute"));
  if (set_wca) {
    WindowAccentPolicy policy{};
    policy.accent_state = 0;  // ACCENT_DISABLED
    policy.accent_flags = 0;
    policy.gradient_color = 0x00000000;
    WindowCompositionAttribData data{19, &policy, sizeof(policy)};
    set_wca(window, &data);
  }
  return true;
}
}

FlutterWindow::FlutterWindow(const flutter::DartProject& project,
                             DWORD player_parent,
                             bool dynamic_island)
    : project_(project),
      player_parent_(player_parent),
      dynamic_island_(dynamic_island) {}

FlutterWindow::~FlutterWindow() {}

void FlutterWindow::ApplyPlayerBackdrop(HWND window) {
  if (!player_parent_ && !dynamic_island_) return;
  player_native_backdrop_ = EnableTransparentGlassWindow(window, player_dark_);
  player_native_corner_dip_ = 44;
}

void FlutterWindow::StartPlayerResize(HWND window, LRESULT edge) {
  if (!player_parent_ || !IsPlayerResizeHit(edge) || player_resizing_) return;
  if ((GetAsyncKeyState(VK_LBUTTON) & 0x8000) == 0) return;
  if (!GetWindowRect(window, &player_resize_start_)) return;
  GetCursorPos(&player_resize_origin_);
  player_resize_edge_ = edge;
  player_resizing_ = true;
  player_moving_ = true;
  SetCapture(window);
  if (window_channel_) {
    window_channel_->InvokeMethod("playerMoving", std::make_unique<flutter::EncodableValue>(true));
  }
}

void FlutterWindow::UpdatePlayerResize(HWND window) {
  if (!player_resizing_) return;
  if ((GetAsyncKeyState(VK_LBUTTON) & 0x8000) == 0) {
    EndPlayerResize(window, false);
    return;
  }
  POINT cursor{};
  GetCursorPos(&cursor);
  const LONG dx = cursor.x - player_resize_origin_.x;
  const LONG dy = cursor.y - player_resize_origin_.y;
  const UINT dpi = GetDpiForWindow(window);
  const LONG min_w = MulDiv(236, dpi, 96);
  const LONG min_h = MulDiv(88, dpi, 96);

  RECT next = player_resize_start_;
  const bool resize_left = player_resize_edge_ == HTLEFT ||
      player_resize_edge_ == HTTOPLEFT || player_resize_edge_ == HTBOTTOMLEFT;
  const bool resize_right = player_resize_edge_ == HTRIGHT ||
      player_resize_edge_ == HTTOPRIGHT || player_resize_edge_ == HTBOTTOMRIGHT;
  const bool resize_top = player_resize_edge_ == HTTOP ||
      player_resize_edge_ == HTTOPLEFT || player_resize_edge_ == HTTOPRIGHT;
  const bool resize_bottom = player_resize_edge_ == HTBOTTOM ||
      player_resize_edge_ == HTBOTTOMLEFT || player_resize_edge_ == HTBOTTOMRIGHT;

  if (resize_left) {
    next.left = std::min<LONG>(player_resize_start_.left + dx, player_resize_start_.right - min_w);
  }
  if (resize_right) {
    next.right = std::max<LONG>(player_resize_start_.right + dx, player_resize_start_.left + min_w);
  }
  if (resize_top) {
    next.top = std::min<LONG>(player_resize_start_.top + dy, player_resize_start_.bottom - min_h);
  }
  if (resize_bottom) {
    next.bottom = std::max<LONG>(player_resize_start_.bottom + dy, player_resize_start_.top + min_h);
  }
  SetWindowPos(window, nullptr, next.left, next.top,
               next.right - next.left, next.bottom - next.top,
               SWP_NOZORDER | SWP_NOACTIVATE);
}

void FlutterWindow::EndPlayerResize(HWND window, bool restore) {
  if (!player_resizing_) return;
  player_resizing_ = false;
  player_resize_edge_ = HTNOWHERE;
  if (GetCapture() == window) ReleaseCapture();
  if (restore) {
    SetWindowPos(window, nullptr, player_resize_start_.left, player_resize_start_.top,
                 player_resize_start_.right - player_resize_start_.left,
                 player_resize_start_.bottom - player_resize_start_.top,
                 SWP_NOZORDER | SWP_NOACTIVATE);
  }
  player_moving_ = false;
  if (window_channel_) {
    window_channel_->InvokeMethod("playerMoving", std::make_unique<flutter::EncodableValue>(false));
  }
}

// Keep search local to the app's own Flutter view. Native dialogs, child
// web views and the detached lyric player keep their own key handling.
bool FlutterWindow::HandleWorkspaceShortcut(const MSG& message) {
  if (message.message != WM_KEYDOWN || player_parent_ || fullscreen_ ||
      !flutter_controller_ || !flutter_controller_->view() ||
      (message.hwnd != GetHandle() &&
       message.hwnd != flutter_controller_->view()->GetNativeWindow())) {
    return false;
  }
  const bool control = (GetKeyState(VK_CONTROL) & 0x8000) != 0;
  const bool search = (message.wParam == VK_F3 && !control) ||
                      (message.wParam == 'K' && control);
  if (!search || (GetKeyState(VK_SHIFT) & 0x8000) ||
      (GetKeyState(VK_MENU) & 0x8000)) return false;
  if (!(message.lParam & (1L << 30))) {
    flutter::MethodChannel<flutter::EncodableValue> workspace(
        flutter_controller_->engine()->messenger(), "aonia/workspace",
        &flutter::StandardMethodCodec::GetInstance());
    workspace.InvokeMethod("search", nullptr);
  }
  return true;
}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  if (player_parent_ || dynamic_island_) {
    // Pure WS_POPUP without WS_THICKFRAME avoids Win11 rectangular outer DWM
    // drop shadows and frame-cache trails while keeping native HTCAPTION drags
    // and custom edge/grip resizing.
    SetWindowLongPtr(GetHandle(), GWL_STYLE,
                     WS_POPUP | WS_SYSMENU | WS_CLIPCHILDREN);
    if (dynamic_island_) {
      const LONG_PTR ex = GetWindowLongPtr(GetHandle(), GWL_EXSTYLE);
      SetWindowLongPtr(GetHandle(), GWL_EXSTYLE,
                       ex | WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW | WS_EX_TOPMOST);
    }
    SetWindowPos(GetHandle(), nullptr, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE |
                 SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
    ApplyPlayerBackdrop(GetHandle());
    if (dynamic_island_) {
      PositionDynamicIsland(GetHandle(), player_parent_);
    } else {
      PositionPlayer(GetHandle(), player_parent_);
    }
  } else {
    // Extend 1px of DWM frame into the top edge so WS_CAPTION keeps native
    // drop shadow, rounded corners, and open/close/minimize/restore zoom
    // animations without painting a Win32 caption bar.
    const MARGINS frame_margins{0, 0, 1, 0};
    DwmExtendFrameIntoClientArea(GetHandle(), &frame_margins);
    const BOOL disable_transitions = FALSE;
    DwmSetWindowAttribute(GetHandle(), DWMWA_TRANSITIONS_FORCEDISABLED,
                          &disable_transitions, sizeof(disable_transitions));
    SetWindowPos(GetHandle(), nullptr, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE |
                 SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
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
  if (!player_parent_ && !dynamic_island_) {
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
    notification_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
        flutter_controller_->engine()->messenger(), "aonia/notifications", &flutter::StandardMethodCodec::GetInstance());
    notification_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
      if (call.method_name() == "notifyTogetherInvite") {
        std::wstring title = L"收到一起听邀请";
        std::wstring body = L"好友邀请你一起听歌";
        if (call.arguments()) {
          if (const auto* map = std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto read_text = [&](const char* key) -> std::string {
              const auto it = map->find(flutter::EncodableValue(key));
              if (it == map->end()) return {};
              if (const auto* s = std::get_if<std::string>(&it->second)) return *s;
              return {};
            };
            const auto raw_title = read_text("title");
            const auto raw_body = read_text("body");
            if (!raw_title.empty()) title = Utf16FromUtf8(raw_title);
            if (!raw_body.empty()) body = Utf16FromUtf8(raw_body);
          }
        }
        if (tray_) tray_->Notify(title, body);
        result->Success(flutter::EncodableValue(true));
      } else if (call.method_name() == "cancelTogetherInvite") {
        result->Success();
      } else {
        result->NotImplemented();
      }
    });
  }
  const HWND view = flutter_controller_->view()->GetNativeWindow();
  SetChildContent(view);
  if (!dynamic_island_) SetWindowSubclass(view, PlayerViewProc, 1, player_parent_ != 0);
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
    } else if (name == "showIsland" && dynamic_island_) {
      ApplyPlayerBackdrop(window);
      PositionDynamicIsland(window, player_parent_);
      SetIslandRegion(window, island_region_);
      ShowWindow(window, SW_SHOWNOACTIVATE);
      SetWindowPos(window, HWND_TOPMOST, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW);
    } else if (name == "hideIsland" && dynamic_island_) {
      ShowWindow(window, SW_HIDE);
    } else if (name == "islandRegion" && dynamic_island_ && call.arguments()) {
      if (const auto state = std::get_if<std::string>(call.arguments())) {
        island_region_ = *state == "compact" ? aonia::IslandRegion::compact
                       : *state == "expanded" ? aonia::IslandRegion::expanded
                                              : aonia::IslandRegion::moving;
        SetIslandRegion(window, island_region_);
      }
    } else if (name == "showPlayer" && player_parent_ && call.arguments()) {
      const auto corner = std::get_if<int32_t>(call.arguments());
      if (!corner) {
        result->Error("corner", "Expected a corner radius in logical pixels");
        return;
      }
      ApplyPlayerBackdrop(window);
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
    } else if ((name == "drag" || (name == "resize" && player_parent_)) &&
               !fullscreen_ && !dynamic_island_) {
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
        if (*value) {
          RECT screen{};
          if (!player_frame_.Capture(window, screen)) {
            result->Success();
            return;
          }
          fullscreen_ = true;
          constexpr DWORD corner_preference_attribute = 33;
          constexpr DWORD do_not_round = 1;
          DwmSetWindowAttribute(window, corner_preference_attribute, &do_not_round, sizeof(do_not_round));
          const MARGINS no_margins{0, 0, 0, 0};
          DwmExtendFrameIntoClientArea(window, &no_margins);
          if (!player_frame_.Enter(window, screen)) {
            fullscreen_ = false;
            player_frame_.Restore(window);
            const MARGINS frame_margins{0, 0, 1, 0};
            DwmExtendFrameIntoClientArea(window, &frame_margins);
          }
        } else {
          fullscreen_ = false;
          // The outgoing Flutter page already has a crossfade. Don't let the
          // compositor replay an older monitor-sized surface on top of it.
          BOOL disabled = FALSE;
          const bool suspend =
              SUCCEEDED(DwmGetWindowAttribute(window, DWMWA_TRANSITIONS_FORCEDISABLED,
                                              &disabled, sizeof(disabled))) &&
              !disabled;
          if (suspend) {
            const BOOL temporary = TRUE;
            DwmSetWindowAttribute(window, DWMWA_TRANSITIONS_FORCEDISABLED,
                                  &temporary, sizeof(temporary));
          }
          player_frame_.Restore(window);
          const MARGINS frame_margins{0, 0, 1, 0};
          DwmExtendFrameIntoClientArea(window, &frame_margins);
          constexpr DWORD corner_preference_attribute = 33;
          const DWORD preference = IsZoomed(window) ? 1 : 0;
          DwmSetWindowAttribute(window, corner_preference_attribute,
                                &preference, sizeof(preference));
          if (suspend) {
            DwmSetWindowAttribute(window, DWMWA_TRANSITIONS_FORCEDISABLED,
                                  &disabled, sizeof(disabled));
          }
        }
        if (flutter_controller_) flutter_controller_->ForceRedraw();
      }
    } else {
      result->NotImplemented();
      return;
    }
    result->Success();
  });

  if (!player_parent_ && !dynamic_island_) {
    flutter_controller_->engine()->SetNextFrameCallback([this]() { Show(); });
  }

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (!player_parent_ && !dynamic_island_) {
    aefx_stop();
  }
  if (player_resizing_) {
    if (GetCapture() == GetHandle()) ReleaseCapture();
    player_resizing_ = false;
  }
  tray_.reset();
  if (recognition_channel_) recognition_channel_->SetMethodCallHandler(nullptr);
  recognition_channel_.reset();
  if (mv_channel_) mv_channel_->SetMethodCallHandler(nullptr);
  mv_channel_.reset();
  if (verify_channel_) verify_channel_->SetMethodCallHandler(nullptr);
  verify_channel_.reset();
  if (network_channel_) network_channel_->SetMethodCallHandler(nullptr);
  network_channel_.reset();
  if (notification_channel_) notification_channel_->SetMethodCallHandler(nullptr);
  notification_channel_.reset();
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
  if (!player_parent_ && !dynamic_island_ && message == WM_ERASEBKGND) return 1;
  if (player_parent_ || dynamic_island_) {
    if (dynamic_island_ && (message == WM_DISPLAYCHANGE || message == WM_DPICHANGED)) {
      PositionDynamicIsland(hwnd, player_parent_);
      SetIslandRegion(hwnd, island_region_);
      NotifyDisplayRefresh(hwnd);
      return 0;
    }
    if (player_parent_) {
      if (message == WM_DISPLAYCHANGE || message == WM_DPICHANGED) {
        NotifyDisplayRefresh(hwnd);
      } else if (message == WM_MOVE) {
        const HMONITOR current =
            MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
        if (current && current != last_monitor_) {
          last_monitor_ = current;
          NotifyDisplayRefresh(hwnd);
        }
      }
    }
    if (message == WM_ERASEBKGND) {
      RECT rc{};
      GetClientRect(hwnd, &rc);
      // In DWM Sheet-of-Glass mode (margins = -1), RGB(0,0,0) with alpha 0 is
      // fully transparent; clearing exposed parent areas prevents stale GDI
      // pixels from trailing during window drag/resize.
      FillRect(reinterpret_cast<HDC>(wparam), &rc,
               static_cast<HBRUSH>(GetStockObject(BLACK_BRUSH)));
      return 1;
    }
    if (message == WM_NCCALCSIZE) return 0;
    if (message == WM_MOUSEACTIVATE && dynamic_island_) {
      return MA_NOACTIVATE;
    }
    if (message == WM_NCHITTEST) {
      return dynamic_island_
          ? HTCLIENT
          : PlayerResizeEdge(hwnd, lparam, true, player_native_corner_dip_);
    }
    if (player_parent_ && message == WM_NCLBUTTONDOWN &&
        IsPlayerResizeHit(static_cast<LRESULT>(wparam))) {
      StartPlayerResize(hwnd, static_cast<LRESULT>(wparam));
      return 0;
    }
    if (player_parent_ && player_resizing_) {
      if (message == WM_MOUSEMOVE) {
        UpdatePlayerResize(hwnd);
        return 0;
      }
      if (message == WM_LBUTTONUP || message == WM_CAPTURECHANGED) {
        EndPlayerResize(hwnd, false);
        return 0;
      }
      if (message == WM_KEYDOWN && wparam == VK_ESCAPE) {
        EndPlayerResize(hwnd, true);
        return 0;
      }
    }
    if (player_parent_ &&
        (message == WM_ENTERSIZEMOVE || message == WM_EXITSIZEMOVE)) {
      player_moving_ = (message == WM_ENTERSIZEMOVE);
      if (window_channel_) {
        window_channel_->InvokeMethod("playerMoving", std::make_unique<flutter::EncodableValue>(player_moving_));
      }
    }
    if (message == WM_SIZE) {
      const LRESULT res = Win32Window::MessageHandler(hwnd, message, wparam, lparam);
      if (flutter_controller_) flutter_controller_->ForceRedraw();
      return res;
    }
  }
  if (player_parent_ && !dynamic_island_ && message == WM_GETMINMAXINFO) {
    const auto dpi = GetDpiForWindow(hwnd);
    auto limits = reinterpret_cast<MINMAXINFO*>(lparam);
    limits->ptMinTrackSize = {MulDiv(236, dpi, 96), MulDiv(88, dpi, 96)};
    return 0;
  }
  if (!player_parent_ && !dynamic_island_ && !fullscreen_ &&
      message == WM_GETMINMAXINFO) {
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
  if (!player_parent_ && !dynamic_island_ && !fullscreen_ &&
      message == WM_NCACTIVATE && !IsIconic(hwnd)) {
    // Prevent GDI from painting the legacy Win32 caption bar on activation
    // changes while still updating the window's active state cleanly.
    return DefWindowProc(hwnd, message, wparam, static_cast<LPARAM>(-1));
  }
  if (!dynamic_island_ && message == WM_NCCALCSIZE && wparam) {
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
  if (!player_parent_ && !dynamic_island_ && message == WM_NCHITTEST &&
      !fullscreen_ && !IsZoomed(hwnd)) {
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
      if (!player_parent_ && !dynamic_island_ && !fullscreen_ &&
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
