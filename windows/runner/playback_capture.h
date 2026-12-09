#pragma once

#include <audioclient.h>
#include <wrl/client.h>
#include <cstdint>
#include <string>
#include <vector>

class PlaybackCapture {
 public:
  HRESULT Start(bool microphone = false);
  HRESULT Poll(std::wstring* encoded, bool* finished);
  ~PlaybackCapture();
 private:
  Microsoft::WRL::ComPtr<IAudioClient> client_;
  Microsoft::WRL::ComPtr<IAudioCaptureClient> input_;
  WAVEFORMATEX format_{};
  bool floating_ = false;
  bool early_sent_ = false;
  ULONGLONG deadline_ = 0;
  unsigned int phase_ = 0, frames_ = 0;
  double sum_ = 0;
  std::vector<int16_t> pcm_;
  double Sample(const BYTE* data) const;
};
