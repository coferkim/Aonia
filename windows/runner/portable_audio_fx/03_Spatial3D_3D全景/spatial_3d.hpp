#pragma once
// =============================================================================
// 音效 3：3D 全景（Spatial3D）
// 目标：在 7.1 平面环绕基础上进一步扩大声场边界，
//       增加空间高度感与轻微立体声漫反射（类似小型音乐厅）。
// 算法（按文档规范）：
//   1. Mid/Side 分离，Side 展宽至 1.40x（含单声道相关性监测防极端反相）；
//   2. Mid 提取极少量 7400Hz 仰角分量（15% 混合）提升声像高度；
//   3. Freeverb (roomSize=0.50, damping=0.50) 混入 15% 空间反射；
//   4. 可选 0.15Hz 正弦 LFO 微调双耳微延迟（enableAutoPan，默认 false），
//      LFO 使用相位累加器并做 [0, 2π) 取模防浮点精度丢失。
// 规范：声场宽度受 intensity 线性控制。
// =============================================================================
#include "../00_Common_公共DSP组件/fx_base.hpp"
#include "../00_Common_公共DSP组件/biquad.hpp"
#include "../00_Common_公共DSP组件/freeverb.hpp"
#include "../00_Common_公共DSP组件/delayline.hpp"
#include "../00_Common_公共DSP组件/protect.hpp"
#include <atomic>
#include <cmath>
#include <numbers>

namespace portable_fx {

class Spatial3D final : public IEffect {
public:
    void init(double sampleRate) override {
        sampleRate_ = sampleRate;
        elevMid_.configure(BQType::Peaking, sampleRate, 7400.0, 2.2, 4.0);
        verb_.init(sampleRate, 0.50f, 0.50f);
        panDL_.init(sampleRate, 5.0); // 微延迟线（AutoPan 用）
        panDR_.init(sampleRate, 5.0);
        dcL_.init(sampleRate);
        dcR_.init(sampleRate);
        lfoPhase_ = 0.0;
    }

    void setIntensity(float intensity) override {
        intensity_.store(clamp01(intensity), std::memory_order_relaxed);
    }

    void reset() override {
        elevMid_.reset();
        verb_.reset();
        panDL_.reset();
        panDR_.reset();
        dcL_.reset();
        dcR_.reset();
        mEnv_ = 0.0f;
        sEnv_ = 0.0f;
        lfoPhase_ = 0.0;
    }

    // 默认静态模式；开启后用 0.15Hz LFO 实现平滑 3D 环绕流动
    void setAutoPan(bool enable) { enableAutoPan_.store(enable, std::memory_order_relaxed); }

    void process(float* buf, int numFrames) override {
        const float k = intensity_.load(std::memory_order_relaxed);
        const bool autoPan = enableAutoPan_.load(std::memory_order_relaxed);
        const double lfoInc = 2.0 * std::numbers::pi * 0.15 / sampleRate_;
        for (int i = 0; i < numFrames; ++i) {
            const float dryL = buf[2 * i + 0];
            const float dryR = buf[2 * i + 1];

            float mid = 0.5f * (dryL + dryR);
            float side = 0.5f * (dryL - dryR);

            // 1) Side 展宽（intensity 线性控制，上限 1.40x）
            //    单声道相关性监测：Side 能量超过 Mid 时按比例回缩，防极端反相
            mEnv_ = killDenormal(mEnv_ + 0.0008f * (mid * mid - mEnv_));
            sEnv_ = killDenormal(sEnv_ + 0.0008f * (side * side - sEnv_));
            float width = 1.0f + 0.40f * k;
            if (sEnv_ > mEnv_ && sEnv_ > 1e-12f) {
                width *= std::sqrt(static_cast<float>(mEnv_ / sEnv_));
            }
            // 保护原曲立体声宽度：只限制额外展宽幅度，不把宽声场歌曲压窄
            if (width < 1.0f) width = 1.0f;
            side *= width;

            // 2) Mid 叠加仰角分量（0.15 × intensity，单次缩放，无 k² 衰减）
            const float elev = elevMid_.process(mid);
            mid = mid + (0.15f * k) * (elev - mid);

            float pL = mid + side;
            float pR = mid - side;

            // 3) Freeverb 15% 立体声漫反射
            float wetL, wetR;
            verb_.process(pL, pR, wetL, wetR);
            const float wetMix = 0.15f * k;
            pL += wetMix * wetL;
            pR += wetMix * wetR;

            // 4) 可选 0.15Hz LFO 双耳微延迟（相位累加器 [0, 2π) 取模）
            if (autoPan) {
                lfoPhase_ += lfoInc;
                if (lfoPhase_ >= 2.0 * std::numbers::pi) lfoPhase_ -= 2.0 * std::numbers::pi;
                const float lfo = static_cast<float>(std::sin(lfoPhase_));
                const float baseMs = 0.10f, swingMs = 0.08f;
                panDL_.setDelayMs(static_cast<double>(baseMs + swingMs * (0.5f + 0.5f * lfo)));
                panDR_.setDelayMs(static_cast<double>(baseMs + swingMs * (0.5f - 0.5f * lfo)));
                pL = panDL_.process(pL);
                pR = panDR_.process(pR);
            }

            pL = SoftLimiter::process(dcL_.process(pL));
            pR = SoftLimiter::process(dcR_.process(pR));

            // 末端直接输出限幅结果（不再与 dry 混合，避免 k² 衰减
            // 与 AutoPan 延迟混合产生高频梳状滤波）
            buf[2 * i + 0] = killDenormal(pL);
            buf[2 * i + 1] = killDenormal(pR);
        }
    }

    const char* name() const override { return "Spatial3D"; }

private:
    Biquad elevMid_;
    Freeverb verb_;
    DelayLine panDL_, panDR_;
    DcBlocker dcL_, dcR_;
    double sampleRate_ = 44100.0;
    double lfoPhase_ = 0.0;
    float mEnv_ = 0.0f, sEnv_ = 0.0f;
    std::atomic<float> intensity_{1.0f}; // UI 线程写、音频线程读
    std::atomic<bool> enableAutoPan_{false}; // 默认静态模式
};

} // namespace portable_fx
