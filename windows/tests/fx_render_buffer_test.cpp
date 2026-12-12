#include "../runner/fx_render_buffer.h"

#include <array>
#include <cstdlib>
#include <iostream>
#include <limits>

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

  // SyncAudible subtracts both unconsumed decoder queue and WASAPI padding.
  timeline.Reset(0.0, 200000.0);
  Check(nearlyEqual(timeline.SyncAudible(100.0, 3840.0, 48000, 960, 1.0, 48000),
                    0.0),
        "primed WASAPI buffer should report 0ms audible position");
  Check(nearlyEqual(timeline.SyncAudible(100.0, 3360.0, 48000, 960, 1.0, 48000),
                    10.0),
        "audible position should advance by drained WASAPI frames");
  // Post-seek keyframe alignment: decoder actually started at 77400ms.
  Check(nearlyEqual(
            timeline.SyncAudible(77500.0, 3840.0, 48000, 960, 1.0, 48000),
            77400.0),
        "audible position should anchor to decoder PTS after seek");
  // Cross-rate (44.1kHz decoder into 48kHz WASAPI at 1.5x speed).
  Check(nearlyEqual(
            timeline.SyncAudible(10000.0, 4410.0, 44100, 960, 1.5, 48000),
            9870.0),
        "cross-rate SyncAudible calculation mismatch");
  // Clamps to [0, duration].
  Check(nearlyEqual(timeline.SyncAudible(10.0, 0.0, 48000, 4800, 1.0, 48000),
                    0.0),
        "SyncAudible should clamp negative audible time to 0");
  Check(nearlyEqual(
            timeline.SyncAudible(250000.0, 0.0, 48000, 0, 1.0, 48000),
            200000.0),
        "SyncAudible should clamp audible time to track duration");
}

}  // namespace

int main() {
  TestEncoding();
  TestRefill(48000);
  TestRefill(192000);
  TestPlaybackTimeline();
  return EXIT_SUCCESS;
}
