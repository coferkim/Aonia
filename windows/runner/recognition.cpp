#include "recognition.h"
#include "playback_capture.h"
#include <WebView2.h>
#include <shlobj.h>
#include <wrl.h>
#include <flutter/standard_method_codec.h>
#include <filesystem>
#include <string>
#include <utility>

namespace {
using Microsoft::WRL::Callback;
using Microsoft::WRL::ComPtr;
using Reply = flutter::MethodResult<flutter::EncodableValue>;
constexpr wchar_t host[] = L"recognition.aonia.invalid";
constexpr wchar_t page[] = L"https://recognition.aonia.invalid/index.html";

struct Capture : std::enable_shared_from_this<Capture> {
  HWND window;
  int serial = 0;
  int32_t candidate_token = 0;
  bool microphone = false;
  flutter::MethodChannel<flutter::EncodableValue>* channel;
  ComPtr<ICoreWebView2Controller> controller;
  std::unique_ptr<Reply> reply;
  std::unique_ptr<PlaybackCapture> audio;
  static constexpr UINT_PTR timer_id = 0xac84;
  Capture(HWND parent, flutter::MethodChannel<flutter::EncodableValue>* bridge)
      : window(parent), channel(bridge) {}
  void StopAudio() {
    KillTimer(window, timer_id);
    RemovePropW(window, L"Aonia.PlaybackCapture");
    audio.reset();
  }
  ~Capture() { StopAudio(); if (controller) controller->Close(); }

  static void CALLBACK Tick(HWND window, UINT, UINT_PTR, DWORD) {
    auto* session = static_cast<Capture*>(GetPropW(window, L"Aonia.PlaybackCapture"));
    if (!session || !session->audio) return;
    std::wstring pcm;
    bool finished = false;
    const HRESULT status = session->audio->Poll(&pcm, &finished);
    if (status == S_FALSE) return;
    if (FAILED(status)) {
      const char* msg = status == HRESULT_FROM_WIN32(ERROR_TIMEOUT)
          ? (session->microphone ? "没有采集到麦克风声音，请靠近麦克风重试" : "没有捕获到设备播放的音乐")
          : (session->microphone ? "麦克风设备已断开或不支持捕获" : "输出设备已断开或不支持捕获");
      session->End({}, msg);
      return;
    }
    if (finished) session->StopAudio();
    const auto sample = (finished ? L"15:" : L"8:") + pcm;
    ComPtr<ICoreWebView2> browser;
    if (FAILED(session->controller->get_CoreWebView2(&browser)) || FAILED(browser->PostWebMessageAsString(sample.c_str()))) session->End({}, "未能传递音频指纹采样");
  }

  void End(const std::string& value, const char* error = nullptr) {
    ++serial;
    StopAudio();
    if (controller) { controller->Close(); controller.Reset(); }
    auto done = std::move(reply);
    if (!done) return;
    if (error) done->Error("recognition", error);
    else done->Success(flutter::EncodableValue(value));
  }

  HRESULT Attach(ICoreWebView2Controller* created, int token) {
    controller = created;
    controller->put_Bounds(RECT{-2, 0, -1, 1});
    ComPtr<ICoreWebView2> browser;
    ComPtr<ICoreWebView2_3> mapping;
    if (FAILED(controller->get_CoreWebView2(&browser)) || FAILED(browser.As(&mapping))) return E_FAIL;
    wchar_t image[32768]{};
    if (!GetModuleFileNameW(nullptr, image, ARRAYSIZE(image))) return E_FAIL;
    auto folder = std::filesystem::path(image).parent_path() / L"data/flutter_assets/assets/recognition";
    if (FAILED(mapping->SetVirtualHostNameToFolderMapping(host, folder.c_str(), COREWEBVIEW2_HOST_RESOURCE_ACCESS_KIND_DENY))) return E_FAIL;
    EventRegistrationToken registration{};
    auto weak = weak_from_this();
    auto nav = Callback<ICoreWebView2NavigationStartingEventHandler>([](ICoreWebView2*, ICoreWebView2NavigationStartingEventArgs* args) {
      LPWSTR uri = nullptr;
      args->get_Uri(&uri);
      args->put_Cancel(!uri || wcscmp(uri, page) != 0);
      CoTaskMemFree(uri);
      return S_OK;
    });
    if (FAILED(browser->add_NavigationStarting(nav.Get(), &registration))) return E_FAIL;
    auto permission = Callback<ICoreWebView2PermissionRequestedEventHandler>([](ICoreWebView2*, ICoreWebView2PermissionRequestedEventArgs* args) {
      return args->put_State(COREWEBVIEW2_PERMISSION_STATE_DENY);
    });
    if (FAILED(browser->add_PermissionRequested(permission.Get(), &registration))) return E_FAIL;
    auto message = Callback<ICoreWebView2WebMessageReceivedEventHandler>([weak, token](ICoreWebView2*, ICoreWebView2WebMessageReceivedEventArgs* args) {
      auto session = weak.lock();
      if (!session || session->serial != token) return S_OK;
      LPWSTR source = nullptr, result = nullptr;
      args->get_Source(&source);
      const bool local = source && wcscmp(source, page) == 0;
      CoTaskMemFree(source);
      if (!local || FAILED(args->TryGetWebMessageAsString(&result)) || !result) return S_OK;
      const std::wstring text(result);
      CoTaskMemFree(result);
      if (text == L"!ready" && !session->audio) {
        session->audio = std::make_unique<PlaybackCapture>();
        if (FAILED(session->audio->Start(session->microphone)) || !SetPropW(session->window, L"Aonia.PlaybackCapture", session.get()) || !SetTimer(session->window, timer_id, 16, Tick)) {
          session->End({}, session->microphone ? "无法打开默认麦克风，请检查系统麦克风权限与设备" : "无法捕获默认播放设备，请检查系统音频输出");
        }
      } else if (const bool early = text.rfind(L"8:", 0) == 0;
                 early || text.rfind(L"15:", 0) == 0) {
        const auto fingerprint = text.substr(early ? 2 : 3);
        if (fingerprint.size() < 4 || fingerprint.size() > 16384 ||
            fingerprint.find_first_not_of(L"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=") != std::wstring::npos) {
          if (!early) session->End({}, "未能生成播放音频指纹");
          return S_OK;
        }
        std::string encoded;
        encoded.reserve(fingerprint.size());
        for (auto character : fingerprint) encoded.push_back(static_cast<char>(character));
        if (early) {
          using Value = flutter::EncodableValue;
          session->channel->InvokeMethod("candidate", std::make_unique<Value>(flutter::EncodableMap{
              {Value("token"), Value(session->candidate_token)},
              {Value("fingerprint"), Value(encoded)},
          }));
        } else {
          session->End(encoded);
        }
      } else session->End({}, text == L"!silence"
          ? (session->microphone ? "未检测到足够音量，请靠近麦克风再试" : "设备没有播放可捕获的音乐")
          : "未能生成音频指纹");
      return S_OK;
    });
    if (FAILED(browser->add_WebMessageReceived(message.Get(), &registration))) return E_FAIL;
    return browser->Navigate(page);
  }

  void Start(std::unique_ptr<Reply> result, int32_t request_token, bool use_mic) {
    if (reply) { result->Error("busy", "已有识别正在进行"); return; }
    reply = std::move(result);
    candidate_token = request_token;
    microphone = use_mic;
    const int token = ++serial;
    auto weak = weak_from_this();
    PWSTR local = nullptr;
    if (FAILED(SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &local))) { End({}, "无法访问本地识别目录"); return; }
    auto profile = std::filesystem::path(local) / L"com.aonia/recognition";
    CoTaskMemFree(local);
    std::error_code failure;
    std::filesystem::create_directories(profile, failure);
    if (failure) { End({}, "无法创建识别目录"); return; }
    auto ready = Callback<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>([weak, token](HRESULT status, ICoreWebView2Environment* environment) {
      auto session = weak.lock();
      if (!session || session->serial != token) return S_OK;
      if (FAILED(status) || !environment) { session->End({}, "未能启动 Microsoft Edge WebView2 运行时"); return S_OK; }
      auto created = Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>([weak, token](HRESULT code, ICoreWebView2Controller* controller) {
        auto session = weak.lock();
        if (!session || session->serial != token) { if (controller) controller->Close(); return S_OK; }
        if (FAILED(code) || !controller || FAILED(session->Attach(controller, token))) session->End({}, "无法加载识别组件");
        return S_OK;
      });
      if (FAILED(environment->CreateCoreWebView2Controller(session->window, created.Get()))) session->End({}, "无法初始化识别组件");
      return S_OK;
    });
    if (FAILED(CreateCoreWebView2EnvironmentWithOptions(nullptr, profile.c_str(), nullptr, ready.Get()))) End({}, "此设备需要 Microsoft Edge WebView2 运行时");
  }
};
}

std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> RecognitionChannel(HWND window, flutter::BinaryMessenger* messenger) {
  auto channel = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(messenger, "aonia/recognition", &flutter::StandardMethodCodec::GetInstance());
  auto capture = std::make_shared<Capture>(window, channel.get());
  channel->SetMethodCallHandler([capture](const auto& call, auto result) {
    if (call.method_name() == "capture" || call.method_name() == "captureMic") {
      const auto token = call.arguments() ? std::get_if<int32_t>(call.arguments()) : nullptr;
      if (!token) { result->Error("invalid", "无效的识别请求"); return; }
      capture->Start(std::move(result), *token, call.method_name() == "captureMic");
    }
    else if (call.method_name() == "cancel") { capture->End({}, "已取消识别"); result->Success(); }
    else result->NotImplemented();
  });
  return channel;
}
