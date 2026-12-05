#pragma once
// =============================================================================
// Module 0 - 音效模块统一接口（IEffect）
// 输入输出格式：32-bit float 立体声交织 PCM
//   float* interleavedStereo，长度 numFrames * 2，范围 [-1.0f, 1.0f]
// 实时音频安全：process() 热路径内严禁 new/malloc、文件 I/O、锁或异常；
//   所有缓冲区必须在 init(sampleRate) 中预分配。
// 纯 C++20，零外部依赖，全部位于 namespace portable_fx。
// =============================================================================

namespace portable_fx {

class IEffect {
public:
    virtual ~IEffect() = default;

    // 预分配全部缓冲区并按采样率换算滤波器系数
    virtual void init(double sampleRate) = 0;

    // 强度滑块 0.0 - 1.0（干/湿或效果量线性插值）
    virtual void setIntensity(float intensity) = 0;

    // 就地处理交织立体声缓冲（热路径，零分配）
    virtual void process(float* interleavedStereo, int numFrames) = 0;

    // 清零全部内部滤波器/延迟线状态（预设切换前由音频线程调用）
    virtual void reset() = 0;

    virtual const char* name() const = 0;
};

} // namespace portable_fx
