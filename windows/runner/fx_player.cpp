// =============================================================================
// fx_player.cpp —— Windows 实时音效播放引擎实现
// MediaFoundation 解码 → portable_audio_fx DSP → WASAPI 共享模式输出。
// 单实例全局播放器（应用同一时刻只播放一首曲目）。
// =============================================================================
#include "fx_player.h"

#include <windows.h>
#include <mmdeviceapi.h>
#include <audioclient.h>
#include <ks.h>
#include <ksmedia.h>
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

#include "portable_audio_fx/00_Common_公共DSP组件/audio_engine.hpp"

using Microsoft::WRL::ComPtr;

namespace {

constexpr int kStateStopped = 0;
constexpr int kStatePlaying = 1;
constexpr int kStatePaused = 2;
constexpr int kStateCompleted = 3;
constexpr UINT32 kMaxBlockFrames = 1024;

bool IsFloatFormat(const WAVEFORMATEX* f) {
  if (f->wFormatTag == WAVE_FORMAT_IEEE_FLOAT) return true;
  if (f->wFormatTag == WAVE_FORMAT_EXTENSIBLE) {
    const auto* ext = reinterpret_cast<const WAVEFORMATEXTENSIBLE*>(f);
    return IsEqualGUID(ext->SubFormat, KSDATAFORMAT_SUBTYPE_IEEE_FLOAT);
  }
  return false;
}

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
    static FxPlayer instance;
    return instance;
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
    const bool comInit =
        SUCCEEDED(CoInitializeEx(nullptr, COINIT_MULTITHREADED));
    static std::once_flag mfOnce;
    std::call_once(mfOnce, [] { MFStartup(MF_VERSION); });

    ComPtr<IMFSourceReader> reader;
    ComPtr<IAudioClient> client;
    ComPtr<IAudioRenderClient> render;
    HANDLE event = nullptr;
    WAVEFORMATEX* mix = nullptr;
    UINT32 bufferFrames = 0;
    double mixRate = 48000.0;
    UINT32 mixChannels = 2;
    bool mixFloat = true;

    auto fail = [&](int code) {
      if (mix) CoTaskMemFree(mix);
      if (event) CloseHandle(event);
      ReportOpen(gen, code, kStateStopped);
      if (comInit) CoUninitialize();
      return;
    };

    // ---- WASAPI 输出设备 ----
    {
      ComPtr<IMMDeviceEnumerator> enumerator;
      ComPtr<IMMDevice> device;
      HRESULT hr = CoCreateInstance(
          __uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
          IID_PPV_ARGS(&enumerator));
      if (SUCCEEDED(hr))
        hr = enumerator->GetDefaultAudioEndpoint(eRender, eConsole, &device);
      if (SUCCEEDED(hr))
        hr = device->Activate(__uuidof(IAudioClient), CLSCTX_ALL, nullptr,
                              reinterpret_cast<void**>(client.GetAddressOf()));
      if (SUCCEEDED(hr)) hr = client->GetMixFormat(&mix);
      if (SUCCEEDED(hr)) {
        mixRate = static_cast<double>(mix->nSamplesPerSec);
        mixChannels = mix->nChannels;
        mixFloat = IsFloatFormat(mix);
        hr = client->Initialize(AUDCLNT_SHAREMODE_SHARED,
                                AUDCLNT_STREAMFLAGS_EVENTCALLBACK, 0, 0, mix,
                                nullptr);
      }
      if (SUCCEEDED(hr)) hr = client->GetService(IID_PPV_ARGS(&render));
      if (SUCCEEDED(hr)) hr = client->GetBufferSize(&bufferFrames);
      if (SUCCEEDED(hr)) {
        event = CreateEventW(nullptr, FALSE, FALSE, nullptr);
        if (!event) hr = E_OUTOFMEMORY;
      }
      if (SUCCEEDED(hr)) hr = client->SetEventHandle(event);
      if (FAILED(hr)) {
        fail(static_cast<int>(hr));
        return;
      }
    }

    // ---- MediaFoundation 解码源 ----
    {
      HRESULT hr =
          MFCreateSourceReaderFromURL(source.c_str(), nullptr, &reader);
      if (FAILED(hr)) {
        fail(static_cast<int>(hr));
        return;
      }
      ComPtr<IMFMediaType> out;
      hr = MFCreateMediaType(&out);
      if (SUCCEEDED(hr)) {
        out->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio);
        out->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_Float);
        out->SetUINT32(MF_MT_AUDIO_NUM_CHANNELS, 2);
        out->SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND,
                       static_cast<UINT32>(mixRate));
        out->SetUINT32(MF_MT_AUDIO_BLOCK_ALIGNMENT, 8);
        out->SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND,
                       static_cast<UINT32>(mixRate) * 8);
        out->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, 32);
        hr = reader->SetCurrentMediaType(
            static_cast<DWORD>(MF_SOURCE_READER_FIRST_AUDIO_STREAM), nullptr,
            out.Get());
      }
      if (FAILED(hr)) {
        fail(static_cast<int>(hr));
        return;
      }

      // 时长（无法获知时保持 0）
      if (gen == generation.load()) {
        PROPVARIANT var;
        PropVariantInit(&var);
        if (SUCCEEDED(reader->GetPresentationAttribute(
                static_cast<DWORD>(MF_SOURCE_READER_MEDIASOURCE),
                MF_PD_DURATION, &var)) &&
            var.vt == VT_UI8) {
          durationMs.store(static_cast<double>(var.uhVal.QuadPart) / 10000.0);
        }
        PropVariantClear(&var);
      }
    }

    engine.init(mixRate);
    engine.setPreset(pendingPreset.load(),
                     static_cast<float>(pendingIntensity.load()));
    engine.reset();

    if (FAILED(client->Start())) {
      fail(-100);
      return;
    }
    positionMs.store(0.0);
    ReportOpen(gen, 0, kStatePlaying);

    // ---- 渲染主循环 ----
    std::vector<float> input;   // 交织立体声 float，已解码待消费
    size_t inputFrames = 0;     // input 中的帧数
    double cursor = 0.0;        // 消费游标（帧）
    bool eof = false;
    std::vector<float> block;

    auto compact = [&]() {
      const size_t cut = static_cast<size_t>(std::floor(cursor));
      if (cut == 0) return;
      if (cut >= inputFrames) {
        input.clear();
        inputFrames = 0;
        cursor = 0.0;
        return;
      }
      std::memmove(input.data(), input.data() + cut * 2,
                   (inputFrames - cut) * 2 * sizeof(float));
      inputFrames -= cut;
      input.resize(inputFrames * 2);
      cursor -= static_cast<double>(cut);
    };

    auto doSeek = [&]() {
      PROPVARIANT pv;
      PropVariantInit(&pv);
      pv.vt = VT_I8;
      pv.hVal.QuadPart =
          static_cast<LONGLONG>(seekMs.load() * 10000.0);  // 100ns 单位
      reader->SetCurrentPosition(GUID_NULL, pv);
      PropVariantClear(&pv);
      input.clear();
      inputFrames = 0;
      cursor = 0.0;
      eof = false;
      positionMs.store(seekMs.load());
      engine.reset();
    };

    while (!stopFlag.load()) {
      if (gen != generation.load()) break;
      if (resetPending.exchange(false)) engine.reset();
      if (seekPending.exchange(false)) doSeek();
      const DWORD wait = WaitForSingleObject(event, 100);
      if (stopFlag.load()) break;
      if (state.load() == kStatePaused) continue;
      if (wait == WAIT_TIMEOUT) continue;

      UINT32 padding = 0;
      if (FAILED(client->GetCurrentPadding(&padding))) break;
      const UINT32 capacity = bufferFrames > padding ? bufferFrames - padding : 0;
      if (capacity == 0) continue;
      const UINT32 want = (std::min)(capacity, kMaxBlockFrames);
      double step = rate.load();
      if (!(step >= 0.25)) step = 1.0;
      if (step > 4.0) step = 4.0;

      // 预取解码数据
      const size_t needFrames =
          static_cast<size_t>(static_cast<double>(want) * step) + 8;
      while (!eof && inputFrames - static_cast<size_t>(cursor) < needFrames) {
        DWORD flags = 0;
        ComPtr<IMFSample> sample;
        const HRESULT hr = reader->ReadSample(
            static_cast<DWORD>(MF_SOURCE_READER_FIRST_AUDIO_STREAM), 0,
            nullptr, &flags, nullptr, &sample);
        if (FAILED(hr)) {
          eof = true;
          break;
        }
        if (flags & MF_SOURCE_READERF_ENDOFSTREAM) eof = true;
        ComPtr<IMFMediaBuffer> buffer;
        if (sample && SUCCEEDED(sample->ConvertToContiguousBuffer(&buffer)) &&
            buffer) {
          BYTE* data = nullptr;
          DWORD length = 0;
          if (SUCCEEDED(buffer->Lock(&data, nullptr, &length)) && data) {
            const size_t frames = length / 8;  // float32 立体声
            const float* src = reinterpret_cast<const float*>(data);
            input.insert(input.end(), src, src + frames * 2);
            inputFrames += frames;
            buffer->Unlock();
          }
        }
      }

      // 变速重采样（线性插值）
      block.assign(static_cast<size_t>(want) * 2, 0.0f);
      UINT32 produced = 0;
      bool drained = false;
      for (UINT32 i = 0; i < want; ++i) {
        const double pos = cursor + static_cast<double>(i) * step;
        const size_t i0 = static_cast<size_t>(pos);
        if (i0 + 1 >= inputFrames) {
          if (eof) {
            produced = i + 1;  // 尾部补零
            drained = true;
            break;
          }
          produced = i;
          break;
        }
        const double frac = pos - static_cast<double>(i0);
        const float l0 = input[i0 * 2], l1 = input[i0 * 2 + 2];
        const float r0 = input[i0 * 2 + 1], r1 = input[i0 * 2 + 3];
        block[i * 2] = static_cast<float>(l0 + (l1 - l0) * frac);
        block[i * 2 + 1] = static_cast<float>(r0 + (r1 - r0) * frac);
        produced = i + 1;
      }
      cursor += static_cast<double>(produced) * step;
      compact();

      if (produced == 0) {
        if (eof && inputFrames == 0) {
          state.store(kStateCompleted);
          break;
        }
        continue;
      }

      // 实时音效处理 + 音量
      engine.process(block.data(), static_cast<int>(produced));
      const double gain = volume.load();
      if (gain != 1.0) {
        for (float& sample : block)
          sample = static_cast<float>(static_cast<double>(sample) * gain);
      }

      // 写入输出缓冲（声道扩展 / 位深转换）
      BYTE* data = nullptr;
      if (FAILED(render->GetBuffer(produced, &data))) break;
      if (mixFloat) {
        float* dst = reinterpret_cast<float*>(data);
        if (mixChannels == 2) {
          std::memcpy(dst, block.data(),
                      static_cast<size_t>(produced) * 2 * sizeof(float));
        } else {
          for (UINT32 f = 0; f < produced; ++f) {
            const float l = block[f * 2], r = block[f * 2 + 1];
            dst[f * mixChannels + 0] = l;
            dst[f * mixChannels + 1] = r;
            for (UINT32 ch = 2; ch < mixChannels; ++ch)
              dst[f * mixChannels + ch] = (l + r) * 0.5f;
          }
        }
      } else {
        INT16* dst = reinterpret_cast<INT16*>(data);
        auto clamp16 = [](float v) -> INT16 {
          const float s = v * 32767.0f;
          if (s > 32767.0f) return 32767;
          if (s < -32768.0f) return -32768;
          return static_cast<INT16>(s);
        };
        for (UINT32 f = 0; f < produced; ++f) {
          const INT16 l = clamp16(block[f * 2]);
          const INT16 r = clamp16(block[f * 2 + 1]);
          dst[f * mixChannels + 0] = l;
          dst[f * mixChannels + 1] = r;
          for (UINT32 ch = 2; ch < mixChannels; ++ch)
            dst[f * mixChannels + ch] = static_cast<INT16>(
                (static_cast<int>(l) + static_cast<int>(r)) / 2);
        }
      }
      render->ReleaseBuffer(produced, 0);
      if (gen == generation.load())
        positionMs.store(positionMs.load() +
                         static_cast<double>(produced) / mixRate * 1000.0);

      if (drained && eof) {
        state.store(kStateCompleted);
        break;
      }
    }

    if (gen == generation.load() && state.load() != kStateCompleted)
      state.store(kStateStopped);
    client->Stop();
    if (mix) CoTaskMemFree(mix);
    if (event) CloseHandle(event);
    if (comInit) CoUninitialize();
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
