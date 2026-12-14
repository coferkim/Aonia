#include "verify_webview.h"

#include <WebView2.h>
#include <dwmapi.h>
#include <shlobj.h>
#include <wrl.h>
#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <filesystem>
#include <map>
#include <string>
#include <utility>

namespace {
using Microsoft::WRL::Callback;
using Microsoft::WRL::ComPtr;
using Value = flutter::EncodableValue;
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

bool EndsWithInsensitive(const std::wstring& value, const wchar_t* suffix) {
  const size_t suffix_len = wcslen(suffix);
  if (value.size() < suffix_len) return false;
  return _wcsicmp(value.c_str() + value.size() - suffix_len, suffix) == 0;
}

bool IsAllowedVerifyUrl(const std::wstring& url) {
  if (url.rfind(L"https://", 0) != 0) return false;
  const size_t host_start = 8;
  size_t host_end = url.find_first_of(L"/?#:", host_start);
  if (host_end == std::wstring::npos) host_end = url.size();
  const std::wstring host = url.substr(host_start, host_end - host_start);
  if (host.empty()) return false;
  constexpr const wchar_t* kAllowed[] = {
      L"music.163.com", L"163.com", L"126.net", L"127.net",
      L"163yun.com",    L"yidun.com",
  };
  for (const auto* domain : kAllowed) {
    if (_wcsicmp(host.c_str(), domain) == 0) return true;
    std::wstring dot_domain = L".";
    dot_domain += domain;
    if (EndsWithInsensitive(host, dot_domain.c_str())) return true;
  }
  return false;
}

struct VerifySession : std::enable_shared_from_this<VerifySession> {
  HWND parent = nullptr;
  HWND popup = nullptr;
  int serial = 0;
  ComPtr<ICoreWebView2Controller> controller;
  std::unique_ptr<Reply> reply;
  std::wstring target_url;
  std::map<std::wstring, std::wstring> cookies;

  explicit VerifySession(HWND owner) : parent(owner) {}

  ~VerifySession() { CloseInternal(false); }

  void CloseInternal(bool completed) {
    ++serial;
    if (controller) {
      controller->Close();
      controller.Reset();
    }
    if (popup) {
      HWND closing = popup;
      popup = nullptr;
      SetWindowLongPtrW(closing, GWLP_USERDATA, 0);
      DestroyWindow(closing);
    }
    auto done = std::move(reply);
    if (done) {
      done->Success(Value(completed));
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
        reinterpret_cast<VerifySession*>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
    switch (msg) {
      case WM_SIZE:
        if (session) session->ResizeWebView();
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
      WNDCLASSW wc{};
      wc.lpfnWndProc = PopupProc;
      wc.hInstance = GetModuleHandleW(nullptr);
      wc.hCursor = LoadCursor(nullptr, IDC_ARROW);
      wc.hbrBackground = reinterpret_cast<HBRUSH>(COLOR_WINDOW + 1);
      wc.lpszClassName = L"AoniaVerifyPopup";
      RegisterClassW(&wc);
      registered = true;
    }
    return L"AoniaVerifyPopup";
  }

  HRESULT Attach(ICoreWebView2Controller* created, int token) {
    controller = created;
    ResizeWebView();
    controller->put_IsVisible(TRUE);

    ComPtr<ICoreWebView2> webview;
    if (FAILED(controller->get_CoreWebView2(&webview)) || !webview) {
      return E_FAIL;
    }

    // Seed NetEase session cookies so the verification challenge maps to the
    // exact account that triggered it.
    ComPtr<ICoreWebView2_2> webview2;
    if (SUCCEEDED(webview.As(&webview2)) && webview2) {
      ComPtr<ICoreWebView2CookieManager> manager;
      if (SUCCEEDED(webview2->get_CookieManager(&manager)) && manager) {
        for (const auto& [name, val] : cookies) {
          ComPtr<ICoreWebView2Cookie> cookie;
          if (SUCCEEDED(manager->CreateCookie(name.c_str(), val.c_str(),
                                              L".music.163.com", L"/",
                                              &cookie)) &&
              cookie) {
            manager->AddOrUpdateCookie(cookie.Get());
          }
        }
      }
    }

    EventRegistrationToken reg{};
    auto weak = weak_from_this();
    auto nav_filter = Callback<ICoreWebView2NavigationStartingEventHandler>(
        [](ICoreWebView2*, ICoreWebView2NavigationStartingEventArgs* args) {
          LPWSTR uri = nullptr;
          args->get_Uri(&uri);
          const bool ok = uri && IsAllowedVerifyUrl(uri);
          CoTaskMemFree(uri);
          if (!ok) args->put_Cancel(TRUE);
          return S_OK;
        });
    webview->add_NavigationStarting(nav_filter.Get(), &reg);

    auto close_requested = Callback<ICoreWebView2WindowCloseRequestedEventHandler>(
        [weak, token](ICoreWebView2*, IUnknown*) {
          if (auto session = weak.lock(); session && session->serial == token) {
            session->CloseInternal(true);
          }
          return S_OK;
        });
    webview->add_WindowCloseRequested(close_requested.Get(), &reg);

    return webview->Navigate(target_url.c_str());
  }

  void Open(std::unique_ptr<Reply> result, const std::wstring& url,
            const std::wstring& title,
            std::map<std::wstring, std::wstring> session_cookies) {
    if (!IsAllowedVerifyUrl(url)) {
      result->Error("invalid", "仅支持在安全验证窗口打开网易云官方验证页面");
      return;
    }
    CloseInternal(false);
    reply = std::move(result);
    target_url = url;
    cookies = std::move(session_cookies);
    const int token = ++serial;

    RECT owner_rect{};
    if (parent && GetWindowRect(parent, &owner_rect)) {
      // Centered over parent window.
    } else {
      SystemParametersInfoW(SPI_GETWORKAREA, 0, &owner_rect, 0);
    }
    const UINT dpi = parent ? GetDpiForWindow(parent) : 96;
    const int width = MulDiv(500, dpi, 96);
    const int height = MulDiv(620, dpi, 96);
    const int left = (owner_rect.left + owner_rect.right - width) / 2;
    const int top = (owner_rect.top + owner_rect.bottom - height) / 2;

    popup = CreateWindowExW(
        WS_EX_DLGMODALFRAME, PopupClass(),
        title.empty() ? L"网易云安全验证" : title.c_str(),
        WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_THICKFRAME,
        left, top, width, height, parent, nullptr, GetModuleHandleW(nullptr),
        nullptr);
    if (!popup) {
      auto done = std::move(reply);
      if (done) done->Error("window", "无法创建安全验证窗口");
      return;
    }
    SetWindowLongPtrW(popup, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(this));
    ShowWindow(popup, SW_SHOWNORMAL);

    PWSTR local = nullptr;
    if (FAILED(SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &local))) {
      CloseInternal(false);
      return;
    }
    auto profile = std::filesystem::path(local) / L"com.aonia/verify-webview";
    CoTaskMemFree(local);
    std::error_code ec;
    std::filesystem::create_directories(profile, ec);

    auto weak = weak_from_this();
    auto ready = Callback<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>(
        [weak, token](HRESULT status, ICoreWebView2Environment* env) {
          auto session = weak.lock();
          if (!session || session->serial != token || !session->popup) return S_OK;
          if (FAILED(status) || !env) {
            auto done = std::move(session->reply);
            session->CloseInternal(false);
            if (done) done->Error("webview2", "此设备需要 Microsoft Edge WebView2 运行时");
            return S_OK;
          }
          auto created = Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
              [weak, token](HRESULT code, ICoreWebView2Controller* ctrl) {
                auto session = weak.lock();
                if (!session || session->serial != token || !session->popup) {
                  if (ctrl) ctrl->Close();
                  return S_OK;
                }
                if (FAILED(code) || !ctrl || FAILED(session->Attach(ctrl, token))) {
                  auto done = std::move(session->reply);
                  session->CloseInternal(false);
                  if (done) done->Error("webview2", "无法加载安全验证页面");
                }
                return S_OK;
              });
          if (FAILED(env->CreateCoreWebView2Controller(session->popup, created.Get()))) {
            auto done = std::move(session->reply);
            session->CloseInternal(false);
            if (done) done->Error("webview2", "无法初始化安全验证页面");
          }
          return S_OK;
        });
    if (FAILED(CreateCoreWebView2EnvironmentWithOptions(
            nullptr, profile.c_str(), nullptr, ready.Get()))) {
      auto done = std::move(reply);
      CloseInternal(false);
      if (done) done->Error("webview2", "此设备需要 Microsoft Edge WebView2 运行时");
    }
  }
};
}  // namespace

std::unique_ptr<flutter::MethodChannel<Value>> VerifyWebViewChannel(
    HWND parent_window, flutter::BinaryMessenger* messenger) {
  auto channel = std::make_unique<flutter::MethodChannel<Value>>(
      messenger, "aonia/security-verify",
      &flutter::StandardMethodCodec::GetInstance());
  auto session = std::make_shared<VerifySession>(parent_window);
  channel->SetMethodCallHandler([session](const auto& call, auto result) {
    if (call.method_name() == "open") {
      const auto* args = call.arguments()
                             ? std::get_if<flutter::EncodableMap>(call.arguments())
                             : nullptr;
      if (!args) {
        result->Error("invalid", "缺少验证参数");
        return;
      }
      std::string url_utf8, title_utf8;
      if (auto it = args->find(Value("url")); it != args->end()) {
        if (auto* s = std::get_if<std::string>(&it->second)) url_utf8 = *s;
      }
      if (auto it = args->find(Value("title")); it != args->end()) {
        if (auto* s = std::get_if<std::string>(&it->second)) title_utf8 = *s;
      }
      std::map<std::wstring, std::wstring> cookies;
      if (auto it = args->find(Value("cookies")); it != args->end()) {
        if (auto* map = std::get_if<flutter::EncodableMap>(&it->second)) {
          for (const auto& [k, v] : *map) {
            const auto* ks = std::get_if<std::string>(&k);
            const auto* vs = std::get_if<std::string>(&v);
            if (ks && vs && !ks->empty()) {
              cookies[Utf8ToWide(*ks)] = Utf8ToWide(*vs);
            }
          }
        }
      }
      session->Open(std::move(result), Utf8ToWide(url_utf8),
                    Utf8ToWide(title_utf8), std::move(cookies));
    } else if (call.method_name() == "close") {
      session->CloseInternal(false);
      result->Success();
    } else {
      result->NotImplemented();
    }
  });
  return channel;
}
