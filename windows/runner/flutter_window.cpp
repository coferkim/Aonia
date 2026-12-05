#include "flutter_window.h"
#include "account_protection.h"
#include "recognition.h"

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

const wchar_t* PlayerEdgeClass() {
  static bool registered = false;
  if (!registered) {
    WNDCLASS edge{};
    edge.lpfnWndProc = DefWindowProc;
    edge.hInstance = GetModuleHandle(nullptr);
    edge.lpszClassName = L"AoniaPlayerEdge";
    RegisterClass(&edge);
    registered = true;
  }
  return L"AoniaPlayerEdge";
}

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

void SetAcrylicBackdrop(HWND window, bool dark, bool moving) {
  const MARGINS margins{-1, -1, -1, -1};
  DwmExtendFrameIntoClientArea(window, &margins);
  const BOOL dark_attr = dark ? TRUE : FALSE;
  constexpr DWORD dark_mode_attribute = 20;
  DwmSetWindowAttribute(window, dark_mode_attribute, &dark_attr, sizeof(dark_attr));

  static const auto set_wca = reinterpret_cast<SetWindowCompositionAttributeFn>(
      GetProcAddress(GetModuleHandleW(L"user32.dll"), "SetWindowCompositionAttribute"));
  if (!set_wca) return;
  // Acrylic blur behind gives true frosted liquid glass; temporarily step down to
  // lightweight blur during live Win32 size/move drags to stay silky at 165Hz.
  WindowAccentPolicy policy{};
  policy.accent_state = moving ? 3 : 4;  // ACCENT_ENABLE_BLURBEHIND : ACCENT_ENABLE_ACRYLICBLURBEHIND
  policy.accent_flags = 2;
  // Subtle ABGR tint (alpha must be >= 1 for acrylic blur to stay active on Win10/11).
  policy.gradient_color = dark ? 0x2a1a1410 : 0x1affffff;
  WindowCompositionAttribData data{19, &policy, sizeof(policy)};  // WCA_ACCENT_POLICY
  set_wca(window, &data);
}
}

FlutterWindow::FlutterWindow(const flutter::DartProject& project, DWORD player_parent)
    : project_(project), player_parent_(player_parent) {}

FlutterWindow::~FlutterWindow() {}

void FlutterWindow::UpdatePlayerRegion(HWND window) {
  if (!player_corner_dip_ || IsIconic(window)) return;
  RECT bounds{};
  if (!GetWindowRect(window, &bounds)) return;
  const LONG width = bounds.right - bounds.left, height = bounds.bottom - bounds.top;
  if (width <= 0 || height <= 0) return;
  const int raw_radius = IsZoomed(window) ? 0 : MulDiv(player_corner_dip_, GetDpiForWindow(window), 96);
  const int radius = std::min<int>(raw_radius, static_cast<int>(std::min(width, height) / 2));
  if (region_size_.cx == width && region_size_.cy == height && region_radius_ == radius) return;
  // Inset the hard clip by one physical pixel so the overlay owns the outer
  // boundary and can render it with per-pixel alpha anti-aliasing.
  constexpr int inset = 1;
  const auto region = radius
      ? CreateRoundRectRgn(inset, inset, width + 1 - inset, height + 1 - inset,
                           radius * 2, radius * 2)
      : nullptr;
  if (radius && !region) return;
  region_size_ = {width, height};
  region_radius_ = radius;
  if (!SetWindowRgn(window, region, IsWindowVisible(window))) {
    region_radius_ = -1;
    if (region) DeleteObject(region);
  }
}

void FlutterWindow::ApplyPlayerBackdrop(HWND window) {
  if (!player_parent_) return;
  SetAcrylicBackdrop(window, player_dark_, player_moving_);
}

// Repaints the anti-aliased corner overlay. The bitmap is regenerated only
// when geometry or edge colors change; UpdateLayeredWindow also repositions
// the window, so this single call keeps content and placement in sync.
void FlutterWindow::PaintPlayerOverlay(HWND window) {
  if (!overlay_ || !player_corner_dip_ || IsIconic(window)) return;
  RECT bounds{};
  if (!GetWindowRect(window, &bounds)) return;
  const int width = bounds.right - bounds.left, height = bounds.bottom - bounds.top;
  if (width <= 0 || height <= 0) return;
  const int radius = IsZoomed(window) ? 0 : MulDiv(player_corner_dip_, GetDpiForWindow(window), 96);
  if (radius <= 0) {
    overlay_radius_ = -1;
    if (IsWindowVisible(overlay_)) ShowWindow(overlay_, SW_HIDE);
    return;
  }
  if (overlay_size_.cx != width || overlay_size_.cy != height ||
      overlay_radius_ != radius || overlay_colors_dirty_) {
    overlay_size_ = {width, height};
    overlay_radius_ = radius;
    overlay_colors_dirty_ = false;
    BITMAPINFO info{};
    info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    info.bmiHeader.biWidth = width;
    info.bmiHeader.biHeight = -height;  // top-down
    info.bmiHeader.biPlanes = 1;
    info.bmiHeader.biBitCount = 32;
    info.bmiHeader.biCompression = BI_RGB;
    void* bits = nullptr;
    HDC screen = GetDC(nullptr);
    HDC target = CreateCompatibleDC(screen);
    const auto bitmap = CreateDIBSection(screen, &info, DIB_RGB_COLORS, &bits, nullptr, 0);
    if (!bitmap || !bits) {
      DeleteDC(target);
      ReleaseDC(nullptr, screen);
      return;
    }
    const auto previous = static_cast<HBITMAP>(SelectObject(target, bitmap));
    const auto pixels = static_cast<uint8_t*>(bits);
    memset(pixels, 0, static_cast<size_t>(width) * height * 4);
    constexpr double inset = 1.5;  // overlaps the 1px-inset region, avoiding gaps
    const double span = width + height;
    const auto inside = [&](double x, double y, double deflate, double r) {
      const double rx = std::clamp(x, deflate + r, width - deflate - r);
      const double ry = std::clamp(y, deflate + r, height - deflate - r);
      const double dx = x - rx, dy = y - ry;
      return dx * dx + dy * dy <= r * r;
    };
    const double outer = std::min<double>(radius, std::min(width, height) / 2.0);
    const double inner = std::max(.5, outer - inset);
    for (int y = 0; y < height; ++y) {
      const auto row = pixels + y * width * 4;
      const auto paint_edge = [&](int x) {
        int covered = 0, hidden = 0;
        for (int sy = 0; sy < 4; ++sy) {
          for (int sx = 0; sx < 4; ++sx) {
            const double px = x + (sx + .5) / 4.0, py = y + (sy + .5) / 4.0;
            covered += inside(px, py, 0, outer) ? 1 : 0;
            hidden += inside(px, py, inset, inner) ? 1 : 0;
          }
        }
        const int coverage = (covered - hidden) * 255 / 16;
        if (!coverage) return;
        const double blend = (x + y) / span;
        const double alpha_lo = (overlay_tl_ >> 24) & 0xff,
                     alpha_hi = (overlay_br_ >> 24) & 0xff;
        const double rim_alpha = alpha_lo + (alpha_hi - alpha_lo) * blend;
        const int alpha = static_cast<int>(coverage * rim_alpha / 255.0);
        if (!alpha) return;
        const auto tint = [&](uint32_t shift) {
          const double lo = (overlay_tl_ >> shift) & 0xff,
                       hi = (overlay_br_ >> shift) & 0xff;
          return static_cast<uint8_t>((lo + (hi - lo) * blend) * alpha / 255);
        };
        row[x * 4] = tint(0);       // blue
        row[x * 4 + 1] = tint(8);   // green
        row[x * 4 + 2] = tint(16);  // red
        row[x * 4 + 3] = static_cast<uint8_t>(alpha);
      };
      const int corner = static_cast<int>(outer + 1);
      const int edge = y < 2 || y >= height - 2 ? width :
          y < corner || y >= height - corner ? corner : 2;
      for (int x = 0; x < edge; ++x) paint_edge(x);
      for (int x = std::max(width - edge, edge); x < width; ++x) {
        paint_edge(x);
      }
    }
    POINT position{bounds.left, bounds.top};
    SIZE canvas{width, height};
    POINT origin{0, 0};
    BLENDFUNCTION blend{AC_SRC_OVER, 0, 255, AC_SRC_ALPHA};
    UpdateLayeredWindow(overlay_, screen, &position, &canvas, target, &origin,
                        0, &blend, ULW_ALPHA);
    SelectObject(target, previous);
    DeleteObject(bitmap);
    DeleteDC(target);
    ReleaseDC(nullptr, screen);
    if (!IsWindowVisible(overlay_)) ShowWindow(overlay_, SW_SHOWNOACTIVATE);
    return;
  }
  TrackPlayerOverlay(window);
}

// Repositions the overlay on top of the player without touching its bitmap.
void FlutterWindow::TrackPlayerOverlay(HWND window) {
  if (!overlay_ || overlay_radius_ < 0 || !IsWindowVisible(overlay_)) return;
  RECT bounds{};
  if (!GetWindowRect(window, &bounds)) return;
  SetWindowPos(overlay_, nullptr, bounds.left, bounds.top, 0, 0,
               SWP_NOACTIVATE | SWP_NOSIZE | SWP_NOZORDER);
}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  SetWindowPos(GetHandle(), nullptr, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE |
               SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
  if (player_parent_) {
    constexpr DWORD corner_preference_attribute = 33, border_color_attribute = 34;
    constexpr DWORD do_not_round = 1, no_border_color = 0xfffffffe;
    DwmSetWindowAttribute(GetHandle(), corner_preference_attribute, &do_not_round, sizeof(do_not_round));
    DwmSetWindowAttribute(GetHandle(), border_color_attribute, &no_border_color, sizeof(no_border_color));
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
  if (player_parent_) {
    // Owned top-level window: stays above the player, hides with it, and never
    // appears in the taskbar or Alt+Tab. Layered for per-pixel alpha.
    overlay_ = CreateWindowEx(
        WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW,
        PlayerEdgeClass(), L"", WS_POPUP | WS_DISABLED, 0, 0, 0, 0,
        GetHandle(), nullptr, GetModuleHandle(nullptr), nullptr);
  }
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
      player_corner_dip_ = std::clamp<int>(*corner, 1, 96);
      ApplyPlayerBackdrop(window);
      UpdatePlayerRegion(window);
      ShowWindow(window, SW_SHOWNOACTIVATE);
      PaintPlayerOverlay(window);
    } else if (name == "playerEdge" && player_parent_ && call.arguments()) {
      const auto colors = std::get_if<std::vector<flutter::EncodableValue>>(call.arguments());
      if (!colors || (colors->size() != 2 && colors->size() != 3)) {
        result->Error("colors", "Expected [topLeft, bottomRight] ARGB values");
        return;
      }
      const auto tl = std::get_if<int64_t>(&(*colors)[0]);
      const auto br = std::get_if<int64_t>(&(*colors)[1]);
      if (!tl || !br) {
        result->Error("colors", "Expected integer ARGB values");
        return;
      }
      overlay_tl_ = static_cast<uint32_t>(*tl);
      overlay_br_ = static_cast<uint32_t>(*br);
      overlay_colors_dirty_ = true;
      if (colors->size() == 3) {
        if (const auto dark = std::get_if<bool>(&(*colors)[2])) {
          if (*dark != player_dark_) {
            player_dark_ = *dark;
            ApplyPlayerBackdrop(window);
          }
        }
      }
      PaintPlayerOverlay(window);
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
  if (overlay_) {
    DestroyWindow(overlay_);
    overlay_ = nullptr;
  }
  tray_.reset();
  if (recognition_channel_) recognition_channel_->SetMethodCallHandler(nullptr);
  recognition_channel_.reset();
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
      ApplyPlayerBackdrop(hwnd);
      if (window_channel_) {
        window_channel_->InvokeMethod("playerMoving", std::make_unique<flutter::EncodableValue>(player_moving_));
      }
    }
    if (message == WM_SIZE || message == WM_DPICHANGED) {
      UpdatePlayerRegion(hwnd);
      PaintPlayerOverlay(hwnd);
    }
    if (message == WM_MOVE) TrackPlayerOverlay(hwnd);
  }
  if (player_parent_ && message == WM_GETMINMAXINFO) {
    const auto dpi = GetDpiForWindow(hwnd);
    auto limits = reinterpret_cast<MINMAXINFO*>(lparam);
    limits->ptMinTrackSize = {MulDiv(236, dpi, 96), MulDiv(88, dpi, 96)};
    return 0;
  }
  if (message == WM_NCCALCSIZE && wparam) {
    if (fullscreen_) return 0;
    auto params = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
    const LONG top = params->rgrc[0].top;
    DefWindowProc(hwnd, message, wparam, lparam);
    const UINT dpi = GetDpiForWindow(hwnd);
    const int resize_edge = GetSystemMetricsForDpi(SM_CYSIZEFRAME, dpi) +
                            GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
    params->rgrc[0].top = top + (IsZoomed(hwnd) ? resize_edge : 0);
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
