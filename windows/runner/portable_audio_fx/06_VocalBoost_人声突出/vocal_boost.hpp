#pragma once
// =============================================================================
// 音效 6：人声突出（VocalBoost）
// 目标：不破坏鼓点与贝斯低频弹性的前提下，让居中人声清晰贴耳地浮现。
// 算法（按文档规范）：
//   1. LinkwitzRiley4 在 220Hz 分频，<220Hz 原封不动直通（保护底鼓/贝斯）；
//   2. 仅对 >220Hz 拆 Mid/Side；
//   3. Mid: 2300Hz Peaking (Q=0.85, +4.2dB) × 1.15 增益，
//      无延迟软压缩 mid / (1.0f + 0.18f * abs(mid))；
//      Side: 2000Hz Peaking (Q=0.9, -2.0dB) × 0.88 增益（伴奏让位）；
//   4. 重建严格遵循 L = lowL + (mid + side)，R = lowR + (mid - side)。
// =============================================================================
#include "../00_Common_公共DSP组件/fx_base.hpp"
#include "../00_Common_公共DSP组件/biquad.hpp"
#include "../00_Common_公共DSP组件/linkwitz_riley.hpp"
#include "../00_Common_公共DSP组件/protect.hpp"
#include <atomic>
#include <cmath>

namespace portable_fx {

class VocalBoost final : public IEffect {
public:
    void init(double sampleRate) override {
        // 左右声道分频状态完全隔离
        xoverL_.init(sampleRate, 220.0);
        xoverR_.init(sampleRate, 220.0);
        midPeak_.configure(BQType::Peaking, sampleRate, 2300.0, 0.85, 4.2);
        sidePeak_.configure(BQType::Peaking, sampleRate, 2000.0, 0.9, -2.0);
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
        sidePeak_.reset();
        dcL_.reset();
        dcR_.reset();
    }

    void process(float* buf, int numFrames) override {
        const float k = intensity_.load(std::memory_order_relaxed);
        for (int i = 0; i < numFrames; ++i) {
            const float dryL = buf[2 * i + 0];
            const float dryR = buf[2 * i + 1];

            // 1) 220Hz 分频（左右独立实例），低频完全旁路直通
            const float lowL = xoverL_.lowpass(dryL);
            const float hiL = xoverL_.highpass(dryL);
            const float lowR = xoverR_.lowpass(dryR);
            const float hiR = xoverR_.highpass(dryR);

            // 2) M/S 分离（保留高频原始分量用于强度插值）
            const float dryMid = 0.5f * (hiL + hiR);
            const float drySide = 0.5f * (hiL - hiR);
            float mid = dryMid;
            float side = drySide;

            // 3) 人声塑形 + 轻量软压缩（无延迟）
            mid = midPeak_.process(mid) * 1.15f;
            mid = mid / (1.0f + 0.18f * std::fabs(mid));

            // 4) 伴奏让位
            side = sidePeak_.process(side) * 0.88f;

            // intensity 线性插值移到高频支路内部，避免与 220Hz 附近的
            // 分频干声末端混合产生相位抵消
            mid = dryMid + k * (mid - dryMid);
            side = drySide + k * (side - drySide);

            // 5) 重建：L = lowL + (mid + side)，R = lowR + (mid - side)
            float pL = lowL + (mid + side);
            float pR = lowR + (mid - side);

            pL = SoftLimiter::process(dcL_.process(pL));
            pR = SoftLimiter::process(dcR_.process(pR));

            buf[2 * i + 0] = killDenormal(pL);
            buf[2 * i + 1] = killDenormal(pR);
        }
    }

    const char* name() const override { return "VocalBoost"; }

private:
    LinkwitzRiley4 xoverL_, xoverR_; // 左右声道独立分频实例
    Biquad midPeak_, sidePeak_;
    DcBlocker dcL_, dcR_;
    std::atomic<float> intensity_{1.0f}; // UI 线程写、音频线程读
};

} // namespace portable_fx
