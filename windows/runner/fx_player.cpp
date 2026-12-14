// =============================================================================
// fx_player.cpp —— Windows 实时音效播放引擎实现
// MediaFoundation 解码 → portable_audio_fx DSP → WASAPI 共享模式输出。
// 单实例全局播放器（应用同一时刻只播放一首曲目）。
// =============================================================================
#include "fx_player.h"

#include <windows.h>
#include <mmdeviceapi.h>
#include <audioclient.h>
#include <mfapi.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#include <mferror.h>
#include <wrl/client.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <cstring>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include "fx_render_buffer.h"
#include "portable_audio_fx/00_Common_公共DSP组件/audio_engine.hpp"

using Microsoft::WRL::ComPtr;

namespace {

constexpr int kStateStopped = 0;
constexpr int kStatePlaying = 1;
constexpr int kStatePaused = 2;
constexpr int kStateCompleted = 3;
constexpr UINT32 kStereoFrameBytes = 2 * sizeof(float);

struct FxPlayer {
  std::mutex apiMutex;
  std::condition_variable openCv;

  std::atomic<int> state{kStateStopped};
  std::atomic<bool> stopFlag{false};
  std::atomic<bool> resetPending{false};
  std::atomic<long long> generation{0};
  // 工作线程全程持有，保证同一时刻只有一个线程操作 AudioFxEngine
  std::mutex engineMutex;

  std::atomic<double> volume{1.0};
  std::atomic<double> rate{1.0};
  std::atomic<double> positionMs{0.0};
  std::atomic<double> durationMs{0.0};
  std::atomic<bool> seekPending{false};
  std::atomic<double> seekMs{0.0};

  std::atomic<int> pendingPreset{0};
  std::atomic<double> pendingIntensity{1.0};
  portable_fx::AudioFxEngine engine;

  bool openDone = false;
  int openResult = -1;
  long long openGen = -1;
  std::thread worker;

  static FxPlayer& Instance() {
    // Process-lifetime singleton: avoids invoking ~std::thread() (std::terminate)
    // or destroying mutexes while a detached WASAPI/MF worker is still unwinding
    // during process shutdown.
    static auto* instance = new FxPlayer();
    return *instance;
  }

  void ReportOpen(long long gen, int result, int newState) {
    {
      std::lock_guard<std::mutex> lock(apiMutex);
      openDone = true;
      openResult = result;
      openGen = gen;
    }
    if (gen == generation.load()) state.store(newState);
    openCv.notify_all();
  }

  void Worker(std::wstring source, long long gen) {
    HRESULT hr = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    if (FAILED(hr)) {
      ReportOpen(gen, static_cast<int>(hr), kStateStopped);
      return;
    }
    static std::once_flag mfOnce;
    std::call_once(mfOnce, [] { MFStartup(MF_VERSION); });

    ComPtr<IMFSourceReader> reader;
    ComPtr<IAudioClient> client;
    ComPtr<IAudioRenderClient> render;
    HANDLE event = nullptr;
    std::optional<aonia::FxOutputFormat> format;
    UINT32 bufferFrames = 0;
    UINT32 mixRate = 0;

    auto active = [&] {
      return !stopFlag.load() && gen == generation.load();
    };
    auto cleanup = [&] {
      render.Reset();
      client.Reset();
      reader.Reset();
      if (event) CloseHandle(event);
      CoUninitialize();
    };
    auto fail = [&](HRESULT code) {
      cleanup();
      ReportOpen(gen, static_cast<int>(code), kStateStopped);
    };

    // ---- WASAPI 输出设备 ----
    {
      ComPtr<IMMDeviceEnumerator> enumerator;
      ComPtr<IMMDevice> device;
      WAVEFORMATEX* mix = nullptr;
      hr = CoCreateInstance(
          __uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
          IID_PPV_ARGS(&enumerator));
      if (SUCCEEDED(hr))
        hr = enumerator->GetDefaultAudioEndpoint(eRender, eConsole, &device);
      if (SUCCEEDED(hr))
        hr = device->Activate(__uuidof(IAudioClient), CLSCTX_ALL, nullptr,
                              reinterpret_cast<void**>(client.GetAddressOf()));
      if (SUCCEEDED(hr)) hr = client->GetMixFormat(&mix);
      if (SUCCEEDED(hr)) {
        mixRate = mix->nSamplesPerSec;
        format = aonia::FxOutputFormat::FromWave(*mix);
        hr = format ? client->Initialize(AUDCLNT_SHAREMODE_SHARED,
                                         AUDCLNT_STREAMFLAGS_EVENTCALLBACK,
                                         0, 0, mix, nullptr)
                    : AUDCLNT_E_UNSUPPORTED_FORMAT;
      }
      CoTaskMemFree(mix);
      if (SUCCEEDED(hr)) hr = client->GetService(IID_PPV_ARGS(&render));
      if (SUCCEEDED(hr)) hr = client->GetBufferSize(&bufferFrames);
      if (SUCCEEDED(hr)) {
        event = CreateEventW(nullptr, FALSE, FALSE, nullptr);
        if (!event) hr = E_OUTOFMEMORY;
      }
      if (SUCCEEDED(hr)) hr = client->SetEventHandle(event);
    }
    if (FAILED(hr)) {
      fail(hr);
      return;
    }

    // ---- MediaFoundation 解码源 ----
    hr = MFCreateSourceReaderFromURL(source.c_str(), nullptr, &reader);
    if (SUCCEEDED(hr)) {
      ComPtr<IMFMediaType> out;
      hr = MFCreateMediaType(&out);
      if (SUCCEEDED(hr)) {
        out->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio);
        out->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_Float);
        out->SetUINT32(MF_MT_AUDIO_NUM_CHANNELS, 2);
        out->SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, mixRate);
        out->SetUINT32(MF_MT_AUDIO_BLOCK_ALIGNMENT, kStereoFrameBytes);
        out->SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND,
                       mixRate * kStereoFrameBytes);
        out->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, 32);
        hr = reader->SetCurrentMediaType(
            static_cast<DWORD>(MF_SOURCE_READER_FIRST_AUDIO_STREAM), nullptr,
            out.Get());
      }
    }
    if (FAILED(hr)) {
      fail(hr);
      return;
    }

    // 时长（无法获知时保持 0）
    aonia::FxPlaybackTimeline timeline;
    if (gen == generation.load()) {
      PROPVARIANT var;
      PropVariantInit(&var);
      if (SUCCEEDED(reader->GetPresentationAttribute(
              static_cast<DWORD>(MF_SOURCE_READER_MEDIASOURCE),
              MF_PD_DURATION, &var)) &&
          var.vt == VT_UI8) {
        const double totalMs =
            static_cast<double>(var.uhVal.QuadPart) / 10000.0;
        durationMs.store(totalMs);
        timeline.SetDuration(totalMs);
      }
      PropVariantClear(&var);
    }

    engine.init(mixRate);
    engine.setPreset(pendingPreset.load(),
                     static_cast<float>(pendingIntensity.load()));
    engine.reset();

    // ---- 渲染主循环 ----
    aonia::FxRenderBuffer output(*render.Get(), *format, bufferFrames);
    std::vector<float> input;   // 交织立体声 float，已解码待消费
    input.reserve(static_cast<size_t>(bufferFrames) * 2);
    double cursor = 0.0;        // 消费游标（帧）
    bool eof = false;

    auto doSeek = [&]() {
      const double target = seekMs.load();
      PROPVARIANT pv;
      PropVariantInit(&pv);
      pv.vt = VT_I8;
      pv.hVal.QuadPart =
          static_cast<LONGLONG>(target * 10000.0);  // 100ns 单位
      reader->SetCurrentPosition(GUID_NULL, pv);
      PropVariantClear(&pv);
      input.clear();
      cursor = 0.0;
      eof = false;
      timeline.Seek(target);
      positionMs.store(timeline.position_ms());
      engine.reset();
    };

    double producedRate = 1.0;
    auto produce = [&](float* block, UINT32 want, UINT32& produced) -> HRESULT {
      const double step = aonia::FxPlaybackTimeline::ClampRate(rate.load());
      producedRate = step;

      const bool direct = step == 1.0 && cursor == 0.0;
      // Include a lookahead frame for fractional playback rates.
      const size_t needFrames = direct ? want : (std::max)(
          static_cast<size_t>(cursor + (want - 1) * step) + 2,
          static_cast<size_t>(cursor + want * step));
      while (!eof && input.size() / 2 < needFrames) {
        if (!active()) return E_ABORT;
        DWORD flags = 0;
        ComPtr<IMFSample> sample;
        HRESULT result = reader->ReadSample(
            static_cast<DWORD>(MF_SOURCE_READER_FIRST_AUDIO_STREAM), 0,
            nullptr, &flags, nullptr, &sample);
        if (FAILED(result)) return result;
        if (flags & MF_SOURCE_READERF_ERROR) return E_FAIL;
        if (flags & MF_SOURCE_READERF_ENDOFSTREAM) eof = true;
        if (!sample) continue;

        ComPtr<IMFMediaBuffer> buffer;
        result = sample->ConvertToContiguousBuffer(&buffer);
        if (FAILED(result)) return result;
        BYTE* data = nullptr;
        DWORD length = 0;
        result = buffer->Lock(&data, nullptr, &length);
        if (FAILED(result)) return result;
        if (length % kStereoFrameBytes != 0 || (length && !data)) {
          buffer->Unlock();
          return MF_E_INVALIDMEDIATYPE;
        }
        if (length != 0) {
          const size_t offset = input.size();
          input.resize(offset + length / sizeof(float));
          std::memcpy(input.data() + offset, data, length);
        }
        buffer->Unlock();
      }
      if (!active()) return E_ABORT;

      // 变速重采样（线性插值）
      const size_t inputFrames = input.size() / 2;
      if (direct) {
        produced = static_cast<UINT32>((std::min)(inputFrames, size_t{want}));
        if (produced != 0)
          std::memcpy(block, input.data(), size_t{produced} * kStereoFrameBytes);
      } else {
        for (; produced < want; ++produced) {
          const double pos = cursor + produced * step;
          const size_t i0 = static_cast<size_t>(pos);
          if (i0 >= inputFrames) break;
          const size_t i1 = (std::min)(i0 + 1, inputFrames - 1);
          const double frac = pos - static_cast<double>(i0);
          const float l0 = input[i0 * 2], l1 = input[i1 * 2];
          const float r0 = input[i0 * 2 + 1], r1 = input[i1 * 2 + 1];
          block[produced * 2] = static_cast<float>(l0 + (l1 - l0) * frac);
          block[produced * 2 + 1] = static_cast<float>(r0 + (r1 - r0) * frac);
        }
      }
      cursor += produced * step;
      const size_t consumed = (std::min)(static_cast<size_t>(cursor), inputFrames);
      if (consumed != 0) {
        const size_t remaining = inputFrames - consumed;
        if (remaining != 0) {
          std::memmove(input.data(), input.data() + consumed * 2,
                       remaining * kStereoFrameBytes);
        }
        input.resize(remaining * 2);
        cursor = cursor - static_cast<double>(consumed);
      }

      // 实时音效处理 + 音量
      engine.process(block, static_cast<int>(produced));
      const double gain = volume.load();
      if (gain != 1.0) {
        for (size_t i = 0; i < static_cast<size_t>(produced) * 2; ++i)
          block[i] = static_cast<float>(block[i] * gain);
      }
      return S_OK;
    };

    auto refill = [&](UINT32 padding) {
      UINT32 written = 0;
      producedRate = 1.0;
      const HRESULT result = output.Refill(padding, produce, written);
      if (written != 0 && active()) {
        positionMs.store(timeline.Advance(written, producedRate, mixRate));
      }
      return result;
    };

    // Prime the stream before the device asks for its first packet.
    hr = refill(0);
    if (SUCCEEDED(hr)) hr = active() ? client->Start() : E_ABORT;
    if (FAILED(hr)) {
      fail(hr);
      return;
    }
    ReportOpen(gen, 0, kStatePlaying);

    bool completed = false;
    while (active()) {
      if (resetPending.exchange(false)) engine.reset();
      if (seekPending.exchange(false)) doSeek();
      const DWORD wait = WaitForSingleObject(event, 100);
      if (!active()) break;
      if (wait == WAIT_TIMEOUT) continue;
      if (wait != WAIT_OBJECT_0) break;
      if (state.load() == kStatePaused || seekPending.load()) continue;

      UINT32 padding = 0;
      if (FAILED(client->GetCurrentPadding(&padding))) break;
      if (eof && input.empty()) {
        if (padding == 0) {
          completed = true;
          break;
        }
      } else if (FAILED(refill(padding))) {
        break;
      }
    }

    client->Stop();
    if (active()) state.store(completed ? kStateCompleted : kStateStopped);
    cleanup();
  }
};

}  // namespace

extern "C" {

AEFX_API int aefx_play(const wchar_t* source, int timeoutMs) {
  if (!source || !*source) return -1;
  FxPlayer& p = FxPlayer::Instance();
  const long long gen = p.generation.fetch_add(1) + 1;
  p.stopFlag.store(true);
  p.durationMs.store(0.0);
  p.positionMs.store(0.0);
  {
    std::lock_guard<std::mutex> lock(p.apiMutex);
    p.openDone = false;
    p.openResult = -1;
    p.openGen = -1;
  }
  if (p.worker.joinable()) p.worker.detach();
  std::wstring copy(source);
  p.worker = std::thread([&p, copy, gen] {
    // 全程持有 engineMutex，等待上一个工作线程完全退出后再操作引擎
    std::lock_guard<std::mutex> engineLock(p.engineMutex);
    p.stopFlag.store(false);
    p.Worker(copy, gen);
  });
  std::unique_lock<std::mutex> lock(p.apiMutex);
  p.openCv.wait_for(lock, std::chrono::milliseconds(timeoutMs > 0 ? timeoutMs : 8000),
                    [&] { return p.openDone && p.openGen == gen; });
  if (!p.openDone || p.openGen != gen) return 1;  // 超时，仍在打开
  return p.openResult;
}

AEFX_API void aefx_pause(void) {
  FxPlayer& p = FxPlayer::Instance();
  int expected = kStatePlaying;
  p.state.compare_exchange_strong(expected, kStatePaused);
}

AEFX_API void aefx_resume(void) {
  FxPlayer& p = FxPlayer::Instance();
  int expected = kStatePaused;
  p.state.compare_exchange_strong(expected, kStatePlaying);
}

AEFX_API void aefx_stop(void) {
  FxPlayer& p = FxPlayer::Instance();
  p.stopFlag.store(true);
  p.state.store(kStateStopped);
  p.positionMs.store(0.0);
}

AEFX_API void aefx_seek_ms(double milliseconds) {
  FxPlayer& p = FxPlayer::Instance();
  if (milliseconds < 0) milliseconds = 0;
  p.seekMs.store(milliseconds);
  p.seekPending.store(true);
}

AEFX_API void aefx_set_volume(double value) {
  if (value < 0.0) value = 0.0;
  if (value > 1.0) value = 1.0;
  FxPlayer::Instance().volume.store(value);
}

AEFX_API void aefx_set_rate(double rate) {
  if (rate < 0.25) rate = 0.25;
  if (rate > 4.0) rate = 4.0;
  FxPlayer::Instance().rate.store(rate);
}

AEFX_API int aefx_state(void) {
  return FxPlayer::Instance().state.load();
}

AEFX_API double aefx_position_ms(void) {
  return FxPlayer::Instance().positionMs.load();
}

AEFX_API double aefx_duration_ms(void) {
  return FxPlayer::Instance().durationMs.load();
}

AEFX_API void aefx_set_preset(int preset, double intensity) {
  FxPlayer& p = FxPlayer::Instance();
  if (intensity < 0.0) intensity = 0.0;
  if (intensity > 1.0) intensity = 1.0;
  p.pendingPreset.store(preset);
  p.pendingIntensity.store(intensity);
  p.engine.setPreset(preset, static_cast<float>(intensity));
}

AEFX_API void aefx_reset_fx(void) {
  // 仅置标记，由音频线程在循环头部安全执行 reset
  FxPlayer::Instance().resetPending.store(true);
}

}  // extern "C"
