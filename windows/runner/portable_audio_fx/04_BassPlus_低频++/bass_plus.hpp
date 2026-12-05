#pragma once
// =============================================================================
// 音效 4：低频++（BassPlus）
// 目标：兼顾物理超低音下潜与心理声学虚拟低音（参考 AES 虚拟低音算法），
//       高端耳机与普通笔记本小音箱均可听出饱满弹性低频。
// 算法（按文档规范）：
//   1. 30Hz High-Pass (Q=0.707) 滤除次声波防破音；
//      85Hz RBJ Low-Shelf (+6.5dB, S=0.75) 提升低频量感；
//   2. 100Hz Low-Pass 提取单声道纯低频 → 直流归零 →
//      tanh(x * 3.8f) - x 生成 2/3 次谐波 → 190Hz Band-Pass (Q=1.1) 整形
//      → 0.28 增益混回左右声道（基频缺失效应）；
//   3. 末端强制软限幅防鼓点过载。
// =============================================================================
#include "../00_Common_公共DSP组件/fx_base.hpp"
#include "../00_Common_公共DSP组件/biquad.hpp"
#include "../00_Common_公共DSP组件/protect.hpp"
#include <atomic>
#include <cmath>

namespace portable_fx {

class BassPlus final : public IEffect {
public:
    void init(double sampleRate) override {
        // 物理保护与增强（左右声道独立实例）
        hp30L_.configure(BQType::HighPass, sampleRate, 30.0, 0.70710678);
        hp30R_.configure(BQType::HighPass, sampleRate, 30.0, 0.70710678);
        shelf85L_.configure(BQType::LowShelf, sampleRate, 85.0, 0.70710678, 6.5, 0.75);
        shelf85R_.configure(BQType::LowShelf, sampleRate, 85.0, 0.70710678, 6.5, 0.75);
        // 心理声学虚拟低音支路
        lp100_.configure(BQType::LowPass, sampleRate, 100.0, 0.70710678);
        dcLow_.init(sampleRate); // 谐波生成前直流归零
        bp190_.configure(BQType::BandPass, sampleRate, 190.0, 1.1);
        dcL_.init(sampleRate);
        dcR_.init(sampleRate);
    }

    void setIntensity(float intensity) override {
        intensity_.store(clamp01(intensity), std::memory_order_relaxed);
    }

    void reset() override {
        hp30L_.reset();
        hp30R_.reset();
        shelf85L_.reset();
        shelf85R_.reset();
        lp100_.reset();
        bp190_.reset();
        dcLow_.reset();
        dcL_.reset();
        dcR_.reset();
    }

    void process(float* buf, int numFrames) override {
        const float k = intensity_.load(std::memory_order_relaxed);
        for (int i = 0; i < numFrames; ++i) {
            const float dryL = buf[2 * i + 0];
            const float dryR = buf[2 * i + 1];

            // 1) 次声波切除 + 85Hz 低架增强
            float pL = shelf85L_.process(hp30L_.process(dryL));
            float pR = shelf85R_.process(hp30R_.process(dryR));

            // 2) 提取单声道 <100Hz 低频 → 直流归零 → 非对称非线性谐波生成
            //    （tanh 奇对称项产生 3 次谐波 + 平方项产生 2 次谐波，
            //     直流分量由后续 bp190_ 带通自动滤除）
            float lowMono = lp100_.process(0.5f * (pL + pR));
            lowMono = dcLow_.process(lowMono);
            const float harmonics = std::tanh(lowMono * 3.8f) + 0.35f * (lowMono * lowMono) - lowMono;
            const float vb = bp190_.process(harmonics) * 0.28f;          // 190Hz 整形后混回
            pL += vb;
            pR += vb;

            // 3) 直流消除 + 强制软限幅
            pL = SoftLimiter::process(dcL_.process(pL));
            pR = SoftLimiter::process(dcR_.process(pR));

            buf[2 * i + 0] = killDenormal(dryL + k * (pL - dryL));
            buf[2 * i + 1] = killDenormal(dryR + k * (pR - dryR));
        }
    }

    const char* name() const override { return "BassPlus"; }

private:
    Biquad hp30L_, hp30R_, shelf85L_, shelf85R_;
    Biquad lp100_, bp190_;
    DcBlocker dcLow_, dcL_, dcR_;
    std::atomic<float> intensity_{1.0f}; // UI 线程写、音频线程读
};

} // namespace portable_fx
