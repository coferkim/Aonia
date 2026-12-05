#pragma once
// =============================================================================
// Module 0 - 数值稳定性与输出保护组件
//   1. 极小值消除（Denormal Protection，abs(x) < 1e-20f 归零）
//   2. 10Hz 直流消除（DC Blocker）
//   3. 分段软限幅器（Soft Limiter，abs(x) > 0.82f 使用 tanh 限幅）
// 纯 C++20，零外部依赖。
// =============================================================================
#include <cmath>
#include <numbers>

namespace portable_fx {

// 极小值消除
inline float killDenormal(float x) {
    return (std::fabs(x) < 1e-20f) ? 0.0f : x;
}

inline float clamp01(float v) {
    return v < 0.0f ? 0.0f : (v > 1.0f ? 1.0f : v);
}

// 10Hz 直流消除器（一阶反馈结构）
class DcBlocker {
public:
    void init(double sampleRate) {
        r_ = 1.0f - static_cast<float>(2.0 * std::numbers::pi * 10.0 / sampleRate);
        x1_ = 0.0f;
        y1_ = 0.0f;
    }
    inline float process(float x) {
        const float y = x - x1_ + r_ * y1_;
        x1_ = x;
        y1_ = y;
        return killDenormal(y);
    }
    void reset() { x1_ = y1_ = 0.0f; }
private:
    float r_ = 0.999f;
    float x1_ = 0.0f, y1_ = 0.0f;
};

// 分段软限幅器：|x| <= 0.82 直通，超出部分用 tanh 平滑压入 [-1, 1]
class SoftLimiter {
public:
    static constexpr float kKnee = 0.82f;
    static inline float process(float x) {
        const float a = std::fabs(x);
        if (a <= kKnee) return x;
        const float sign = (x < 0.0f) ? -1.0f : 1.0f;
        const float head = 1.0f - kKnee; // 0.18
        return sign * (kKnee + head * std::tanh((a - kKnee) / head));
    }
};

} // namespace portable_fx
