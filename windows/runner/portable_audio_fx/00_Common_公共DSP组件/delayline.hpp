#pragma once
// =============================================================================
// Module 0 - 环形延迟线（DelayLine）
// 预分配最大 100ms 容量的 std::vector<float>，支持线性插值小数延迟读取。
// 延迟采样数在 init(sampleRate) / setDelayMs 中按采样率动态换算。
// 纯 C++20，零外部依赖。
// =============================================================================
#include <algorithm>
#include <vector>
#include <cmath>

namespace portable_fx {

class DelayLine {
public:
    void init(double sampleRate, double maxDelayMs = 100.0) {
        maxLen_ = static_cast<int>(sampleRate * maxDelayMs * 0.001) + 4;
        buf_.assign(static_cast<size_t>(maxLen_), 0.0f);
        idx_ = 0;
        delaySamp_ = 0.0f;
        sr_ = sampleRate;
    }

    // 必须在 init(sampleRate) 之后调用；热路径内不再换算
    void setDelayMs(double delayMs) {
        float d = static_cast<float>(delayMs * 0.001 * sr_);
        if (d < 0.0f) d = 0.0f;
        if (d > static_cast<float>(maxLen_ - 2)) d = static_cast<float>(maxLen_ - 2);
        delaySamp_ = d;
    }

    // 写入并读出（线性插值），热路径零分配
    inline float process(float in) {
        buf_[static_cast<size_t>(idx_)] = in;
        const int di = static_cast<int>(delaySamp_);
        const float frac = delaySamp_ - static_cast<float>(di);
        int r1 = idx_ - di;
        if (r1 < 0) r1 += maxLen_;
        int r2 = r1 - 1;
        if (r2 < 0) r2 += maxLen_;
        float out = buf_[static_cast<size_t>(r1)] * (1.0f - frac) + buf_[static_cast<size_t>(r2)] * frac;
        if (++idx_ >= maxLen_) idx_ = 0;
        return (std::fabs(out) < 1e-20f) ? 0.0f : out;
    }

    // 清零缓冲与写指针（延迟设置保留）
    void reset() {
        std::fill(buf_.begin(), buf_.end(), 0.0f);
        idx_ = 0;
    }

private:
    std::vector<float> buf_;
    int maxLen_ = 0;
    int idx_ = 0;
    float delaySamp_ = 0.0f;
    double sr_ = 44100.0;
};

} // namespace portable_fx
