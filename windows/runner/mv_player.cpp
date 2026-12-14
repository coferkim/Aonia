#include "mv_player.h"

#include <WebView2.h>
#include <dwmapi.h>
#include <shlobj.h>
#include <wrl.h>
#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <filesystem>
#include <memory>
#include <string>
#include <utility>
#include <vector>

#include "mv_player_security.h"
#include "resource.h"
#include "window_maximize.h"

namespace {
using Microsoft::WRL::Callback;
using Microsoft::WRL::ComPtr;
using Value = flutter::EncodableValue;
using EncodableMap = flutter::EncodableMap;
using EncodableList = flutter::EncodableList;
using Reply = flutter::MethodResult<Value>;

std::wstring Utf8ToWide(const std::string& input) {
  if (input.empty()) return {};
  const int needed = MultiByteToWideChar(
      CP_UTF8, 0, input.data(), static_cast<int>(input.size()), nullptr, 0);
  if (needed <= 0) return {};
  std::wstring out(static_cast<size_t>(needed), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, input.data(), static_cast<int>(input.size()),
                      out.data(), needed);
  return out;
}

std::string WideToUtf8(const std::wstring& input) {
  if (input.empty()) return {};
  const int needed = WideCharToMultiByte(
      CP_UTF8, 0, input.data(), static_cast<int>(input.size()), nullptr, 0,
      nullptr, nullptr);
  if (needed <= 0) return {};
  std::string out(static_cast<size_t>(needed), '\0');
  WideCharToMultiByte(CP_UTF8, 0, input.data(), static_cast<int>(input.size()),
                      out.data(), needed, nullptr, nullptr);
  return out;
}

std::string ReadString(const EncodableMap& map, const char* key) {
  auto it = map.find(Value(key));
  if (it == map.end()) return {};
  if (const auto* s = std::get_if<std::string>(&it->second)) return *s;
  return {};
}

bool ReadBool(const EncodableMap& map, const char* key, bool fallback) {
  auto it = map.find(Value(key));
  if (it == map.end()) return fallback;
  if (const auto* b = std::get_if<bool>(&it->second)) return *b;
  return fallback;
}

int64_t ReadInt(const EncodableMap& map, const char* key) {
  auto it = map.find(Value(key));
  if (it == map.end()) return 0;
  if (const auto* v32 = std::get_if<int32_t>(&it->second)) return *v32;
  if (const auto* v64 = std::get_if<int64_t>(&it->second)) return *v64;
  return 0;
}

std::vector<int64_t> ReadIntList(const EncodableMap& map, const char* key) {
  std::vector<int64_t> out;
  auto it = map.find(Value(key));
  if (it == map.end()) return out;
  const auto* list = std::get_if<EncodableList>(&it->second);
  if (!list) return out;
  for (const auto& item : *list) {
    if (const auto* v32 = std::get_if<int32_t>(&item)) out.push_back(*v32);
    else if (const auto* v64 = std::get_if<int64_t>(&item)) out.push_back(*v64);
  }
  return out;
}

std::string ExtractJsonField(const std::string& json, const char* key) {
  const std::string needle = std::string("\"") + key + "\":";
  const size_t pos = json.find(needle);
  if (pos == std::string::npos) return {};
  size_t i = pos + needle.size();
  while (i < json.size() && (json[i] == ' ' || json[i] == '\t')) ++i;
  if (i >= json.size()) return {};
  if (json[i] == '"') {
    ++i;
    std::string result;
    while (i < json.size() && json[i] != '"') {
      if (json[i] == '\\' && i + 1 < json.size()) ++i;
      result.push_back(json[i++]);
    }
    return result;
  }
  size_t end = i;
  while (end < json.size() &&
         ((json[end] >= '0' && json[end] <= '9') || json[end] == '-')) {
    ++end;
  }
  return json.substr(i, end - i);
}

struct MvSession : std::enable_shared_from_this<MvSession> {
  HWND parent = nullptr;
  HWND popup = nullptr;
  flutter::MethodChannel<Value>* channel = nullptr;
  int serial = 0;
  bool page_ready = false;
  bool webview_initializing = false;
  bool html_fullscreen = false;
  bool dark_theme = true;
  WINDOWPLACEMENT saved_placement{sizeof(WINDOWPLACEMENT)};
  LONG_PTR saved_style = 0;
  std::string accent_hex = "#e11d48";
  std::wstring pending_script;
  ComPtr<ICoreWebView2Controller> controller;
  ComPtr<ICoreWebView2> webview;

  MvSession(HWND owner, flutter::MethodChannel<Value>* ch)
      : parent(owner), channel(ch) {}

  ~MvSession() { CloseInternal(false); }

  void DispatchOrQueue(const std::wstring& script) {
    if (page_ready && webview) {
      webview->ExecuteScript(script.c_str(), nullptr);
    } else {
      pending_script = script;
    }
  }

  void UpdateWindowCorners(bool square) {
    if (!popup) return;
    constexpr DWORD kWindowCornerPreference = 33;
    // 1 = DWMWCP_DONOTROUND (maximized/fullscreen), 2 = DWMWCP_ROUND (restored)
    const DWORD pref = square ? 1 : 2;
    DwmSetWindowAttribute(popup, kWindowCornerPreference, &pref, sizeof(pref));
  }

  void SyncWindowStateToJs() {
    if (!page_ready || !webview || !popup) return;
    const bool maximized = !html_fullscreen && (IsZoomed(popup) != FALSE);
    std::string js = "window.__aoniaMv&&window.__aoniaMv.setWindowState({maximized:";
    js += maximized ? "true" : "false";
    js += ",fullscreen:";
    js += html_fullscreen ? "true" : "false";
    js += "});";
    webview->ExecuteScript(Utf8ToWide(js).c_str(), nullptr);
  }

  void SetFullscreen(bool enable) {
    if (!popup || enable == html_fullscreen) return;
    html_fullscreen = enable;
    if (enable) {
      saved_placement.length = sizeof(WINDOWPLACEMENT);
      GetWindowPlacement(popup, &saved_placement);
      saved_style = GetWindowLongPtrW(popup, GWL_STYLE);
      MONITORINFO mi{sizeof(MONITORINFO)};
      GetMonitorInfoW(MonitorFromWindow(popup, MONITOR_DEFAULTTONEAREST), &mi);
      const RECT& r = mi.rcMonitor;
      UpdateWindowCorners(true);
      const MARGINS no_margins{0, 0, 0, 0};
      DwmExtendFrameIntoClientArea(popup, &no_margins);
      SetWindowLongPtrW(popup, GWL_STYLE,
                        saved_style & ~(WS_OVERLAPPEDWINDOW | WS_MAXIMIZE));
      SetWindowPos(popup, HWND_TOP, r.left, r.top, r.right - r.left,
                   r.bottom - r.top, SWP_FRAMECHANGED | SWP_NOOWNERZORDER);
    } else {
      SetWindowLongPtrW(popup, GWL_STYLE, saved_style & ~WS_MAXIMIZE);
      SetWindowPlacement(popup, &saved_placement);
      const MARGINS frame_margins{0, 0, 1, 0};
      DwmExtendFrameIntoClientArea(popup, &frame_margins);
      SetWindowPos(popup, nullptr, 0, 0, 0, 0,
                   SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER |
                       SWP_NOOWNERZORDER);
      UpdateWindowCorners(IsZoomed(popup) != FALSE);
    }
    ResizeWebView();
    SyncWindowStateToJs();
  }

  void CloseInternal(bool notify_dart) {
    ++serial;
    page_ready = false;
    webview_initializing = false;
    html_fullscreen = false;
    pending_script.clear();
    if (controller) {
      controller->Close();
      controller.Reset();
    }
    webview.Reset();
    if (popup) {
      HWND closing = popup;
      popup = nullptr;
      SetWindowLongPtrW(closing, GWLP_USERDATA, 0);
      DestroyWindow(closing);
    }
    if (notify_dart && channel) {
      channel->InvokeMethod("closed", nullptr);
    }
  }

  void ResizeWebView() {
    if (!controller || !popup) return;
    RECT bounds{};
    GetClientRect(popup, &bounds);
    controller->put_Bounds(bounds);
  }

  static LRESULT CALLBACK PopupProc(HWND hwnd, UINT msg, WPARAM wparam,
                                    LPARAM lparam) {
    auto* session =
        reinterpret_cast<MvSession*>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
    switch (msg) {
      case WM_GETMINMAXINFO: {
        DefWindowProcW(hwnd, msg, wparam, lparam);
        auto* limits = reinterpret_cast<MINMAXINFO*>(lparam);
        const UINT dpi = GetDpiForWindow(hwnd);
        limits->ptMinTrackSize = {MulDiv(620, dpi, 96), MulDiv(370, dpi, 96)};
        if (!session || !session->html_fullscreen) {
          const HMONITOR monitor =
              MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
          MONITORINFO mi{sizeof(MONITORINFO)};
          if (monitor && GetMonitorInfoW(monitor, &mi)) {
            const RECT work = aonia::MaximizedWorkArea(hwnd);
            aonia::ApplyMaximizedMinMaxInfo(*limits, mi.rcMonitor, work);
          }
        }
        return 0;
      }
      case WM_NCACTIVATE:
        if ((!session || !session->html_fullscreen) && !IsIconic(hwnd)) {
          return DefWindowProcW(hwnd, msg, wparam, static_cast<LPARAM>(-1));
        }
        break;
      case WM_NCCALCSIZE: {
        if (wparam) {
          if (session && session->html_fullscreen) return 0;
          auto* params = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
          if (IsZoomed(hwnd)) {
            params->rgrc[0] = aonia::MaximizedWorkAreaForRect(params->rgrc[0]);
            return 0;
          }
          const LONG top = params->rgrc[0].top;
          DefWindowProcW(hwnd, msg, wparam, lparam);
          params->rgrc[0].top = top;
          return 0;
        }
        break;
      }
      case WM_SIZE:
        if (session) {
          if (!session->html_fullscreen &&
              (wparam == SIZE_MAXIMIZED || wparam == SIZE_RESTORED)) {
            session->UpdateWindowCorners(wparam == SIZE_MAXIMIZED);
          }
          session->ResizeWebView();
          session->SyncWindowStateToJs();
        }
        return 0;
      case WM_CLOSE:
        if (session) session->CloseInternal(true);
        return 0;
      case WM_NCDESTROY:
        SetWindowLongPtrW(hwnd, GWLP_USERDATA, 0);
        return 0;
    }
    return DefWindowProcW(hwnd, msg, wparam, lparam);
  }

  static const wchar_t* PopupClass() {
    static bool registered = false;
    if (!registered) {
      HINSTANCE inst = GetModuleHandleW(nullptr);
      WNDCLASSW wc{};
      wc.lpfnWndProc = PopupProc;
      wc.hInstance = inst;
      wc.hIcon = LoadIconW(inst, MAKEINTRESOURCEW(IDI_APP_ICON));
      wc.hCursor = LoadCursor(nullptr, IDC_ARROW);
      wc.hbrBackground = CreateSolidBrush(RGB(12, 13, 17));
      wc.lpszClassName = L"AoniaMvPlayerWindow";
      RegisterClassW(&wc);
      registered = true;
    }
    return L"AoniaMvPlayerWindow";
  }

  void HandleWebMessage(const std::string& json) {
    const std::string type = ExtractJsonField(json, "type");
    if (type == "drag" && popup && !html_fullscreen) {
      ReleaseCapture();
      POINT pt{};
      GetCursorPos(&pt);
      PostMessageW(popup, WM_NCLBUTTONDOWN, HTCAPTION, MAKELPARAM(pt.x, pt.y));
      return;
    }
    if (type == "resize" && popup && !html_fullscreen && !IsZoomed(popup)) {
      const std::string edge = ExtractJsonField(json, "edge");
      WPARAM hit = HTTOP;
      if (edge == "topleft") hit = HTTOPLEFT;
      else if (edge == "topright") hit = HTTOPRIGHT;
      ReleaseCapture();
      POINT pt{};
      GetCursorPos(&pt);
      PostMessageW(popup, WM_NCLBUTTONDOWN, hit, MAKELPARAM(pt.x, pt.y));
      return;
    }
    if (type == "minimize" && popup) {
      ShowWindow(popup, SW_MINIMIZE);
      return;
    }
    if (type == "maximize" && popup && !html_fullscreen) {
      ShowWindow(popup, IsZoomed(popup) ? SW_RESTORE : SW_MAXIMIZE);
      return;
    }
    if (type == "close" && popup) {
      PostMessageW(popup, WM_CLOSE, 0, 0);
      return;
    }

    if (!channel) return;
    const std::string mv_id = ExtractJsonField(json, "mvId");
    if (type == "resolution" && !mv_id.empty()) {
      const int64_t resolution =
          std::strtoll(ExtractJsonField(json, "resolution").c_str(), nullptr, 10);
      if (resolution > 0) {
        EncodableMap payload;
        payload[Value("mvId")] = Value(mv_id);
        payload[Value("resolution")] = Value(static_cast<int32_t>(resolution));
        channel->InvokeMethod("switchResolution",
                              std::make_unique<Value>(std::move(payload)));
      }
    } else if (type == "retry" && !mv_id.empty()) {
      EncodableMap payload;
      payload[Value("mvId")] = Value(mv_id);
      channel->InvokeMethod("retry",
                            std::make_unique<Value>(std::move(payload)));
    }
  }

  HRESULT Attach(ICoreWebView2Controller* created, int token) {
    controller = created;
    ComPtr<ICoreWebView2Controller2> ctrl2;
    if (SUCCEEDED(controller.As(&ctrl2)) && ctrl2) {
      COREWEBVIEW2_COLOR bg{255, 12, 13, 17};
      ctrl2->put_DefaultBackgroundColor(bg);
    }
    ResizeWebView();
    controller->put_IsVisible(TRUE);

    if (FAILED(controller->get_CoreWebView2(&webview)) || !webview) {
      return E_FAIL;
    }

    ComPtr<ICoreWebView2Settings> settings;
    if (SUCCEEDED(webview->get_Settings(&settings)) && settings) {
      settings->put_AreDefaultContextMenusEnabled(FALSE);
      settings->put_IsStatusBarEnabled(FALSE);
      settings->put_IsZoomControlEnabled(FALSE);
      settings->put_AreDevToolsEnabled(FALSE);
    }

    EventRegistrationToken reg{};
    auto weak = weak_from_this();

    auto nav_filter = Callback<ICoreWebView2NavigationStartingEventHandler>(
        [](ICoreWebView2*, ICoreWebView2NavigationStartingEventArgs* args) {
          LPWSTR uri = nullptr;
          args->get_Uri(&uri);
          const std::wstring value = uri ? uri : L"";
          CoTaskMemFree(uri);
          const bool ok = value == L"about:blank" ||
                          value.rfind(L"data:text/html", 0) == 0;
          if (!ok) args->put_Cancel(TRUE);
          return S_OK;
        });
    webview->add_NavigationStarting(nav_filter.Get(), &reg);

    webview->AddWebResourceRequestedFilter(
        L"*", COREWEBVIEW2_WEB_RESOURCE_CONTEXT_ALL);
    auto resource_filter = Callback<ICoreWebView2WebResourceRequestedEventHandler>(
        [](ICoreWebView2*, ICoreWebView2WebResourceRequestedEventArgs* args) {
          ComPtr<ICoreWebView2WebResourceRequest> req;
          if (FAILED(args->get_Request(&req)) || !req) return S_OK;
          LPWSTR uri = nullptr;
          req->get_Uri(&uri);
          const bool allowed = uri && aonia::IsAllowedMvMediaUrl(uri);
          CoTaskMemFree(uri);
          if (allowed) {
            ComPtr<ICoreWebView2HttpRequestHeaders> headers;
            if (SUCCEEDED(req->get_Headers(&headers)) && headers) {
              headers->SetHeader(L"Referer", L"https://music.163.com/");
            }
          }
          return S_OK;
        });
    webview->add_WebResourceRequested(resource_filter.Get(), &reg);

    auto fs_handler =
        Callback<ICoreWebView2ContainsFullScreenElementChangedEventHandler>(
            [weak, token](ICoreWebView2* sender, IUnknown*) {
              auto session = weak.lock();
              if (!session || session->serial != token) return S_OK;
              BOOL full = FALSE;
              if (SUCCEEDED(sender->get_ContainsFullScreenElement(&full))) {
                session->SetFullscreen(full != FALSE);
              }
              return S_OK;
            });
    webview->add_ContainsFullScreenElementChanged(fs_handler.Get(), &reg);

    auto msg_handler = Callback<ICoreWebView2WebMessageReceivedEventHandler>(
        [weak, token](ICoreWebView2*,
                      ICoreWebView2WebMessageReceivedEventArgs* args) {
          auto session = weak.lock();
          if (!session || session->serial != token) return S_OK;
          LPWSTR raw = nullptr;
          if (SUCCEEDED(args->TryGetWebMessageAsString(&raw)) && raw) {
            const std::string json = WideToUtf8(raw);
            CoTaskMemFree(raw);
            session->HandleWebMessage(json);
          }
          return S_OK;
        });
    webview->add_WebMessageReceived(msg_handler.Get(), &reg);

    auto ready_handler = Callback<ICoreWebView2NavigationCompletedEventHandler>(
        [weak, token](ICoreWebView2*, ICoreWebView2NavigationCompletedEventArgs*) {
          auto session = weak.lock();
          if (!session || session->serial != token || !session->webview) {
            return S_OK;
          }
          session->page_ready = true;
          session->webview_initializing = false;
          session->SyncWindowStateToJs();
          if (!session->pending_script.empty()) {
            const std::wstring script = std::move(session->pending_script);
            session->pending_script.clear();
            session->webview->ExecuteScript(script.c_str(), nullptr);
          }
          return S_OK;
        });
    webview->add_NavigationCompleted(ready_handler.Get(), &reg);

    const std::wstring html =
        Utf8ToWide(aonia::BuildMvPlayerHtml(accent_hex, dark_theme));
    return webview->NavigateToString(html.c_str());
  }

  bool EnsureWindow(const std::wstring& window_title,
                    std::string* error_out) {
    if (popup && IsWindow(popup)) {
      SetWindowTextW(popup, window_title.c_str());
      if (IsIconic(popup)) ShowWindow(popup, SW_RESTORE);
      SetForegroundWindow(popup);
      return true;
    }

    RECT area{};
    HMONITOR monitor =
        parent ? MonitorFromWindow(parent, MONITOR_DEFAULTTONEAREST) : nullptr;
    MONITORINFO mi{sizeof(MONITORINFO)};
    if (monitor && GetMonitorInfoW(monitor, &mi)) {
      area = mi.rcWork;
    } else {
      SystemParametersInfoW(SPI_GETWORKAREA, 0, &area, 0);
    }

    const UINT dpi = parent ? GetDpiForWindow(parent) : 96;
    const int avail_w = area.right - area.left;
    const int avail_h = area.bottom - area.top;
    const int width = (std::min)(avail_w - 40, MulDiv(1060, dpi, 96));
    const int height = (std::min)(avail_h - 40, MulDiv(616, dpi, 96));
    const int left = area.left + (avail_w - width) / 2;
    const int top = area.top + (avail_h - height) / 2;

    // Use WS_OVERLAPPEDWINDOW (including WS_CAPTION) so Windows DWM plays
    // native open, close, minimize, maximize, and restore zoom animations.
    popup = CreateWindowExW(
        0, PopupClass(), window_title.c_str(),
        WS_OVERLAPPEDWINDOW | WS_CLIPCHILDREN,
        left, top, width, height, nullptr, nullptr, GetModuleHandleW(nullptr),
        nullptr);
    if (!popup) {
      if (error_out) *error_out = "无法创建 MV 播放窗口";
      return false;
    }
    SetWindowLongPtrW(popup, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(this));

    constexpr DWORD kUseImmersiveDarkMode = 20;
    constexpr DWORD kBorderColor = 34;
    constexpr DWORD kNoBorderColor = 0xfffffffe;
    const BOOL dark_title = TRUE;
    const BOOL disable_transitions = FALSE;
    DwmSetWindowAttribute(popup, kUseImmersiveDarkMode, &dark_title,
                          sizeof(dark_title));
    DwmSetWindowAttribute(popup, kBorderColor, &kNoBorderColor,
                          sizeof(kNoBorderColor));
    DwmSetWindowAttribute(popup, DWMWA_TRANSITIONS_FORCEDISABLED,
                          &disable_transitions, sizeof(disable_transitions));
    const MARGINS frame_margins{0, 0, 1, 0};
    DwmExtendFrameIntoClientArea(popup, &frame_margins);
    UpdateWindowCorners(false);
    SetWindowPos(popup, nullptr, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE |
                     SWP_FRAMECHANGED);
    ShowWindow(popup, SW_SHOWNORMAL);
    SetForegroundWindow(popup);

    const int token = ++serial;
    page_ready = false;
    webview_initializing = true;

    PWSTR local = nullptr;
    if (FAILED(SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &local))) {
      CloseInternal(false);
      if (error_out) *error_out = "无法定位应用数据目录";
      return false;
    }
    auto profile = std::filesystem::path(local) / L"com.aonia/mv-webview";
    CoTaskMemFree(local);
    std::error_code ec;
    std::filesystem::create_directories(profile, ec);

    auto weak = weak_from_this();
    auto ready =
        Callback<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>(
            [weak, token](HRESULT status, ICoreWebView2Environment* env) {
              auto session = weak.lock();
              if (!session || session->serial != token || !session->popup) {
                return S_OK;
              }
              if (FAILED(status) || !env) {
                session->CloseInternal(true);
                return S_OK;
              }
              auto created =
                  Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
                      [weak, token](HRESULT code,
                                    ICoreWebView2Controller* ctrl) {
                        auto session = weak.lock();
                        if (!session || session->serial != token ||
                            !session->popup) {
                          if (ctrl) ctrl->Close();
                          return S_OK;
                        }
                        if (FAILED(code) || !ctrl ||
                            FAILED(session->Attach(ctrl, token))) {
                          session->CloseInternal(true);
                        }
                        return S_OK;
                      });
              if (FAILED(env->CreateCoreWebView2Controller(session->popup,
                                                           created.Get()))) {
                session->CloseInternal(true);
              }
              return S_OK;
            });
    if (FAILED(CreateCoreWebView2EnvironmentWithOptions(
            nullptr, profile.c_str(), nullptr, ready.Get()))) {
      CloseInternal(false);
      if (error_out) *error_out = "此设备需要 Microsoft Edge WebView2 运行时";
      return false;
    }
    return true;
  }

  void OpenLoading(const EncodableMap& args, std::unique_ptr<Reply> result) {
    const std::string mv_id = ReadString(args, "mvId");
    const std::string title = ReadString(args, "title");
    const std::string artist = ReadString(args, "artist");
    const std::string cover = ReadString(args, "cover");
    const std::string accent = ReadString(args, "accent");
    dark_theme = ReadBool(args, "dark", true);
    if (!accent.empty()) accent_hex = aonia::SanitizeAccentHex(accent);

    const std::wstring wcover = Utf8ToWide(cover);
    const std::string safe_cover =
        (!wcover.empty() && aonia::IsAllowedMvMediaUrl(wcover)) ? cover : "";

    std::string caption = title.empty() ? "Aonia MV" : (title + " - Aonia MV");
    std::string err;
    if (!EnsureWindow(Utf8ToWide(caption), &err)) {
      result->Error("webview2", err);
      return;
    }

    std::string js = "window.__aoniaMv&&window.__aoniaMv.setLoading({";
    js += "mvId:" + aonia::EscapeJsonString(mv_id);
    js += ",title:" + aonia::EscapeJsonString(title);
    js += ",artist:" + aonia::EscapeJsonString(artist);
    js += ",cover:" + aonia::EscapeJsonString(safe_cover);
    js += ",accent:" + aonia::EscapeJsonString(accent_hex);
    js += ",dark:" + std::string(dark_theme ? "true" : "false");
    js += "});";
    DispatchOrQueue(Utf8ToWide(js));
    result->Success(Value(true));
  }

  void LoadStream(const EncodableMap& args, std::unique_ptr<Reply> result) {
    const std::string mv_id = ReadString(args, "mvId");
    const std::string title = ReadString(args, "title");
    const std::string artist = ReadString(args, "artist");
    const std::string cover = ReadString(args, "cover");
    const std::string publish = ReadString(args, "publishTime");
    const std::string url = ReadString(args, "url");
    const std::string accent = ReadString(args, "accent");
    dark_theme = ReadBool(args, "dark", dark_theme);
    const int64_t resolution = ReadInt(args, "resolution");
    const int64_t play_count = ReadInt(args, "playCount");
    const auto resolutions = ReadIntList(args, "resolutions");

    if (!aonia::IsAllowedMvMediaUrl(Utf8ToWide(url))) {
      result->Error("invalid", "MV 视频地址不受支持");
      return;
    }
    if (!accent.empty()) accent_hex = aonia::SanitizeAccentHex(accent);
    const std::wstring wcover = Utf8ToWide(cover);
    const std::string safe_cover =
        (!wcover.empty() && aonia::IsAllowedMvMediaUrl(wcover)) ? cover : "";

    std::string caption = title.empty() ? "Aonia MV" : (title + " - Aonia MV");
    std::string err;
    if (!EnsureWindow(Utf8ToWide(caption), &err)) {
      result->Error("webview2", err);
      return;
    }

    std::string js = "window.__aoniaMv&&window.__aoniaMv.load({";
    js += "mvId:" + aonia::EscapeJsonString(mv_id);
    js += ",title:" + aonia::EscapeJsonString(title);
    js += ",artist:" + aonia::EscapeJsonString(artist);
    js += ",cover:" + aonia::EscapeJsonString(safe_cover);
    js += ",publishTime:" + aonia::EscapeJsonString(publish);
    js += ",playCount:" + std::to_string(play_count);
    js += ",url:" + aonia::EscapeJsonString(url);
    js += ",resolution:" + std::to_string(resolution > 0 ? resolution : 1080);
    js += ",accent:" + aonia::EscapeJsonString(accent_hex);
    js += ",dark:" + std::string(dark_theme ? "true" : "false");
    js += ",resolutions:[";
    for (size_t i = 0; i < resolutions.size(); ++i) {
      if (i != 0) js.push_back(',');
      js += std::to_string(resolutions[i]);
    }
    js += "]});";
    DispatchOrQueue(Utf8ToWide(js));
    result->Success(Value(true));
  }

  void SwitchStream(const EncodableMap& args, std::unique_ptr<Reply> result) {
    const std::string mv_id = ReadString(args, "mvId");
    const std::string url = ReadString(args, "url");
    const int64_t resolution = ReadInt(args, "resolution");
    if (!aonia::IsAllowedMvMediaUrl(Utf8ToWide(url))) {
      result->Error("invalid", "MV 视频地址不受支持");
      return;
    }
    if (!popup || !IsWindow(popup)) {
      result->Success(Value(false));
      return;
    }
    std::string js = "window.__aoniaMv&&window.__aoniaMv.setStream({";
    js += "mvId:" + aonia::EscapeJsonString(mv_id);
    js += ",url:" + aonia::EscapeJsonString(url);
    js += ",resolution:" + std::to_string(resolution > 0 ? resolution : 1080);
    js += "});";
    DispatchOrQueue(Utf8ToWide(js));
    result->Success(Value(true));
  }

  void ShowError(const EncodableMap& args, std::unique_ptr<Reply> result) {
    const std::string message = ReadString(args, "message");
    if (!popup || !IsWindow(popup)) {
      result->Success(Value(false));
      return;
    }
    std::string js = "window.__aoniaMv&&window.__aoniaMv.setError({message:";
    js += aonia::EscapeJsonString(message);
    js += "});";
    DispatchOrQueue(Utf8ToWide(js));
    result->Success(Value(true));
  }
};
}  // namespace

std::unique_ptr<flutter::MethodChannel<Value>> MvPlayerChannel(
    HWND parent_window, flutter::BinaryMessenger* messenger) {
  auto channel = std::make_unique<flutter::MethodChannel<Value>>(
      messenger, "aonia/mv-player",
      &flutter::StandardMethodCodec::GetInstance());
  auto session = std::make_shared<MvSession>(parent_window, channel.get());
  channel->SetMethodCallHandler([session](const auto& call, auto result) {
    const auto& method = call.method_name();
    if (method == "close") {
      session->CloseInternal(false);
      result->Success();
      return;
    }
    const auto* args = call.arguments()
                           ? std::get_if<EncodableMap>(call.arguments())
                           : nullptr;
    if (!args) {
      result->Error("invalid", "缺少 MV 播放参数");
      return;
    }
    if (method == "open") {
      session->OpenLoading(*args, std::move(result));
    } else if (method == "load") {
      session->LoadStream(*args, std::move(result));
    } else if (method == "setStream") {
      session->SwitchStream(*args, std::move(result));
    } else if (method == "setError") {
      session->ShowError(*args, std::move(result));
    } else {
      result->NotImplemented();
    }
  });
  return channel;
}
