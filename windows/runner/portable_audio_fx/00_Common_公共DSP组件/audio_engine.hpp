#pragma once
// =============================================================================
// 总控引擎（AudioFxEngine）
//   - 统一持有 7 种音效 + Bypass，支持 intensity（0.0-1.0 强度滑块）；
//   - 预设切换采用 15ms 线性交叉淡变（Crossfade），开关音效绝不产生
//     电流爆音（Click/Pop）；
//   - process() 热路径零堆内存分配：所有 scratch 缓冲在 init() 预分配。
// 纯 C++20，零外部依赖。
// =============================================================================
#include "fx_base.hpp"
#include "protect.hpp"
#include "../01_AtmosStyle_杜比全景音风格/atmos_style.hpp"
#include "../02_Surround71_7.1全景/surround_71.hpp"
#include "../03_Spatial3D_3D全景/spatial_3d.hpp"
#include "../04_BassPlus_低频++/bass_plus.hpp"
#include "../05_TreblePlus_高频++/treble_plus.hpp"
#include "../06_VocalBoost_人声突出/vocal_boost.hpp"
#include "../07_InstrumentBoost_乐器突出/instrument_boost.hpp"
#include <algorithm>
#include <atomic>
#include <cstring>
#include <vector>

namespace portable_fx {

class AudioFxEngine {
public:
    enum Preset {
        kPresetBypass = 0,          // 原声
        kPresetAtmosStyle = 1,      // 杜比全景音风格
        kPresetSurround71 = 2,      // 7.1 全景
        kPresetSpatial3D = 3,       // 3D 全景
        kPresetBassPlus = 4,        // 低频++
        kPresetTreblePlus = 5,      // 高频++
        kPresetVocalBoost = 6,      // 人声突出
        kPresetInstrumentBoost = 7, // 乐器突出
        kPresetCount = 8
    };

    static constexpr int kMaxBlockFrames = 4096;

    AudioFxEngine() { buildEffects(); }
    ~AudioFxEngine() { destroyEffects(); }

    AudioFxEngine(const AudioFxEngine&) = delete;
    AudioFxEngine& operator=(const AudioFxEngine&) = delete;

    void init(double sampleRate) {
        sampleRate_ = sampleRate;
        for (int i = 0; i < kPresetCount; ++i) {
            if (effects_[i]) { effects_[i]->init(sampleRate); effects_[i]->reset(); } // effects_[0]=Bypass 为空
        }
        fadeFramesTotal_ = static_cast<int>(sampleRate * 0.015); // 15ms 交叉淡变
        if (fadeFramesTotal_ < 1) fadeFramesTotal_ = 1;
        scratchA_.assign(static_cast<size_t>(kMaxBlockFrames) * 2, 0.0f);
        scratchB_.assign(static_cast<size_t>(kMaxBlockFrames) * 2, 0.0f);
        current_ = kPresetBypass;
        target_ = kPresetBypass;
        fadeRemaining_ = 0;
        pendingPreset_.store(kPresetBypass, std::memory_order_relaxed);
        pendingIntensity_.store(1.0f, std::memory_order_relaxed);
        presetChanged_.store(false, std::memory_order_relaxed);
    }

    // UI 线程调用：仅通过原子变量更新目标预设/强度与变更标记，
    // 绝不触碰 current_/target_/fadeRemaining_ 等音频线程独占状态。
    void setPreset(int preset, float intensity) {
        if (preset < 0 || preset >= kPresetCount) preset = kPresetBypass;
        pendingPreset_.store(preset, std::memory_order_relaxed);
        pendingIntensity_.store(clamp01(intensity), std::memory_order_relaxed);
        presetChanged_.store(true, std::memory_order_release);
    }

    // 就地处理交织立体声缓冲（热路径：零分配、无锁、无异常）
    void process(float* interleavedStereo, int numFrames) {
        if (numFrames <= 0) return;
        // 音频线程在 process() 头部原子读取 UI 变更，消除对淡变状态的竞争
        if (presetChanged_.exchange(false, std::memory_order_acq_rel)) {
            const int newPreset = pendingPreset_.load(std::memory_order_relaxed);
            const float newIntensity = pendingIntensity_.load(std::memory_order_relaxed);
            intensity_ = newIntensity;
            if (newPreset != target_) {
                current_ = target_;
                target_ = newPreset;
                if (effects_[current_]) effects_[current_]->setIntensity(newIntensity);
                if (effects_[target_]) {
                    effects_[target_]->reset(); // 先清零新预设内部状态
                    effects_[target_]->setIntensity(newIntensity);
                }
                fadeRemaining_ = fadeFramesTotal_; // 再开启 15ms 交叉淡变
            } else if (effects_[target_]) {
                effects_[target_]->setIntensity(newIntensity); // 仅强度滑块变化
            }
        }
        if (fadeRemaining_ <= 0) {
            if (target_ != kPresetBypass) effects_[target_]->process(interleavedStereo, numFrames);
            return;
        }
        // 交叉淡变：新旧预设并行处理同一输入，输出按线性斜坡 t: 0→1 混合
        int done = 0;
        while (done < numFrames && fadeRemaining_ > 0) {
            const int n = std::min(numFrames - done, kMaxBlockFrames);
            const float* src = interleavedStereo + done * 2;
            std::memcpy(scratchA_.data(), src, sizeof(float) * static_cast<size_t>(n) * 2);
            std::memcpy(scratchB_.data(), src, sizeof(float) * static_cast<size_t>(n) * 2);
            if (current_ != kPresetBypass) effects_[current_]->process(scratchA_.data(), n);
            if (target_ != kPresetBypass) effects_[target_]->process(scratchB_.data(), n);
            float* dst = interleavedStereo + done * 2;
            const int elapsed = fadeFramesTotal_ - fadeRemaining_;
            const float invTotal = 1.0f / static_cast<float>(fadeFramesTotal_);
            for (int f = 0; f < n; ++f) {
                const float t = clamp01(static_cast<float>(elapsed + f + 1) * invTotal);
                dst[f * 2 + 0] = (1.0f - t) * scratchA_[f * 2 + 0] + t * scratchB_[f * 2 + 0];
                dst[f * 2 + 1] = (1.0f - t) * scratchA_[f * 2 + 1] + t * scratchB_[f * 2 + 1];
            }
            fadeRemaining_ -= n;
            done += n;
        }
        if (done < numFrames && target_ != kPresetBypass) {
            // 淡变结束，剩余帧直通新预设
            effects_[target_]->process(interleavedStereo + done * 2, numFrames - done);
            fadeRemaining_ = 0;
        }
    }

    int preset() const { return pendingPreset_.load(std::memory_order_relaxed); }

    // 清空全部音效内部状态（混响/延迟线/滤波器尾音），
    // 供播放器切歌或 Seek 时调用
    void reset() {
        for (int i = 0; i < kPresetCount; ++i) {
            if (effects_[i]) effects_[i]->reset();
        }
        fadeRemaining_ = 0;
    }
    const IEffect* effect(int preset) const {
        return (preset >= 0 && preset < kPresetCount) ? effects_[preset] : nullptr;
    }

private:
    void buildEffects() {
        effects_[kPresetBypass] = nullptr; // bypass 直通，无实例
        effects_[kPresetAtmosStyle] = new AtmosStyle();
        effects_[kPresetSurround71] = new Surround71();
        effects_[kPresetSpatial3D] = new Spatial3D();
        effects_[kPresetBassPlus] = new BassPlus();
        effects_[kPresetTreblePlus] = new TreblePlus();
        effects_[kPresetVocalBoost] = new VocalBoost();
        effects_[kPresetInstrumentBoost] = new InstrumentBoost();
    }
    void destroyEffects() {
        for (int i = 0; i < kPresetCount; ++i) {
            delete effects_[i];
            effects_[i] = nullptr;
        }
    }

    IEffect* effects_[kPresetCount] = {};
    std::vector<float> scratchA_, scratchB_; // init() 预分配，热路径零分配
    // UI 线程 → 音频线程的唯一通道（原子）
    std::atomic<int> pendingPreset_{kPresetBypass};
    std::atomic<float> pendingIntensity_{1.0f};
    std::atomic<bool> presetChanged_{false};
    // 以下状态仅音频线程（process）读写，无竞争
    double sampleRate_ = 44100.0;
    int current_ = 0, target_ = 0;
    int fadeFramesTotal_ = 662; // 15ms @44.1kHz
    int fadeRemaining_ = 0;
    float intensity_ = 1.0f;
};

} // namespace portable_fx
