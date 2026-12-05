#pragma once
// =============================================================================
// Module 0 - RBJ 双二阶滤波器（Biquad）
// 严格遵循 RBJ Audio-EQ-Cookbook 双线性变换公式，
// 采用 Direct Form II Transposed 结构以降低浮点误差。
// 纯 C++20，零外部依赖。
// =============================================================================
#include <cmath>
#include <numbers>
#include "protect.hpp"

namespace portable_fx {

enum class BQType { LowPass, HighPass, BandPass, Peaking, LowShelf, HighShelf };

class Biquad {
public:
    Biquad() = default;

    // f0: 中心/转折频率(Hz)  q: 品质因数  gainDb: 增益(dB, 仅 Peaking/Shelf 使用)
    // shelfSlope: 货架斜率 S (1.0 = Butterworth 最大平坦)
    void configure(BQType type, double sampleRate, double f0,
                   double q = 0.70710678, double gainDb = 0.0, double shelfSlope = 1.0) {
        const double pi = std::numbers::pi;
        // f0 钳位在 [10 Hz, sampleRate * 0.45]，防止参数越界导致系数不稳定
        double fc = f0;
        if (fc < 10.0) fc = 10.0;
        const double fMax = sampleRate * 0.45;
        if (fc > fMax) fc = fMax;
        const double w0 = 2.0 * pi * fc / sampleRate;
        const double cw = std::cos(w0);
        const double sw = std::sin(w0);
        const double alpha = sw / (2.0 * q);
        const double A = std::pow(10.0, gainDb / 40.0);
        const double sqA = std::sqrt(A);
        const double alphaS = (sw * 0.5) * std::sqrt((A + 1.0 / A) * (1.0 / shelfSlope - 1.0) + 2.0);

        double b0 = 1.0, b1 = 0.0, b2 = 0.0, a0 = 1.0, a1 = 0.0, a2 = 0.0;
        switch (type) {
        case BQType::LowPass:
            b0 = (1.0 - cw) * 0.5; b1 = 1.0 - cw; b2 = b0;
            a0 = 1.0 + alpha;      a1 = -2.0 * cw; a2 = 1.0 - alpha;
            break;
        case BQType::HighPass:
            b0 = (1.0 + cw) * 0.5; b1 = -(1.0 + cw); b2 = b0;
            a0 = 1.0 + alpha;      a1 = -2.0 * cw;   a2 = 1.0 - alpha;
            break;
        case BQType::BandPass: // constant-skirt 带宽通
            b0 = sw * 0.5; b1 = 0.0; b2 = -sw * 0.5;
            a0 = 1.0 + alpha; a1 = -2.0 * cw; a2 = 1.0 - alpha;
            break;
        case BQType::Peaking:
            b0 = 1.0 + alpha * A;  b1 = -2.0 * cw; b2 = 1.0 - alpha * A;
            a0 = 1.0 + alpha / A;  a1 = -2.0 * cw; a2 = 1.0 - alpha / A;
            break;
        case BQType::LowShelf:
            b0 = A * ((A + 1.0) - (A - 1.0) * cw + 2.0 * sqA * alphaS);
            b1 = 2.0 * A * ((A - 1.0) - (A + 1.0) * cw);
            b2 = A * ((A + 1.0) - (A - 1.0) * cw - 2.0 * sqA * alphaS);
            a0 = (A + 1.0) + (A - 1.0) * cw + 2.0 * sqA * alphaS;
            a1 = -2.0 * ((A - 1.0) + (A + 1.0) * cw);
            a2 = (A + 1.0) + (A - 1.0) * cw - 2.0 * sqA * alphaS;
            break;
        case BQType::HighShelf:
            b0 = A * ((A + 1.0) + (A - 1.0) * cw + 2.0 * sqA * alphaS);
            b1 = -2.0 * A * ((A - 1.0) + (A + 1.0) * cw);
            b2 = A * ((A + 1.0) + (A - 1.0) * cw - 2.0 * sqA * alphaS);
            a0 = (A + 1.0) - (A - 1.0) * cw + 2.0 * sqA * alphaS;
            a1 = 2.0 * ((A - 1.0) - (A + 1.0) * cw);
            a2 = (A + 1.0) - (A - 1.0) * cw - 2.0 * sqA * alphaS;
            break;
        }
        const double inv = 1.0 / a0;
        b0_ = static_cast<float>(b0 * inv);
        b1_ = static_cast<float>(b1 * inv);
        b2_ = static_cast<float>(b2 * inv);
        a1_ = static_cast<float>(a1 * inv);
        a2_ = static_cast<float>(a2 * inv);
        reset();
    }

    void reset() { z1_ = z2_ = 0.0f; }

    // Direct Form II Transposed 热路径（无分配、无锁、无异常）
    inline float process(float x) {
        const float y = b0_ * x + z1_;
        z1_ = killDenormal(b1_ * x - a1_ * y + z2_);
        z2_ = killDenormal(b2_ * x - a2_ * y);
        return killDenormal(y);
    }

private:
    float b0_ = 1.0f, b1_ = 0.0f, b2_ = 0.0f, a1_ = 0.0f, a2_ = 0.0f;
    float z1_ = 0.0f, z2_ = 0.0f;
};

} // namespace portable_fx
