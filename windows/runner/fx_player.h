#pragma once
// =============================================================================
// fx_player —— Windows 实时音效播放引擎（C ABI，供 Dart dart:ffi 调用）
// 管线：MediaFoundation 解码（URL/本地文件）→ portable_audio_fx 实时处理
//       → WASAPI 共享模式事件驱动输出。
// 状态：0=停止 1=播放 2=暂停 3=播完
// =============================================================================

#if defined(_WIN32)
#define AEFX_API __declspec(dllexport)
#else
#define AEFX_API
#endif

#ifdef __cplusplus
extern "C" {
#endif

// 打开并播放音频源（本地路径或 http/https URL）。
// 同步等待解码器与输出设备就绪（最多 timeoutMs 毫秒）。
// 返回 0=成功，1=超时仍在打开，负数=失败。
AEFX_API int aefx_play(const wchar_t* source, int timeoutMs);
AEFX_API void aefx_pause(void);
AEFX_API void aefx_resume(void);
AEFX_API void aefx_stop(void);
AEFX_API void aefx_seek_ms(double milliseconds);
AEFX_API void aefx_set_volume(double value);
AEFX_API void aefx_set_rate(double rate);
AEFX_API int aefx_state(void);
AEFX_API double aefx_position_ms(void);
AEFX_API double aefx_duration_ms(void);

// 切换音效预设：0=原声 1=杜比全景音风格 2=7.1全景 3=3D全景
//               4=低频++ 5=高频++ 6=人声突出 7=乐器突出
AEFX_API void aefx_set_preset(int preset, double intensity);
// 清空音效内部状态（切歌/Seek 时防爆音串音）
AEFX_API void aefx_reset_fx(void);

#ifdef __cplusplus
}
#endif
