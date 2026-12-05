#pragma once
// =============================================================================
// 音效 2：7.1 全景（Surround71）
// 目标：将 2.0 立体声上混为虚拟 7.1 音箱阵列，并通过解析式球面头部
//       HRTF（Brown-Duda 模型）渲染为双耳听感。不依赖外部 .sofa 数据。
// 算法（按文档规范）：
//   1. Mid 作为中置(C)，保留部分原始 L/R 作前置主音箱(±30°)，
//      Side 映射至侧环绕(±90°)与延迟 18ms 去相关的后环绕(±135°)；
//   2. Brown-Duda 球面头部模型 ITD ≈ 0.52ms，DelayLine 交叉馈送对侧耳；
//   3. 绕头信号施加 3200Hz 低通模拟头部阴影（ILD）；
//   4. 后环绕叠加 6500Hz (Q=2.0, -5.0dB) 耳廓凹口滤波制造前后纵深。
// 规范：延迟采样数在 init(sampleRate) 中动态换算；严格左右对称。
// =============================================================================
#include "../00_Common_公共DSP组件/fx_base.hpp"
#include "../00_Common_公共DSP组件/biquad.hpp"
#include "../00_Common_公共DSP组件/delayline.hpp"
#include "../00_Common_公共DSP组件/protect.hpp"
#include <atomic>

namespace portable_fx {

class Surround71 final : public IEffect {
public:
    void init(double sampleRate) override {
        sampleRate_ = sampleRate;
        // 头部阴影 ILD：3200Hz 低通（仅后环绕与交叉馈送绕头信号，
        // 同侧环绕不做阴影以保留高频清晰度）
        ildRearL_.configure(BQType::LowPass, sampleRate, 3200.0, 0.70710678);
        ildRearR_.configure(BQType::LowPass, sampleRate, 3200.0, 0.70710678);
        ildXfeedL_.configure(BQType::LowPass, sampleRate, 3200.0, 0.70710678);
        ildXfeedR_.configure(BQType::LowPass, sampleRate, 3200.0, 0.70710678);
        // 后环绕耳廓凹口：6500Hz Q=2.0 -5.0dB
        notchRearL_.configure(BQType::Peaking, sampleRate, 6500.0, 2.0, -5.0);
        notchRearR_.configure(BQType::Peaking, sampleRate, 6500.0, 2.0, -5.0);
        // 后环绕去相关延迟 18ms（采样数随采样率换算）
        rearDelayL_.init(sampleRate, 100.0);
        rearDelayR_.init(sampleRate, 100.0);
        rearDelayL_.setDelayMs(18.0);
        rearDelayR_.setDelayMs(18.0);
        // Brown-Duda 球面头 ITD ≈ 0.52ms 交叉馈送延迟
        itdL_.init(sampleRate, 100.0);
        itdR_.init(sampleRate, 100.0);
        itdL_.setDelayMs(0.52);
        itdR_.setDelayMs(0.52);
        dcL_.init(sampleRate);
        dcR_.init(sampleRate);
    }

    void setIntensity(float intensity) override {
        intensity_.store(clamp01(intensity), std::memory_order_relaxed);
    }

    void reset() override {
        ildRearL_.reset();
        ildRearR_.reset();
        ildXfeedL_.reset();
        ildXfeedR_.reset();
        notchRearL_.reset();
        notchRearR_.reset();
        rearDelayL_.reset();
        rearDelayR_.reset();
        itdL_.reset();
        itdR_.reset();
        dcL_.reset();
        dcR_.reset();
    }

    void process(float* buf, int numFrames) override {
        const float k = intensity_.load(std::memory_order_relaxed);
        for (int i = 0; i < numFrames; ++i) {
            const float dryL = buf[2 * i + 0];
            const float dryR = buf[2 * i + 1];

            // 1) 虚拟 7.1 声道提取
            const float mid = 0.5f * (dryL + dryR);   // C 中置
            const float side = 0.5f * (dryL - dryR);  // ±90° 侧环绕源
            const float frontL = dryL * 0.50f;        // 前置主音箱 (±30°)，降低增益防叠加过载
            const float frontR = dryR * 0.50f;

            // 侧环绕（±90°）：直通不做头部阴影，保留高频清晰度
            const float sl = side;
            const float sr = -side;

            // 后环绕（±135°）：18ms 去相关延迟 + ILD + 6500Hz 耳廓凹口
            const float rl = notchRearL_.process(ildRearL_.process(rearDelayL_.process(side)));
            const float rr = notchRearR_.process(ildRearR_.process(rearDelayR_.process(-side)));

            // 2) ITD 0.52ms 交叉馈送：对侧声道群经延迟+ILD 后馈入本侧耳
            const float xToL = itdL_.process(ildXfeedL_.process(frontR + sr + rr));
            const float xToR = itdR_.process(ildXfeedR_.process(frontL + sl + rl));

            // 3) 双耳混合渲染（严格左右对称；居中单声道总增益 ≈ 1.0，
            //    避免持续触发 SoftLimiter 压扁动态）
            float pL = frontL + 0.30f * mid + 0.45f * sl + 0.35f * rl + 0.20f * xToL;
            float pR = frontR + 0.30f * mid + 0.45f * sr + 0.35f * rr + 0.20f * xToR;

            pL = SoftLimiter::process(dcL_.process(pL));
            pR = SoftLimiter::process(dcR_.process(pR));

            buf[2 * i + 0] = killDenormal(dryL + k * (pL - dryL));
            buf[2 * i + 1] = killDenormal(dryR + k * (pR - dryR));
        }
    }

    const char* name() const override { return "Surround71"; }

private:
    Biquad ildRearL_, ildRearR_, ildXfeedL_, ildXfeedR_;
    Biquad notchRearL_, notchRearR_;
    DelayLine rearDelayL_, rearDelayR_, itdL_, itdR_;
    DcBlocker dcL_, dcR_;
    double sampleRate_ = 44100.0;
    std::atomic<float> intensity_{1.0f}; // UI 线程写、音频线程读
};

} // namespace portable_fx
