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
  std::atomic<double> volume{1.0};
  std::atomic<double> rate{1.0};
  std::atomic<double> positionMs{0.0};
  std::atomic<double> durationMs{0.0};
  std::atomic<bool> seekPending{false};
  std::atomic<double> seekMs{0.0};

  std::atomic<int> pendingPreset{0};
  std::atomic<double> pendingIntensity{1.0};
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
    std::thread decoder;
    aonia::FxPcmRingBuffer* decoderQueue = nullptr;

    auto active = [&] {
      return !stopFlag.load() && gen == generation.load();
    };
    auto cleanup = [&] {
      if (decoderQueue) decoderQueue->WakeAll();
      if (decoder.joinable()) decoder.join();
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

    portable_fx::AudioFxEngine engine;
    engine.init(mixRate);
    int appliedPreset = pendingPreset.load();
    double appliedIntensity = pendingIntensity.load();
    engine.setPreset(appliedPreset, static_cast<float>(appliedIntensity));
    engine.reset();

    // Keep blocking Media Foundation reads away from the WASAPI event loop.
    // The bounded queue holds at most two seconds of decoded stereo PCM.
    aonia::FxPcmRingBuffer pcm(
        (std::max)(static_cast<size_t>(mixRate) * 2,
                   static_cast<size_t>(bufferFrames) * 4));
    decoderQueue = &pcm;
    std::atomic<bool> decoderDone{false};
    std::atomic<bool> decoderEof{false};
    std::atomic<HRESULT> decoderResult{S_OK};
    std::atomic<LONGLONG> decoderTarget{0};
    ComPtr<IMFSourceReader> decodeReader = reader;
    decoder = std::thread([&, decodeReader]() mutable {
      const HRESULT comResult = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
      if (FAILED(comResult)) {
        decoderResult.store(comResult);
        decoderDone.store(true);
        pcm.WakeAll();
        return;
      }

      size_t observedSeek = 0;
      aonia::FxSeekPreroll preroll;
      auto finishAtEnd = [&] {
        decoderEof.store(true);
        decoderDone.store(true);
        pcm.WakeAll();
        while (active() && pcm.epoch() == observedSeek) {
          std::this_thread::sleep_for(std::chrono::milliseconds(50));
        }
        if (!active()) return false;
        decoderDone.store(false);
        decoderEof.store(false);
        return true;
      };
      while (active()) {
        const size_t requestedSeek = pcm.epoch();
        if (requestedSeek != observedSeek) {
          PROPVARIANT position;
          PropVariantInit(&position);
          position.vt = VT_I8;
          position.hVal.QuadPart = decoderTarget.load();
          preroll.Begin(position.hVal.QuadPart);
          const HRESULT seekResult =
              decodeReader->SetCurrentPosition(GUID_NULL, position);
          PropVariantClear(&position);
          if (FAILED(seekResult)) {
            decoderResult.store(seekResult);
            break;
          }
          observedSeek = requestedSeek;
          decoderEof.store(false);
        }

        LONGLONG timestamp = 0;
        DWORD flags = 0;
        ComPtr<IMFSample> sample;
        const HRESULT result = decodeReader->ReadSample(
            static_cast<DWORD>(MF_SOURCE_READER_FIRST_AUDIO_STREAM), 0,
            nullptr, &flags, &timestamp, &sample);
        if (!active()) break;
        if (pcm.epoch() != observedSeek) continue;
        if (FAILED(result)) {
          decoderResult.store(result);
          break;
        }
        if (flags & MF_SOURCE_READERF_ERROR) {
          decoderResult.store(E_FAIL);
          break;
        }
        const bool endAfterSample =
            (flags & MF_SOURCE_READERF_ENDOFSTREAM) != 0;
        if (endAfterSample && !sample) {
          if (!finishAtEnd()) break;
          continue;
        }
        if (!sample) continue;

        ComPtr<IMFMediaBuffer> buffer;
        HRESULT bufferResult = sample->ConvertToContiguousBuffer(&buffer);
        if (FAILED(bufferResult)) {
          decoderResult.store(bufferResult);
          break;
        }
        BYTE* data = nullptr;
        DWORD length = 0;
        bufferResult = buffer->Lock(&data, nullptr, &length);
        if (FAILED(bufferResult)) {
          decoderResult.store(bufferResult);
          break;
        }
        if (length % kStereoFrameBytes != 0 || (length && !data)) {
          buffer->Unlock();
          decoderResult.store(MF_E_INVALIDMEDIATYPE);
          break;
        }
        std::vector<float> decoded(length / sizeof(float));
        if (length != 0) std::memcpy(decoded.data(), data, length);
        buffer->Unlock();

        const size_t decodedFrames = decoded.size() / 2;
        size_t offset = preroll.Trim(timestamp, decodedFrames, mixRate);
        while (offset < decodedFrames && active() &&
               pcm.epoch() == observedSeek) {
          const size_t frames = (std::min)(
              decodedFrames - offset, pcm.capacity_frames());
          if (!pcm.Push(decoded.data() + offset * 2, frames, observedSeek, active)) {
            break;
          }
          offset += frames;
        }
        if (endAfterSample && !finishAtEnd()) break;
      }
      decoderDone.store(true);
      pcm.WakeAll();
      CoUninitialize();
    });

    // Let the decoder build a short lead before playback starts. A slow source
    // may still open successfully with an empty queue and resume when data lands.
    const size_t startupFrames = (std::min)(
        pcm.capacity_frames(),
        (std::max)(static_cast<size_t>(bufferFrames),
                   static_cast<size_t>(mixRate / 2)));
    pcm.WaitForFrames(startupFrames,
                      [&] { return !active() || decoderDone.load(); },
                      std::chrono::milliseconds(750));
    if (!active() ||
        (pcm.AvailableFrames() == 0 && decoderDone.load() &&
         FAILED(decoderResult.load()))) {
      const HRESULT error = FAILED(decoderResult.load())
                                ? decoderResult.load()
                                : HRESULT_FROM_WIN32(WAIT_TIMEOUT);
      fail(error);
      return;
    }

    // ---- Render thread state. The source reader is owned by decoder above. ----
    aonia::FxRenderBuffer output(*render.Get(), *format, bufferFrames);
    std::vector<float> input;   // 交织立体声 float，已解码待消费
    input.reserve(static_cast<size_t>(bufferFrames) * 2);
    double cursor = 0.0;        // 消费游标（帧）

    auto doSeek = [&]() {
      const double target = seekMs.load();
      decoderTarget.store(static_cast<LONGLONG>(target * 10000.0));
      input.clear();
      cursor = 0.0;
      decoderDone.store(false);
      decoderEof.store(false);
      decoderResult.store(S_OK);
      pcm.Reset();  // Publish the seek and invalidate old packets together.
      timeline.Seek(target);
      positionMs.store(timeline.position_ms());
      engine.reset();
    };

    auto requiredInputFrames = [&](UINT32 want) {
      const double step = aonia::FxPlaybackTimeline::ClampRate(rate.load());
      if (step == 1.0 && cursor == 0.0) return static_cast<size_t>(want);
      return (std::max)(
          static_cast<size_t>(cursor + (want - 1) * step) + 2,
          static_cast<size_t>(cursor + want * step));
    };
    auto readyFor = [&](UINT32 want) {
      const size_t buffered = input.size() / 2;
      const size_t required = requiredInputFrames(want);
      return buffered >= required ||
             pcm.AvailableFrames() >= required - buffered ||
             decoderDone.load();
    };

    double producedRate = 1.0;
    auto produce = [&](float* block, UINT32 want, UINT32& produced) -> HRESULT {
      const double step = aonia::FxPlaybackTimeline::ClampRate(rate.load());
      producedRate = step;

      const bool direct = step == 1.0 && cursor == 0.0;
      const size_t needFrames = requiredInputFrames(want);
      while (input.size() / 2 < needFrames) {
        const size_t missing = needFrames - input.size() / 2;
        const size_t take = (std::min)(missing, pcm.AvailableFrames());
        if (take == 0) break;
        const size_t offset = input.size();
        input.resize(offset + take * 2);
        const size_t copied = pcm.Pop(input.data() + offset, take);
        input.resize(offset + copied * 2);
        if (copied == 0) break;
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
        timeline.Submit(written, producedRate);
      }
      return result;
    };

    auto readPadding = [&](UINT32& padding) {
      if (FAILED(client->GetCurrentPadding(&padding)) || !active()) return false;
      positionMs.store(timeline.ObservePadding(padding, mixRate));
      return true;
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
    bool clientStarted = true;
    while (active()) {
      if (resetPending.exchange(false)) engine.reset();
      const bool seeking = seekPending.exchange(false);
      if (clientStarted && (seeking || state.load() == kStatePaused)) {
        if (FAILED(client->Stop())) break;
        clientStarted = false;
      }
      if (seeking) {
        if (FAILED(client->Reset())) break;
        doSeek();
      }

      const int nextPreset = pendingPreset.load();
      const double nextIntensity = pendingIntensity.load();
      if (nextPreset != appliedPreset || nextIntensity != appliedIntensity) {
        appliedPreset = nextPreset;
        appliedIntensity = nextIntensity;
        engine.setPreset(appliedPreset, static_cast<float>(appliedIntensity));
      }
      if (decoderDone.load() && FAILED(decoderResult.load())) break;

      if (!clientStarted) {
        if (state.load() == kStatePaused) {
          std::this_thread::sleep_for(std::chrono::milliseconds(50));
          continue;
        }
        UINT32 padding = 0;
        if (!readPadding(padding)) break;
        if (decoderDone.load() && input.empty() &&
            pcm.AvailableFrames() == 0 && padding == 0) {
          completed = decoderEof.load();
          break;
        }
        if (padding < bufferFrames && !readyFor(bufferFrames - padding)) {
          const size_t required = requiredInputFrames(bufferFrames - padding);
          const size_t buffered = input.size() / 2;
          const size_t missing = required > buffered ? required - buffered : 0;
          if (missing != 0) {
            pcm.WaitForFrames(
                (std::min)(missing, pcm.capacity_frames()),
                [&] { return !active() || decoderDone.load() ||
                             state.load() == kStatePaused; },
                std::chrono::milliseconds(100));
          }
          continue;
        }
        if (padding < bufferFrames && FAILED(refill(padding))) break;
        if (FAILED(client->Start())) break;
        clientStarted = true;
        continue;
      }

      const DWORD wait = WaitForSingleObject(event, 100);
      if (!active()) break;
      if (wait == WAIT_TIMEOUT) continue;
      if (wait != WAIT_OBJECT_0) break;
      if (state.load() == kStatePaused || seekPending.load()) continue;

      UINT32 padding = 0;
      if (!readPadding(padding)) break;
      if (decoderDone.load() && input.empty() && pcm.AvailableFrames() == 0) {
        if (padding == 0) {
          completed = decoderEof.load();
          break;
        }
        continue;
      }
      if (padding < bufferFrames && !readyFor(bufferFrames - padding)) {
        if (FAILED(client->Stop())) break;
        clientStarted = false;
        continue;
      }
      if (FAILED(refill(padding))) {
        break;
      }
    }

    if (clientStarted) client->Stop();
    if (active()) {
      state.store(completed ? kStateCompleted : kStateStopped);
      stopFlag.store(true);
    }
    cleanup();
  }
};

}  // namespace

extern "C" {

AEFX_API int aefx_play(const wchar_t* source, int timeoutMs) {
  if (!source || !*source) return -1;
  FxPlayer& p = FxPlayer::Instance();
  const long long gen = p.generation.fetch_add(1) + 1;
  p.stopFlag.store(false);
  p.seekPending.store(false);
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
  p.state.store(kStatePlaying);
  p.worker = std::thread([&p, copy, gen] {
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
}

AEFX_API void aefx_reset_fx(void) {
  // 仅置标记，由音频线程在循环头部安全执行 reset
  FxPlayer::Instance().resetPending.store(true);
}

}  // extern "C"
