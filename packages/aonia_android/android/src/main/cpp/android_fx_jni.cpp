#include <jni.h>

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <vector>

#include "00_Common_公共DSP组件/audio_engine.hpp"

namespace {

constexpr int kEncPcm16 = 0;
constexpr int kEncFloat = 1;
constexpr int kEncPcm24 = 2;
constexpr int kEncPcm32 = 3;

struct AoniaFxHandle {
  portable_fx::AudioFxEngine engine;
  std::vector<float> scratch;
  std::atomic<int> preset{0};
  std::atomic<float> intensity{1.0f};
  double sampleRate{48000.0};
};

inline int16_t ClampToPcm16(float value) {
  if (!std::isfinite(value)) return 0;
  const float scaled = value * 32767.0f;
  if (scaled >= 32767.0f) return 32767;
  if (scaled <= -32768.0f) return -32768;
  return static_cast<int16_t>(std::lrintf(scaled));
}

inline float ReadSample(const uint8_t* ptr, int encoding) {
  switch (encoding) {
    case kEncPcm16: {
      int16_t v = 0;
      std::memcpy(&v, ptr, sizeof(v));
      return static_cast<float>(v) * (1.0f / 32768.0f);
    }
    case kEncFloat: {
      float v = 0.0f;
      std::memcpy(&v, ptr, sizeof(v));
      return std::isfinite(v) ? v : 0.0f;
    }
    case kEncPcm24: {
      const int32_t raw = (static_cast<int32_t>(ptr[0])) |
                          (static_cast<int32_t>(ptr[1]) << 8) |
                          (static_cast<int32_t>(static_cast<int8_t>(ptr[2])) << 16);
      return static_cast<float>(raw) * (1.0f / 8388608.0f);
    }
    case kEncPcm32: {
      int32_t v = 0;
      std::memcpy(&v, ptr, sizeof(v));
      return static_cast<float>(static_cast<double>(v) * (1.0 / 2147483648.0));
    }
    default:
      return 0.0f;
  }
}

inline int BytesPerSample(int encoding) {
  switch (encoding) {
    case kEncPcm16: return 2;
    case kEncFloat: return 4;
    case kEncPcm24: return 3;
    case kEncPcm32: return 4;
    default: return 0;
  }
}

}  // namespace

extern "C" {

JNIEXPORT jlong JNICALL
Java_com_aonia_platform_PortableFxAudioProcessor_nativeCreate(JNIEnv*, jobject) {
  auto* handle = new AoniaFxHandle();
  handle->scratch.reserve(4096 * 2);
  handle->engine.init(48000.0);
  return reinterpret_cast<jlong>(handle);
}

JNIEXPORT void JNICALL
Java_com_aonia_platform_PortableFxAudioProcessor_nativeDestroy(
    JNIEnv*, jobject, jlong ptr) {
  auto* handle = reinterpret_cast<AoniaFxHandle*>(ptr);
  delete handle;
}

JNIEXPORT void JNICALL
Java_com_aonia_platform_PortableFxAudioProcessor_nativeInit(
    JNIEnv*, jobject, jlong ptr, jdouble sampleRate) {
  auto* handle = reinterpret_cast<AoniaFxHandle*>(ptr);
  if (!handle) return;
  const double rate = sampleRate >= 8000.0 ? sampleRate : 48000.0;
  handle->sampleRate = rate;
  handle->engine.init(rate);
  // AudioFxEngine::init() resets pendingPreset_ to bypass; re-apply active FX.
  handle->engine.setPreset(
      handle->preset.load(std::memory_order_relaxed),
      handle->intensity.load(std::memory_order_relaxed));
}

JNIEXPORT void JNICALL
Java_com_aonia_platform_PortableFxAudioProcessor_nativeSetPreset(
    JNIEnv*, jobject, jlong ptr, jint preset, jfloat intensity) {
  auto* handle = reinterpret_cast<AoniaFxHandle*>(ptr);
  if (!handle) return;
  const int safePreset =
      (preset >= 0 && preset < portable_fx::AudioFxEngine::kPresetCount)
          ? preset
          : portable_fx::AudioFxEngine::kPresetBypass;
  const float safeIntensity = std::clamp(intensity, 0.0f, 1.0f);
  handle->preset.store(safePreset, std::memory_order_relaxed);
  handle->intensity.store(safeIntensity, std::memory_order_relaxed);
  handle->engine.setPreset(safePreset, safeIntensity);
}

JNIEXPORT void JNICALL
Java_com_aonia_platform_PortableFxAudioProcessor_nativeReset(
    JNIEnv*, jobject, jlong ptr) {
  auto* handle = reinterpret_cast<AoniaFxHandle*>(ptr);
  if (!handle) return;
  handle->engine.reset();
}

JNIEXPORT void JNICALL
Java_com_aonia_platform_PortableFxAudioProcessor_nativeProcessDirect(
    JNIEnv* env, jobject, jlong ptr,
    jobject inputBuffer, jint inputOffsetBytes,
    jobject outputBuffer, jint outputOffsetBytes,
    jint numFrames, jint channels, jint encoding) {
  auto* handle = reinterpret_cast<AoniaFxHandle*>(ptr);
  if (!handle || numFrames <= 0 || (channels != 1 && channels != 2)) return;
  const int sampleBytes = BytesPerSample(encoding);
  if (sampleBytes <= 0) return;

  const auto* inBase =
      static_cast<const uint8_t*>(env->GetDirectBufferAddress(inputBuffer));
  auto* outBase =
      static_cast<uint8_t*>(env->GetDirectBufferAddress(outputBuffer));
  if (!inBase || !outBase) return;

  const uint8_t* src = inBase + inputOffsetBytes;
  auto* dst = reinterpret_cast<int16_t*>(outBase + outputOffsetBytes);

  const size_t totalSamples = static_cast<size_t>(numFrames) * 2;
  if (handle->scratch.size() < totalSamples) {
    handle->scratch.resize(totalSamples);
  }
  float* stereo = handle->scratch.data();

  const int frameBytes = sampleBytes * channels;
  if (channels == 2 && encoding == kEncPcm16) {
    const auto* pcm = reinterpret_cast<const int16_t*>(src);
    constexpr float kInv = 1.0f / 32768.0f;
    for (size_t i = 0; i < totalSamples; ++i) {
      stereo[i] = static_cast<float>(pcm[i]) * kInv;
    }
  } else if (channels == 2 && encoding == kEncFloat) {
    std::memcpy(stereo, src, totalSamples * sizeof(float));
  } else if (channels == 1) {
    for (int f = 0; f < numFrames; ++f) {
      const float s = ReadSample(src + static_cast<size_t>(f) * frameBytes, encoding);
      stereo[static_cast<size_t>(f) * 2 + 0] = s;
      stereo[static_cast<size_t>(f) * 2 + 1] = s;
    }
  } else {
    for (int f = 0; f < numFrames; ++f) {
      const uint8_t* framePtr = src + static_cast<size_t>(f) * frameBytes;
      stereo[static_cast<size_t>(f) * 2 + 0] = ReadSample(framePtr, encoding);
      stereo[static_cast<size_t>(f) * 2 + 1] = ReadSample(framePtr + sampleBytes, encoding);
    }
  }

  handle->engine.process(stereo, numFrames);

  for (size_t i = 0; i < totalSamples; ++i) {
    dst[i] = ClampToPcm16(stereo[i]);
  }
}

}  // extern "C"
