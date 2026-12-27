#include "../runner/fx_render_buffer.h"

#include <array>
#include <atomic>
#include <chrono>
#include <cstdlib>
#include <future>
#include <iostream>
#include <limits>
#include <thread>

namespace {

using aonia::FxOutputFormat;
using aonia::FxRenderBuffer;

void Check(bool ok, const char* message) {
  if (!ok) {
    std::cerr << message << '\n';
    std::exit(EXIT_FAILURE);
  }
}

WAVEFORMATEX Wave(DWORD rate, WORD channels, WORD bits, WORD tag) {
  const WORD align = static_cast<WORD>(channels * (bits / 8));
  return {tag, channels, rate, rate * align, align, bits, 0};
}

WAVEFORMATEXTENSIBLE Extensible(DWORD rate, WORD bits, WORD valid_bits,
                               const GUID& subtype) {
  WAVEFORMATEXTENSIBLE wave{};
  wave.Format = Wave(rate, 2, bits, WAVE_FORMAT_EXTENSIBLE);
  wave.Format.cbSize = sizeof(WAVEFORMATEXTENSIBLE) - sizeof(WAVEFORMATEX);
  wave.Samples.wValidBitsPerSample = valid_bits;
  wave.dwChannelMask = SPEAKER_FRONT_LEFT | SPEAKER_FRONT_RIGHT;
  wave.SubFormat = subtype;
  return wave;
}

template <size_t Samples, size_t Bytes>
void CheckEncoding(const WAVEFORMATEX& wave,
                   const std::array<float, Samples>& input,
                   const std::array<BYTE, Bytes>& expected) {
  const auto format = FxOutputFormat::FromWave(wave);
  Check(format.has_value(), "valid PCM format rejected");
  std::array<BYTE, Bytes + 2> data{};
  data.fill(0x55);
  format->WriteStereo(data.data() + 1, input.data(), Samples / 2);
  Check(std::equal(expected.begin(), expected.end(), data.begin() + 1),
        "PCM bytes or frame stride are incorrect");
  Check(data.front() == 0x55 && data.back() == 0x55,
        "PCM encoder wrote outside the packet");
}

void TestEncoding() {
  constexpr std::array input{2.0f, -2.0f, 0.5f, -0.5f,
                             1.0f / 8388608.0f, -1.0f / 8388608.0f};
  constexpr std::array<BYTE, 18> pcm24{
      0xff, 0xff, 0x7f, 0x00, 0x00, 0x80,
      0x00, 0x00, 0x40, 0x00, 0x00, 0xc0,
      0x01, 0x00, 0x00, 0xff, 0xff, 0xff};
  CheckEncoding(Wave(192000, 2, 24, WAVE_FORMAT_PCM), input, pcm24);

  auto ext = Extensible(192000, 24, 24, KSDATAFORMAT_SUBTYPE_PCM);
  CheckEncoding(ext.Format, input, pcm24);
  ext = Extensible(192000, 32, 24, KSDATAFORMAT_SUBTYPE_PCM);
  CheckEncoding(ext.Format, input, std::array<BYTE, 24>{
      0x00, 0xff, 0xff, 0x7f, 0x00, 0x00, 0x00, 0x80,
      0x00, 0x00, 0x00, 0x40, 0x00, 0x00, 0x00, 0xc0,
      0x00, 0x01, 0x00, 0x00, 0x00, 0xff, 0xff, 0xff});

  CheckEncoding(Wave(48000, 2, 16, WAVE_FORMAT_PCM),
                std::array{1.0f, -1.0f, 0.5f, -0.5f},
                std::array<BYTE, 8>{0xff, 0x7f, 0, 0x80, 0, 0x40, 0, 0xc0});
  CheckEncoding(Wave(48000, 1, 16, WAVE_FORMAT_PCM),
                std::array{0.25f, 0.75f}, std::array<BYTE, 2>{0x00, 0x40});
  CheckEncoding(Wave(192000, 2, 32, WAVE_FORMAT_PCM),
                std::array{1.0f, -1.0f, std::numeric_limits<float>::quiet_NaN(),
                           std::numeric_limits<float>::infinity()},
                std::array<BYTE, 16>{
                    0xff, 0xff, 0xff, 0x7f, 0, 0, 0, 0x80,
                    0, 0, 0, 0, 0, 0, 0, 0});

  ext.Samples.wValidBitsPerSample = 33;
  Check(!FxOutputFormat::FromWave(ext.Format), "impossible precision accepted");
  ext.Format.cbSize = 0;
  Check(!FxOutputFormat::FromWave(ext.Format), "incomplete format accepted");
  auto invalid = Wave(192000, 2, 24, WAVE_FORMAT_PCM);
  invalid.nBlockAlign = 4;
  Check(!FxOutputFormat::FromWave(invalid), "incorrect frame stride accepted");
}

class TestRenderClient final : public IAudioRenderClient {
 public:
  TestRenderClient(UINT32 size, WORD align)
      : capacity(size), packet(size_t{size} * align) {}

  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID, void** object) override {
    if (object) *object = nullptr;
    return E_NOINTERFACE;
  }
  ULONG STDMETHODCALLTYPE AddRef() override { return 1; }
  ULONG STDMETHODCALLTYPE Release() override { return 1; }

  HRESULT STDMETHODCALLTYPE GetBuffer(UINT32 frames, BYTE** out) override {
    Check(requested == 0 && frames != 0 && frames <= capacity - padding,
          "packet request exceeds available space");
    requested = frames;
    *out = packet.data();
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE ReleaseBuffer(UINT32 frames, DWORD flags) override {
    Check(frames == requested && flags == 0, "unexpected packet release");
    requested = 0;
    padding += frames;
    return S_OK;
  }

  const UINT32 capacity;
  std::vector<BYTE> packet;
  UINT32 padding = 0;
  UINT32 requested = 0;
};

void TestRefill(DWORD rate) {
  const auto wave = Extensible(rate, 32, 32, KSDATAFORMAT_SUBTYPE_IEEE_FLOAT);
  const auto format = FxOutputFormat::FromWave(wave.Format);
  Check(format.has_value(), "float32 mix format rejected");
  const UINT32 period = rate / 100;  // 10 ms consumption per event.
  const UINT32 capacity = 2 * period;
  TestRenderClient render(capacity, wave.Format.nBlockAlign);
  FxRenderBuffer output(render, *format, render.capacity);

  auto produce = [](float* stereo, UINT32 want, UINT32& frames) {
    std::fill_n(stereo, size_t{want} * 2, 0.125f);
    frames = want;
    return S_OK;
  };

  UINT32 written = 0;
  Check(output.Refill(render.padding, produce, written) == S_OK &&
            written == capacity && render.padding == capacity,
        "initial render buffer was not fully primed");
  for (const UINT32 drained : {period, period, capacity, period}) {
    render.padding -= drained;
    Check(output.Refill(render.padding, produce, written) == S_OK &&
              written == drained && render.padding == capacity,
          "did not fill all available space after an audio event");
    float last = 0.0f;
    std::memcpy(&last, render.packet.data() + (size_t{written} * 2 - 1) *
                                               sizeof(last),
                sizeof(last));
    Check(last == 0.125f, "float buffer was not written to the end");
  }

  render.padding -= period;
  auto tail = [&](float* stereo, UINT32, UINT32& frames) {
    return produce(stereo, 3, frames);
  };
  Check(output.Refill(render.padding, tail, written) == S_OK && written == 3 &&
            render.padding == capacity - period + 3,
        "a short decoder tail should be submitted without padding");
}

void TestPlaybackTimeline() {
  using aonia::FxPlaybackTimeline;
  constexpr double kEps = 1e-6;
  auto nearlyEqual = [](double a, double b) { return std::fabs(a - b) < kEps; };

  FxPlaybackTimeline timeline;
  timeline.Reset(0.0, 200000.0);

  // 10s of wall-clock output at 2.0x speed advances source timeline by 20s.
  for (int i = 0; i < 1000; ++i) {
    timeline.Advance(480, 2.0, 48000);
  }
  Check(nearlyEqual(timeline.position_ms(), 20000.0),
        "2.0x playback did not advance timeline at 2x speed");

  // 20s of wall-clock output at 0.75x speed advances source timeline by 15s.
  for (int i = 0; i < 2000; ++i) {
    timeline.Advance(480, 0.75, 48000);
  }
  Check(nearlyEqual(timeline.position_ms(), 35000.0),
        "0.75x playback did not advance timeline at 0.75x speed");

  // 192 kHz at 1.5x speed: 1920 frames (10ms wall) => 15ms source time.
  timeline.Advance(1920, 1.5, 192000);
  Check(nearlyEqual(timeline.position_ms(), 35015.0),
        "192kHz 1.5x playback advance mismatch");

  // Seek resets position accurately and clamps to duration.
  timeline.Seek(199990.0);
  Check(nearlyEqual(timeline.position_ms(), 199990.0),
        "seek position mismatch");
  timeline.Advance(480, 2.0, 48000);
  Check(nearlyEqual(timeline.position_ms(), 200000.0),
        "timeline was not clamped to track duration");

  // Invalid / out-of-range rates clamp safely.
  Check(nearlyEqual(FxPlaybackTimeline::ClampRate(0.0), 1.0),
        "0 rate fallback");
  Check(nearlyEqual(FxPlaybackTimeline::ClampRate(-2.0), 1.0),
        "negative rate fallback");
  Check(nearlyEqual(FxPlaybackTimeline::ClampRate(
                        std::numeric_limits<double>::quiet_NaN()),
                    1.0),
        "NaN rate fallback");
  Check(nearlyEqual(FxPlaybackTimeline::ClampRate(8.0), 4.0),
        "upper rate clamp");
}

void TestDeviceTiming() {
  aonia::FxPlaybackTimeline timeline;
  timeline.Submit(4800, 1.0);
  Check(timeline.ObservePadding(4800, 48000) == 0.0,
        "priming the device must not advance lyrics");
  Check(timeline.ObservePadding(2400, 48000) == 50.0,
        "only played frames advance the clock");
  timeline.Submit(2400, 2.0);
  Check(timeline.ObservePadding(1200, 48000) == 150.0,
        "buffered frames must retain their original speed");
  Check(timeline.ObservePadding(1200, 48000) == 150.0,
        "a stalled device must hold the clock");
  timeline.Seek(18550.0);
  timeline.Submit(960, 1.0);
  Check(timeline.ObservePadding(0, 96000) == 18560.0,
        "old queued frames leaked across a seek");
  aonia::FxSeekPreroll preroll;
  preroll.Begin(185500000);
  Check(preroll.Trim(185000000, 960, 48000) == 960,
        "a packet entirely before the seek point must be skipped");
  Check(preroll.Trim(185400000, 960, 48000) == 480,
        "seek within the first audible packet");
  Check(preroll.Trim(185400000, 960, 48000) == 0,
        "preroll should end on the first audible sample");
  preroll.Begin(18900000);
  Check(preroll.Trim(18900000, 441, 44100) == 0,
        "the first on-time packet must be kept");
}

void TestPcmRingBuffer() {
  using aonia::FxPcmRingBuffer;
  FxPcmRingBuffer ring(4);
  const auto epoch = ring.epoch();
  const std::array<float, 8> first{0, 0, 1, 1, 2, 2, 3, 3};
  const std::array<float, 6> wrapped{10, 10, 11, 11, 12, 12};
  Check(ring.Push(first.data(), 4, epoch, [] { return true; }),
        "initial PCM push failed");

  std::array<float, 6> prefix{};
  Check(ring.Pop(prefix.data(), 3) == 3 &&
            prefix == std::array<float, 6>{0, 0, 1, 1, 2, 2},
        "PCM pop returned the wrong prefix");
  Check(ring.Push(wrapped.data(), 3, epoch, [] { return true; }),
        "wrapped PCM push failed");

  std::array<float, 8> output{};
  Check(ring.Pop(output.data(), 4) == 4 &&
            output == std::array<float, 8>{3, 3, 10, 10, 11, 11, 12, 12},
        "PCM ring wrap changed frame order");

  Check(ring.Push(first.data(), 4, ring.epoch(), [] { return true; }),
        "PCM queue could not be filled for backpressure test");
  std::promise<void> started;
  std::promise<bool> pushed;
  auto result = pushed.get_future();
  const auto pushEpoch = ring.epoch();
  std::thread producer([&] {
    started.set_value();
    pushed.set_value(ring.Push(wrapped.data(), 2, pushEpoch,
                               [] { return true; }));
  });
  started.get_future().wait();
  Check(result.wait_for(std::chrono::milliseconds(20)) ==
            std::future_status::timeout,
        "full PCM queue did not apply backpressure");
  Check(ring.Pop(prefix.data(), 2) == 2,
        "PCM consumer did not release queue capacity");
  Check(result.wait_for(std::chrono::seconds(1)) == std::future_status::ready &&
            result.get(),
        "PCM producer did not resume after capacity became available");
  producer.join();

  const auto staleEpoch = ring.epoch();
  ring.Reset();
  Check(!ring.Push(first.data(), 1, staleEpoch, [] { return true; }) &&
            ring.AvailableFrames() == 0,
        "a pre-seek PCM block entered the reset queue");
  Check(ring.Push(first.data(), 1, ring.epoch(), [] { return true; }),
        "PCM push failed after seek reset");
  ring.Close();
  Check(!ring.Push(first.data(), 1, ring.epoch(), [] { return true; }),
        "closed PCM queue accepted data");
}

}  // namespace

int main() {
  TestEncoding();
  TestRefill(48000);
  TestRefill(192000);
  TestPlaybackTimeline();
  TestDeviceTiming();
  TestPcmRingBuffer();
  return EXIT_SUCCESS;
}
