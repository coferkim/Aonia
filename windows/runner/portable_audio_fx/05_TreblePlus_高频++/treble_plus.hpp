#pragma once
// =============================================================================
// 音效 5：高频++（TreblePlus）
// 目标：提升乐器泛音、空气感与解析力，同时避免齿音刺耳导致听觉疲劳。
// 算法（按文档规范）：
//   1. 防刺耳凹口：3000Hz RBJ Peaking 衰减 -1.2dB (Q=1.5) 压制人声尖峰；
//   2. 高频空气感：9000Hz RBJ High-Shelf 提升 +4.5dB (S=0.7)；
//   3. 高频泛音激励（Exciter）：4500Hz High-Pass 提取高频细节 →
//      std::tanh(x * 2.6f) 软饱和生成泛音 → 13% 比例混回原声。
// 规范：激励支路与主支路滤波必须独立实例，严禁共用 Biquad 状态。
// =============================================================================
#include "../00_Common_公共DSP组件/fx_base.hpp"
#include "../00_Common_公共DSP组件/biquad.hpp"
#include "../00_Common_公共DSP组件/protect.hpp"
#include <atomic>
#include <cmath>

namespace portable_fx {

class TreblePlus final : public IEffect {
public:
    void init(double sampleRate) override {
        // 主支路（左右独立实例）
        dent3000L_.configure(BQType::Peaking, sampleRate, 3000.0, 1.5, -1.2);
        dent3000R_.configure(BQType::Peaking, sampleRate, 3000.0, 1.5, -1.2);
        shelf9000L_.configure(BQType::HighShelf, sampleRate, 9000.0, 0.70710678, 4.5, 0.7);
        shelf9000R_.configure(BQType::HighShelf, sampleRate, 9000.0, 0.70710678, 4.5, 0.7);
        // 激励支路（独立实例，不与主支路共用状态）
        excHpL_.configure(BQType::HighPass, sampleRate, 4500.0, 0.70710678);
        excHpR_.configure(BQType::HighPass, sampleRate, 4500.0, 0.70710678);
        dcL_.init(sampleRate);
        dcR_.init(sampleRate);
    }

    void setIntensity(float intensity) override {
        intensity_.store(clamp01(intensity), std::memory_order_relaxed);
    }

    void reset() override {
        dent3000L_.reset();
        dent3000R_.reset();
        shelf9000L_.reset();
        shelf9000R_.reset();
        excHpL_.reset();
        excHpR_.reset();
        dcL_.reset();
        dcR_.reset();
    }

    void process(float* buf, int numFrames) override {
        const float k = intensity_.load(std::memory_order_relaxed);
        for (int i = 0; i < numFrames; ++i) {
            const float dryL = buf[2 * i + 0];
            const float dryR = buf[2 * i + 1];

            // 1)+2) 齿音凹口 → 空气感高架
            float pL = shelf9000L_.process(dent3000L_.process(dryL));
            float pR = shelf9000R_.process(dent3000R_.process(dryR));

            // 3) 高频激励：4500Hz 提取 → tanh(x*2.6) 饱和泛音 → 13% 混回
            const float excL = std::tanh(excHpL_.process(pL) * 2.6f);
            const float excR = std::tanh(excHpR_.process(pR) * 2.6f);
            pL += 0.13f * excL;
            pR += 0.13f * excR;

            pL = SoftLimiter::process(dcL_.process(pL));
            pR = SoftLimiter::process(dcR_.process(pR));

            buf[2 * i + 0] = killDenormal(dryL + k * (pL - dryL));
            buf[2 * i + 1] = killDenormal(dryR + k * (pR - dryR));
        }
    }

    const char* name() const override { return "TreblePlus"; }

private:
    Biquad dent3000L_, dent3000R_, shelf9000L_, shelf9000R_;
    Biquad excHpL_, excHpR_; // 激励支路独立实例
    DcBlocker dcL_, dcR_;
    std::atomic<float> intensity_{1.0f}; // UI 线程写、音频线程读
};

} // namespace portable_fx
