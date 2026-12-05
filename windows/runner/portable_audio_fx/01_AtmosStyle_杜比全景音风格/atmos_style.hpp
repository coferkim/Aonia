#pragma once
// =============================================================================
// 音效 1：杜比全景音风格（AtmosStyle）
// 目标：在普通 2.0 立体声上模拟杜比全景声的沉浸包围感与高度感。
// 算法（按文档规范）：
//   1. LinkwitzRiley4 在 120Hz 分频（L/R 各自独立实例），<120Hz 合并单声道居中 +
//      90Hz Low-Shelf (+3.0dB, S=0.75) 稳固低音下潜；
//   2. >120Hz 拆解 Mid/Side，Side 展宽 1.0x ~ 1.32x（随 intensity）；
//   3. 中高频叠加 7400Hz Peaking (Q=2.2, 0~+3.5dB) 模拟耳廓仰角高度反射；
//   4. Freeverb (roomSize=0.62, damping=0.40) 湿声比例 0 ~ 16%（随 intensity）；
//   5. 输出端 10kHz High-Shelf (0 ~ +2.5dB) 提亮空气感 + 软限幅器。
// 规范：低频与中高频使用独立滤波器实例（不共用状态）；L/R 分频器状态独立；
//       intensity 只缩放各效果量，末端不再做干湿交叉（避免与 LR4 分频器
//       在 120Hz 附近产生相位抵消）；process() 内零内存分配。
// =============================================================================
#include <atomic>

#include "../00_Common_公共DSP组件/fx_base.hpp"
#include "../00_Common_公共DSP组件/biquad.hpp"
#include "../00_Common_公共DSP组件/linkwitz_riley.hpp"
#include "../00_Common_公共DSP组件/freeverb.hpp"
#include "../00_Common_公共DSP组件/protect.hpp"

namespace portable_fx {

class AtmosStyle final : public IEffect {
public:
    void init(double sampleRate) override {
        // 左右声道分频器独立，避免共用延迟/积分状态造成声道串扰
        xoverL_.init(sampleRate, 120.0);
        xoverR_.init(sampleRate, 120.0);
        // 低频支路：90Hz Low-Shelf +3.0dB S=0.75（单声道低频，独立实例）
        lowShelf_.configure(BQType::LowShelf, sampleRate, 90.0, 0.70710678, 3.0, 0.75);
        // 中高频支路：耳廓仰角共振峰（Mid 与 Side 各用独立实例）
        elevMid_.configure(BQType::Peaking, sampleRate, 7400.0, 2.2, 3.5);
        elevSide_.configure(BQType::Peaking, sampleRate, 7400.0, 2.2, 3.5);
        // 空气感提升（左右声道独立实例）
        airL_.configure(BQType::HighShelf, sampleRate, 10000.0, 0.70710678, 2.5, 0.7);
        airR_.configure(BQType::HighShelf, sampleRate, 10000.0, 0.70710678, 2.5, 0.7);
        verb_.init(sampleRate, 0.62f, 0.40f);
        dcL_.init(sampleRate);
        dcR_.init(sampleRate);
    }

    void setIntensity(float intensity) override {
        // 音频线程只做原子读取；此处不重算系数、不重置滤波器状态。
        intensity_.store(clamp01(intensity), std::memory_order_relaxed);
    }

    void reset() override {
        xoverL_.reset();
        xoverR_.reset();
        lowShelf_.reset();
        elevMid_.reset();
        elevSide_.reset();
        airL_.reset();
        airR_.reset();
        verb_.reset();
        dcL_.reset();
        dcR_.reset();
    }

    void process(float* buf, int numFrames) override {
        const float k = intensity_.load(std::memory_order_relaxed);
        const float sideWidth = 1.0f + 0.32f * k;
        const float wetMix = 0.16f * k;
        for (int i = 0; i < numFrames; ++i) {
            const float dryL = buf[2 * i + 0];
            const float dryR = buf[2 * i + 1];

            // 1) 120Hz LR4 分频（左右声道各自独立状态）
            const float lowL = xoverL_.lowpass(dryL);
            const float lowR = xoverR_.lowpass(dryR);
            const float hiL = xoverL_.highpass(dryL);
            const float hiR = xoverR_.highpass(dryR);

            // 超低频合并为单声道居中 + 90Hz 低架增强（增益量随 k 缩放）
            const float lowM = 0.5f * (lowL + lowR);
            const float lowShelfOut = lowShelf_.process(lowM);
            const float lowOut = lowM + k * (lowShelfOut - lowM);

            // 2) M/S 分离，Side 展宽随 k 从 1.0x 到 1.32x
            float mid = 0.5f * (hiL + hiR);
            float side = 0.5f * (hiL - hiR) * sideWidth;

            // 3) 7400Hz 耳廓仰角共振峰（独立实例，效果量随 k 缩放）
            const float elevM = elevMid_.process(mid);
            mid += k * (elevM - mid);
            const float elevS = elevSide_.process(side);
            side += k * (elevS - side);

            // 重建 >120Hz + 低频居中
            float pL = lowOut + (mid + side);
            float pR = lowOut + (mid - side);

            // 4) Freeverb 湿声混入（0.16 * k）
            float wetL, wetR;
            verb_.process(pL, pR, wetL, wetR);
            pL += wetMix * wetL;
            pR += wetMix * wetR;

            // 5) 10kHz High-Shelf 空气感（效果量随 k 缩放）+ 直流消除 + 软限幅
            const float airOutL = airL_.process(pL);
            const float airOutR = airR_.process(pR);
            pL = SoftLimiter::process(dcL_.process(pL + k * (airOutL - pL)));
            pR = SoftLimiter::process(dcR_.process(pR + k * (airOutR - pR)));

            // 末端不再与 dry 做干湿交叉，避免 120Hz 附近的相位抵消
            buf[2 * i + 0] = killDenormal(pL);
            buf[2 * i + 1] = killDenormal(pR);
        }
    }

    const char* name() const override { return "AtmosStyle"; }

private:
    LinkwitzRiley4 xoverL_, xoverR_;
    Biquad lowShelf_, elevMid_, elevSide_, airL_, airR_;
    Freeverb verb_;
    DcBlocker dcL_, dcR_;
    std::atomic<float> intensity_{1.0f};
};

} // namespace portable_fx
