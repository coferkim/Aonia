#pragma once

#include <windows.h>
#include <audioclient.h>
#include <mmreg.h>
#include <ks.h>
#include <ksmedia.h>

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <deque>
#include <condition_variable>
#include <chrono>
#include <mutex>
#include <optional>
#include <vector>

namespace aonia {

// WASAPI expects the interleaved layout of the negotiated mix format, not
// necessarily float32 or the bit depth shown in Windows Sound settings.
class FxOutputFormat {
 public:
  static std::optional<FxOutputFormat> FromWave(const WAVEFORMATEX& wave) {
    bool floating = wave.wFormatTag == WAVE_FORMAT_IEEE_FLOAT;
    bool pcm = wave.wFormatTag == WAVE_FORMAT_PCM;
    const WORD bits = wave.wBitsPerSample;
    WORD valid_bits = bits;
    if (wave.wFormatTag == WAVE_FORMAT_EXTENSIBLE) {
      if (wave.cbSize < sizeof(WAVEFORMATEXTENSIBLE) - sizeof(WAVEFORMATEX))
        return std::nullopt;
      const auto& ext = reinterpret_cast<const WAVEFORMATEXTENSIBLE&>(wave);
      floating = IsEqualGUID(ext.SubFormat, KSDATAFORMAT_SUBTYPE_IEEE_FLOAT);
      pcm = IsEqualGUID(ext.SubFormat, KSDATAFORMAT_SUBTYPE_PCM);
      if (ext.Samples.wValidBitsPerSample != 0)
        valid_bits = ext.Samples.wValidBitsPerSample;
    }
    const bool float32 = floating && bits == 32 && valid_bits == 32;
    const bool signed_pcm = pcm && (bits == 16 || bits == 24 || bits == 32);
    if ((!float32 && !signed_pcm) || wave.nChannels == 0 ||
        wave.nSamplesPerSec == 0 || valid_bits > bits ||
        wave.nBlockAlign != wave.nChannels * (bits / 8)) {
      return std::nullopt;
    }
    return FxOutputFormat(wave.nChannels, bits, valid_bits, floating);
  }

  void WriteStereo(BYTE* dst, const float* stereo, size_t frames) const {
    if (floating_ && channels_ == 2) {
      std::memcpy(dst, stereo, frames * 2 * sizeof(float));
      return;
    }
    for (size_t frame = 0; frame < frames; ++frame) {
      const float left = stereo[2 * frame], right = stereo[2 * frame + 1];
      const float mono = 0.5f * left + 0.5f * right;
      for (WORD channel = 0; channel < channels_; ++channel) {
        const float value = channels_ == 1 || channel > 1
                                ? mono
                                : (channel == 0 ? left : right);
        if (floating_) {
          std::memcpy(dst, &value, sizeof(value));
        } else {
          const double scaled = std::isfinite(value) ? value * scale_ : 0.0;
          const auto sample = std::lround(
              std::clamp(scaled, -scale_, scale_ - 1.0));
          // WAVEFORMATEXTENSIBLE PCM is left-aligned inside its container.
          const auto packed = static_cast<std::uint32_t>(sample) << low_bits_;
          std::memcpy(dst, &packed, sample_bytes_);
        }
        dst += sample_bytes_;
      }
    }
  }

 private:
  FxOutputFormat(WORD channels, WORD bits, WORD valid_bits, bool floating)
      : channels_(channels),
        sample_bytes_(bits / 8),
        low_bits_(bits - valid_bits),
        scale_(std::uint32_t{1} << (valid_bits - 1)),
        floating_(floating) {}

  WORD channels_;
  size_t sample_bytes_;
  int low_bits_;
  double scale_;
  bool floating_;
};

class FxPlaybackTimeline {
 public:
  static double ClampRate(double rate) {
    if (!(rate >= 0.25)) return 1.0;
    return rate > 4.0 ? 4.0 : rate;
  }

  void Reset(double position_ms = 0.0, double duration_ms = 0.0) {
    position_ms_ = position_ms > 0.0 ? position_ms : 0.0;
    duration_ms_ = duration_ms > 0.0 ? duration_ms : 0.0;
    ClearPending();
    ClampPosition();
  }

  void SetDuration(double duration_ms) {
    duration_ms_ = duration_ms > 0.0 ? duration_ms : 0.0;
    ClampPosition();
  }

  void Seek(double position_ms) {
    Reset(position_ms, duration_ms_);
  }

  // WASAPI padding counts output frames that are still queued. Remember the
  // speed under which each run was produced, including across rate changes.
  void Submit(UINT32 frames, double rate) {
    if (!frames) return;
    rate = ClampRate(rate);
    if (pending_.empty() || pending_.back().rate != rate)
      pending_.push_back({0, rate});
    pending_.back().frames += frames;
    queued_ += frames;
  }

  double ObservePadding(UINT32 padding, UINT32 sample_rate) {
    if (padding >= queued_ || !sample_rate) return position_ms_;
    while (queued_ > padding) {
      auto& run = pending_.front();
      const UINT32 played = (std::min)(queued_ - padding, run.frames);
      Advance(played, run.rate, sample_rate);
      queued_ -= played;
      run.frames -= played;
      if (!run.frames && pending_.size() > 1) pending_.pop_front();
    }
    return position_ms_;
  }

  // Advances source-media playback time corresponding to |output_frames|
  // rendered at |playback_rate| and |sample_rate|.
  double Advance(UINT32 output_frames, double playback_rate,
                 UINT32 sample_rate) {
    if (output_frames == 0 || sample_rate == 0) return position_ms_;
    const double source_frames =
        static_cast<double>(output_frames) * ClampRate(playback_rate);
    position_ms_ += source_frames / static_cast<double>(sample_rate) * 1000.0;
    ClampPosition();
    return position_ms_;
  }

  double position_ms() const { return position_ms_; }

 private:
  struct Run {
    UINT32 frames;
    double rate;
  };
  std::deque<Run> pending_;
  UINT32 queued_ = 0;

  void ClearPending() {
    pending_.clear();
    queued_ = 0;
  }

  void ClampPosition() {
    if (duration_ms_ > 0.0 && position_ms_ > duration_ms_) {
      position_ms_ = duration_ms_;
    }
  }

  double position_ms_ = 0.0;
  double duration_ms_ = 0.0;
};

// A source reader may seek to a compressed packet before the requested
// time. Drop only the leading PCM frames before the target (100 ns units).
class FxSeekPreroll {
 public:
  void Begin(LONGLONG target) { target_ = target; }

  size_t Trim(LONGLONG timestamp, size_t frames, UINT32 sample_rate) {
    if (target_ <= 0 || !frames || !sample_rate) return 0;
    const double delta = static_cast<double>(target_) - timestamp;
    const double skip = std::round(delta * sample_rate / 10000000.0);
    if (skip >= static_cast<double>(frames)) return frames;
    target_ = 0;
    return skip > 0 ? static_cast<size_t>(skip) : 0;
  }

 private:
  LONGLONG target_ = 0;
};

// Network decoders may take longer than one WASAPI period to produce a sample.
// Keep that blocking read on the decoder thread and let the render thread pull
// only already-decoded PCM from this bounded, seek-resettable queue.
class FxPcmRingBuffer {
 public:
  explicit FxPcmRingBuffer(size_t capacity_frames)
      : capacity_frames_(capacity_frames), samples_(capacity_frames * 2) {}

  template <typename Active>
  bool Push(const float* stereo, size_t frames, size_t epoch, Active active) {
    if (!stereo || frames == 0 || frames > capacity_frames_) return false;
    std::unique_lock<std::mutex> lock(mutex_);
    writable_.wait(lock, [&] {
      return closed_ || epoch != epoch_ || !active() ||
             capacity_frames_ - count_ >= frames;
    });
    if (closed_ || epoch != epoch_ || !active()) return false;
    const size_t first = (std::min)(frames, capacity_frames_ - write_);
    std::memcpy(samples_.data() + write_ * 2, stereo,
                first * 2 * sizeof(float));
    const size_t second = frames - first;
    if (second != 0) {
      std::memcpy(samples_.data(), stereo + first * 2,
                  second * 2 * sizeof(float));
    }
    write_ = (write_ + frames) % capacity_frames_;
    count_ += frames;
    lock.unlock();
    readable_.notify_all();
    return true;
  }

  size_t Pop(float* stereo, size_t frames) {
    if (!stereo || frames == 0) return 0;
    std::lock_guard<std::mutex> lock(mutex_);
    const size_t take = (std::min)(frames, count_);
    const size_t first = (std::min)(take, capacity_frames_ - read_);
    std::memcpy(stereo, samples_.data() + read_ * 2,
                first * 2 * sizeof(float));
    const size_t second = take - first;
    if (second != 0) {
      std::memcpy(stereo + first * 2, samples_.data(),
                  second * 2 * sizeof(float));
    }
    read_ = (read_ + take) % capacity_frames_;
    count_ -= take;
    if (take != 0) writable_.notify_all();
    return take;
  }

  template <typename Ready>
  bool WaitForFrames(size_t frames, Ready ready,
                     std::chrono::milliseconds timeout) {
    std::unique_lock<std::mutex> lock(mutex_);
    readable_.wait_for(lock, timeout, [&] {
      return count_ >= frames || closed_ || ready();
    });
    return count_ >= frames;
  }

  size_t AvailableFrames() const {
    std::lock_guard<std::mutex> lock(mutex_);
    return count_;
  }

  size_t capacity_frames() const { return capacity_frames_; }

  size_t Reset() {
    std::lock_guard<std::mutex> lock(mutex_);
    read_ = write_ = count_ = 0;
    ++epoch_;
    writable_.notify_all();
    readable_.notify_all();
    return epoch_;
  }

  size_t epoch() const {
    std::lock_guard<std::mutex> lock(mutex_);
    return epoch_;
  }

  void WakeAll() {
    readable_.notify_all();
    writable_.notify_all();
  }

  void Close() {
    {
      std::lock_guard<std::mutex> lock(mutex_);
      closed_ = true;
    }
    readable_.notify_all();
    writable_.notify_all();
  }

 private:
  const size_t capacity_frames_;
  std::vector<float> samples_;
  mutable std::mutex mutex_;
  std::condition_variable readable_, writable_;
  size_t read_ = 0, write_ = 0, count_ = 0, epoch_ = 0;
  bool closed_ = false;
};

class FxRenderBuffer {
 public:
  FxRenderBuffer(IAudioRenderClient& render, FxOutputFormat format,
                 UINT32 buffer_frames)
      : render_(render),
        format_(format),
        buffer_frames_(buffer_frames),
        stereo_(static_cast<size_t>(buffer_frames) * 2) {}

  template <typename Produce>
  HRESULT Refill(UINT32 padding, Produce produce, UINT32& written) {
    written = 0;
    if (padding >= buffer_frames_) return S_OK;

    // At 192 kHz a 10 ms engine period already consumes 1920 frames.
    const UINT32 available = buffer_frames_ - padding;
    UINT32 frames = 0;
    HRESULT hr = produce(stereo_.data(), available, frames);
    if (hr != S_OK || frames == 0) return hr;
    if (frames > available) return E_UNEXPECTED;

    // Decode and process before acquiring the WASAPI packet.
    BYTE* data = nullptr;
    hr = render_.GetBuffer(frames, &data);
    if (FAILED(hr)) return hr;
    format_.WriteStereo(data, stereo_.data(), frames);
    hr = render_.ReleaseBuffer(frames, 0);
    if (SUCCEEDED(hr)) written = frames;
    return hr;
  }

 private:
  IAudioRenderClient& render_;
  FxOutputFormat format_;
  UINT32 buffer_frames_;
  std::vector<float> stereo_;
};

}  // namespace aonia
