#pragma once
// =============================================================================
// Module 0 - 4 阶 Linkwitz-Riley 分频器（LinkwitzRiley4）
// 参考 RANE Linkwitz-Riley 原理：用两级 Q = 0.70710678 的 2 阶 Butterworth
// 滤波器分别串联实现低通与高通分支，分频点处相位对齐且幅频相加为 0 dB。
// 纯 C++20，零外部依赖。
// =============================================================================
#include "biquad.hpp"

namespace portable_fx {

class LinkwitzRiley4 {
public:
    void init(double sampleRate, double crossoverHz) {
        static constexpr double kButterworthQ = 0.70710678;
        lp1_.configure(BQType::LowPass, sampleRate, crossoverHz, kButterworthQ);
        lp2_.configure(BQType::LowPass, sampleRate, crossoverHz, kButterworthQ);
        hp1_.configure(BQType::HighPass, sampleRate, crossoverHz, kButterworthQ);
        hp2_.configure(BQType::HighPass, sampleRate, crossoverHz, kButterworthQ);
    }

    inline float lowpass(float x) { return lp2_.process(lp1_.process(x)); }
    inline float highpass(float x) { return hp2_.process(hp1_.process(x)); }

    void reset() {
        lp1_.reset(); lp2_.reset();
        hp1_.reset(); hp2_.reset();
    }

private:
    Biquad lp1_, lp2_, hp1_, hp2_;
};

} // namespace portable_fx
