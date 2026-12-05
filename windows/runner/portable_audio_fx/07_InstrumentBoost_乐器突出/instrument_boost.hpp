#pragma once
// =============================================================================
// 音效 7：乐器突出（InstrumentBoost）
// 目标：适度退让人声，拉开吉他/钢琴/弦乐/打击乐的立体声层次与泛音亮度。
// 算法（按文档规范）：
//   1. LinkwitzRiley4 在 220Hz 分频保护贝斯与底鼓；
//   2. >220Hz 的 Mid: 1600Hz Peaking (Q=0.9, -2.8dB) × 0.88（退让人声）；
//   3. Side: 550Hz Peaking (Q=1.0, +2.2dB，木吉他/钢琴共鸣)
//      → 8500Hz High-Shelf (+2.5dB, S=0.7，弦乐/镲片) → × 1.28 增益；
//   4. 与低频相加输出；Side 增益受控并配合末端限幅器。
// =============================================================================
#include "../00_Common_公共DSP组件/fx_base.hpp"
#include "../00_Common_公共DSP组件/biquad.hpp"
#include "../00_Common_公共DSP组件/linkwitz_riley.hpp"
#include "../00_Common_公共DSP组件/protect.hpp"
#include <atomic>

namespace portable_fx {

class InstrumentBoost final : public IEffect {
public:
    void init(double sampleRate) override {
        // 左右声道分频状态完全隔离
        xoverL_.init(sampleRate, 220.0);
        xoverR_.init(sampleRate, 220.0);
        midPeak_.configure(BQType::Peaking, sampleRate, 1600.0, 0.9, -2.8);
        sidePeak550_.configure(BQType::Peaking, sampleRate, 550.0, 1.0, 2.2);
        sideShelf8500_.configure(BQType::HighShelf, sampleRate, 8500.0, 0.70710678, 2.5, 0.7);
        dcL_.init(sampleRate);
        dcR_.init(sampleRate);
    }

    void setIntensity(float intensity) override {
        intensity_.store(clamp01(intensity), std::memory_order_relaxed);
    }

    void reset() override {
        xoverL_.reset();
        xoverR_.reset();
        midPeak_.reset();
        sidePeak550_.reset();
        sideShelf8500_.reset();
        dcL_.reset();
        dcR_.reset();
    }

    void process(float* buf, int numFrames) override {
        const float k = intensity_.load(std::memory_order_relaxed);
        for (int i = 0; i < numFrames; ++i) {
            const float dryL = buf[2 * i + 0];
            const float dryR = buf[2 * i + 1];

            // 1) 220Hz 分频（左右独立实例），低频直通保留贝斯/底鼓
            const float lowL = xoverL_.lowpass(dryL);
            const float hiL = xoverL_.highpass(dryL);
            const float lowR = xoverR_.lowpass(dryR);
            const float hiR = xoverR_.highpass(dryR);

            // 保留高频原始分量用于支路内部干湿插值
            const float dryMid = 0.5f * (hiL + hiR);
            const float drySide = 0.5f * (hiL - hiR);
            float mid = dryMid;
            float side = drySide;

            // 2) 退让居中人声
            mid = midPeak_.process(mid) * 0.88f;

            // 3) 提亮两侧乐器（增益上限受控，配合末端限幅器）
            side = sideShelf8500_.process(sidePeak550_.process(side)) * 1.28f;

            // intensity 线性插值在 >220Hz 支路内部完成，
            // 避免与分频干声末端混合产生 220Hz 附近相位抵消
            mid = dryMid + k * (mid - dryMid);
            side = drySide + k * (side - drySide);

            // 4) 与低频支路相加重建
            float pL = lowL + (mid + side);
            float pR = lowR + (mid - side);

            pL = SoftLimiter::process(dcL_.process(pL));
            pR = SoftLimiter::process(dcR_.process(pR));

            buf[2 * i + 0] = killDenormal(pL);
            buf[2 * i + 1] = killDenormal(pR);
        }
    }

    const char* name() const override { return "InstrumentBoost"; }

private:
    LinkwitzRiley4 xoverL_, xoverR_; // 左右声道独立分频实例
    Biquad midPeak_, sidePeak550_, sideShelf8500_;
    DcBlocker dcL_, dcR_;
    std::atomic<float> intensity_{1.0f}; // UI 线程写、音频线程读
};

} // namespace portable_fx
