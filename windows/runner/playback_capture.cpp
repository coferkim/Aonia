#include "playback_capture.h"
#include <mmdeviceapi.h>
#include <mmreg.h>
#include <wincrypt.h>
#include <algorithm>
#include <cmath>
#include <cstring>

using Microsoft::WRL::ComPtr;

namespace {
constexpr unsigned int capture_seconds = 15;
constexpr unsigned int fingerprint_rate = 8000;
constexpr size_t sample_count = capture_seconds * fingerprint_rate;
constexpr size_t early_samples = 8 * fingerprint_rate;
}

HRESULT PlaybackCapture::Start(bool microphone) {
  ComPtr<IMMDeviceEnumerator> devices;
  ComPtr<IMMDevice> device;
  HRESULT status = CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL, IID_PPV_ARGS(&devices));
  if (FAILED(status)) return status;
  if (microphone) {
    status = devices->GetDefaultAudioEndpoint(eCapture, eConsole, &device);
    if (FAILED(status)) status = devices->GetDefaultAudioEndpoint(eCapture, eMultimedia, &device);
  } else {
    status = devices->GetDefaultAudioEndpoint(eRender, eMultimedia, &device);
  }
  if (FAILED(status)) return status;
  status = device->Activate(__uuidof(IAudioClient), CLSCTX_ALL, nullptr, reinterpret_cast<void**>(client_.GetAddressOf()));
  if (FAILED(status)) return status;
  WAVEFORMATEX* mix = nullptr;
  status = client_->GetMixFormat(&mix);
  if (FAILED(status)) return status;
  format_ = *mix;
  DWORD tag = mix->wFormatTag;
  if (tag == WAVE_FORMAT_EXTENSIBLE && mix->cbSize >= sizeof(WAVEFORMATEXTENSIBLE) - sizeof(WAVEFORMATEX))
    tag = reinterpret_cast<WAVEFORMATEXTENSIBLE*>(mix)->SubFormat.Data1;
  floating_ = tag == WAVE_FORMAT_IEEE_FLOAT;
  const int bits = mix->wBitsPerSample;
  const bool supported = mix->nSamplesPerSec >= 8000 && mix->nChannels && mix->nBlockAlign >= (bits / 8) * mix->nChannels &&
      ((floating_ && bits == 32) || (tag == WAVE_FORMAT_PCM && (bits == 16 || bits == 24 || bits == 32)));
  const DWORD stream_flags = microphone ? 0 : AUDCLNT_STREAMFLAGS_LOOPBACK;
  status = supported ? client_->Initialize(AUDCLNT_SHAREMODE_SHARED, stream_flags, 1000000, 0, mix, nullptr) : AUDCLNT_E_UNSUPPORTED_FORMAT;
  CoTaskMemFree(mix);
  if (FAILED(status)) return status;
  status = client_->GetService(IID_PPV_ARGS(&input_));
  if (FAILED(status)) return status;
  pcm_.reserve(sample_count);
  deadline_ = GetTickCount64() + (capture_seconds + 5) * 1000;
  return client_->Start();
}

double PlaybackCapture::Sample(const BYTE* data) const {
  if (floating_) { float sample; memcpy(&sample, data, sizeof(sample)); return std::isfinite(sample) ? sample : 0; }
  if (format_.wBitsPerSample == 16) { int16_t sample; memcpy(&sample, data, sizeof(sample)); return sample / 32768.0; }
  if (format_.wBitsPerSample == 24) {
    const int sample = data[0] + (data[1] << 8) + (static_cast<int8_t>(data[2]) * 65536);
    return sample / 8388608.0;
  }
  int32_t sample; memcpy(&sample, data, sizeof(sample)); return sample / 2147483648.0;
}

HRESULT PlaybackCapture::Poll(std::wstring* encoded, bool* finished) {
  if (GetTickCount64() >= deadline_) return HRESULT_FROM_WIN32(ERROR_TIMEOUT);
  const size_t checkpoint = early_sent_ ? sample_count : early_samples;
  while (pcm_.size() < checkpoint) {
    BYTE* data = nullptr; UINT32 frames = 0; DWORD flags = 0;
    const HRESULT read = input_->GetBuffer(&data, &frames, &flags, nullptr, nullptr);
    if (read == AUDCLNT_S_BUFFER_EMPTY) return S_FALSE;
    if (FAILED(read)) return read;
    for (UINT32 frame = 0; frame < frames && pcm_.size() < sample_count; ++frame) {
      double mono = 0;
      if (data && !(flags & AUDCLNT_BUFFERFLAGS_SILENT)) {
        const BYTE* start = data + frame * format_.nBlockAlign;
        for (WORD channel = 0; channel < format_.nChannels; ++channel) mono += Sample(start + channel * (format_.wBitsPerSample / 8));
      }
      sum_ += mono / format_.nChannels;
      ++frames_; phase_ += fingerprint_rate;
      if (phase_ >= format_.nSamplesPerSec) {
        pcm_.push_back(static_cast<int16_t>(std::lround(std::clamp(sum_ / frames_, -1.0, 1.0) * 32767)));
        phase_ -= format_.nSamplesPerSec; frames_ = 0; sum_ = 0;
      }
    }
    const HRESULT release = input_->ReleaseBuffer(frames);
    if (FAILED(release)) return release;
    if (!frames) return S_FALSE;
  }
  *finished = checkpoint == sample_count;
  early_sent_ = true;
  DWORD length = 0;
  const auto* bytes = reinterpret_cast<const BYTE*>(pcm_.data());
  constexpr DWORD flags = CRYPT_STRING_BASE64 | CRYPT_STRING_NOCRLF;
  const DWORD byte_count = static_cast<DWORD>(checkpoint * sizeof(int16_t));
  if (!CryptBinaryToStringW(bytes, byte_count, flags, nullptr, &length)) return E_FAIL;
  encoded->resize(length);
  if (!CryptBinaryToStringW(bytes, byte_count, flags, encoded->data(), &length)) return E_FAIL;
  encoded->resize(length);
  return S_OK;
}

PlaybackCapture::~PlaybackCapture() { if (client_) client_->Stop(); }
