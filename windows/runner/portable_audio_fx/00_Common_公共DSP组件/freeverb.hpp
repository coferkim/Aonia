#pragma once
// =============================================================================
// Module 0 - Freeverb 立体声混响器
// 参考 Jezar at Dreampoint 的 Freeverb 算法结构：
//   8 路并联梳状滤波器（Comb，带一阶低通阻尼）
//   基准延迟 1116,1188,1277,1356,1422,1491,1557,1617 samples @ 44.1kHz
//   4 路串联全通滤波器（Allpass）
//   基准延迟 556,441,341,225 samples @ 44.1kHz
//   右声道延迟偏移 +23 samples，并按 sampleRate / 44100.0 等比例缩放。
// 纯 C++20，零外部依赖。
// =============================================================================
#include <algorithm>
#include <array>
#include <vector>
#include <cmath>
#include "protect.hpp"

namespace portable_fx {

namespace detail {

class Comb {
public:
    void allocate(int maxDelay) { buf_.assign(static_cast<size_t>(maxDelay + 1), 0.0f); }
    void set(int delay, float feedback, float damp) {
        delay_ = delay > 1 ? delay : 1;
        feedback_ = feedback;
        damp_ = damp;
        idx_ = 0;
        lpStore_ = 0.0f;
    }
    inline float process(float in) {
        const float out = buf_[static_cast<size_t>(idx_)];
        lpStore_ = killDenormal(out * (1.0f - damp_) + lpStore_ * damp_);
        buf_[static_cast<size_t>(idx_)] = killDenormal(in + feedback_ * lpStore_);
        if (++idx_ >= delay_) idx_ = 0;
        return killDenormal(out);
    }
    void reset() {
        std::fill(buf_.begin(), buf_.end(), 0.0f);
        idx_ = 0;
        lpStore_ = 0.0f;
    }
private:
    std::vector<float> buf_;
    int delay_ = 1, idx_ = 0;
    float feedback_ = 0.0f, damp_ = 0.0f, lpStore_ = 0.0f;
};

class Allpass {
public:
    void allocate(int maxDelay) { buf_.assign(static_cast<size_t>(maxDelay + 1), 0.0f); }
    void set(int delay, float feedback) {
        delay_ = delay > 1 ? delay : 1;
        feedback_ = feedback;
        idx_ = 0;
    }
    inline float process(float in) {
        // 标准全通公式
        const float bufOut = buf_[static_cast<size_t>(idx_)];
        const float out = -in + bufOut;
        buf_[static_cast<size_t>(idx_)] = killDenormal(in + feedback_ * bufOut);
        if (++idx_ >= delay_) idx_ = 0;
        return killDenormal(out);
    }
    void reset() {
        std::fill(buf_.begin(), buf_.end(), 0.0f);
        idx_ = 0;
    }
private:
    std::vector<float> buf_;
    int delay_ = 1, idx_ = 0;
    float feedback_ = 0.5f;
};

} // namespace detail

class Freeverb {
public:
    static constexpr int kNumCombs = 8;
    static constexpr int kNumAllpass = 4;
    static constexpr int kStereoSpread = 23; // 右声道延迟偏移 samples @44.1k

    void init(double sampleRate, float roomSize, float damping) {
        const double scale = sampleRate / 44100.0;
        scale_ = scale;
        roomSize_ = roomSize;
        damping_ = damping;

        static constexpr int kCombTuningsL[kNumCombs] = {1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617};
        static constexpr int kAllpassTunings[kNumAllpass] = {556, 441, 341, 225};

        for (int i = 0; i < kNumCombs; ++i) {
            const int dl = static_cast<int>(kCombTuningsL[i] * scale) + 1;
            const int dr = static_cast<int>((kCombTuningsL[i] + kStereoSpread) * scale) + 1;
            combsL_[i].allocate(dl);
            combsR_[i].allocate(dr);
        }
        for (int i = 0; i < kNumAllpass; ++i) {
            const int dl = static_cast<int>(kAllpassTunings[i] * scale) + 1;
            const int dr = static_cast<int>((kAllpassTunings[i] + kStereoSpread) * scale) + 1;
            apL_[i].allocate(dl);
            apR_[i].allocate(dr);
        }
        updateParams();
    }

    void setParams(float roomSize, float damping) {
        roomSize_ = roomSize;
        damping_ = damping;
        updateParams();
    }

    // 清零全部延迟线缓冲与内部状态
    void reset() {
        for (int i = 0; i < kNumCombs; ++i) {
            combsL_[i].reset();
            combsR_[i].reset();
        }
        for (int i = 0; i < kNumAllpass; ++i) {
            apL_[i].reset();
            apR_[i].reset();
        }
    }

    // 输出纯湿声信号，由调用方按湿声比例混入
    inline void process(float inL, float inR, float& wetL, float& wetR) {
        float accL = 0.0f, accR = 0.0f;
        for (int i = 0; i < kNumCombs; ++i) {
            accL += combsL_[i].process(inL);
            accR += combsR_[i].process(inR);
        }
        accL *= 0.015f;
        accR *= 0.015f;
        for (int i = 0; i < kNumAllpass; ++i) {
            accL = apL_[i].process(accL);
            accR = apR_[i].process(accR);
        }
        wetL = accL;
        wetR = accR;
    }

private:
    void updateParams() {
        static constexpr int kCombTuningsL[kNumCombs] = {1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617};
        static constexpr int kAllpassTunings[kNumAllpass] = {556, 441, 341, 225};
        const double scale = scale_;
        const float feedback = roomSize_ * 0.28f + 0.70f;
        const float damp = damping_ * 0.4f;
        for (int i = 0; i < kNumCombs; ++i) {
            combsL_[i].set(static_cast<int>(kCombTuningsL[i] * scale) + 1, feedback, damp);
            combsR_[i].set(static_cast<int>((kCombTuningsL[i] + kStereoSpread) * scale) + 1, feedback, damp);
        }
        for (int i = 0; i < kNumAllpass; ++i) {
            apL_[i].set(static_cast<int>(kAllpassTunings[i] * scale) + 1, 0.5f);
            apR_[i].set(static_cast<int>((kAllpassTunings[i] + kStereoSpread) * scale) + 1, 0.5f);
        }
    }

    std::array<detail::Comb, kNumCombs> combsL_, combsR_;
    std::array<detail::Allpass, kNumAllpass> apL_, apR_;
    float roomSize_ = 0.5f, damping_ = 0.5f;
    double scale_ = 1.0;
};

} // namespace portable_fx
