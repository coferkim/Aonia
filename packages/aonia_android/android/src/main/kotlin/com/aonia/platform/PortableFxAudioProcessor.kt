package com.aonia.platform

import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.AudioProcessor.AudioFormat
import androidx.media3.common.audio.BaseAudioProcessor
import androidx.media3.common.util.UnstableApi
import java.nio.ByteBuffer
import java.nio.ByteOrder

@OptIn(UnstableApi::class)
internal class PortableFxAudioProcessor : BaseAudioProcessor() {
    companion object {
        private const val ENC_PCM_16 = 0
        private const val ENC_FLOAT = 1
        private const val ENC_PCM_24 = 2
        private const val ENC_PCM_32 = 3

        val nativeAvailable: Boolean = try {
            System.loadLibrary("aonia_fx")
            true
        } catch (_: UnsatisfiedLinkError) {
            false
        }
    }

    @Volatile
    private var handle: Long = if (nativeAvailable) nativeCreate() else 0L
    @Volatile
    private var preset: Int = 0
    @Volatile
    private var intensity: Float = 1.0f

    private var inEncoding: Int = ENC_PCM_16
    private var inChannels: Int = 2
    private var bytesPerInputFrame: Int = 4
    private var stagingInput: ByteBuffer? = null

    fun setPreset(preset: Int, intensity: Float) {
        val clamped = intensity.coerceIn(0f, 1f)
        this.preset = preset
        this.intensity = clamped
        val h = handle
        if (h != 0L) nativeSetPreset(h, preset, clamped)
    }

    fun resetEngine() {
        val h = handle
        if (h != 0L) nativeReset(h)
    }

    fun release() {
        val h = handle
        handle = 0L
        if (h != 0L) nativeDestroy(h)
        stagingInput = null
    }

    override fun onConfigure(inputAudioFormat: AudioFormat): AudioFormat {
        val h = handle
        if (h == 0L) return AudioFormat.NOT_SET
        val channels = inputAudioFormat.channelCount
        if (channels != 1 && channels != 2) return AudioFormat.NOT_SET

        val mapped = when (inputAudioFormat.encoding) {
            C.ENCODING_PCM_16BIT -> ENC_PCM_16
            C.ENCODING_PCM_FLOAT -> ENC_FLOAT
            C.ENCODING_PCM_24BIT -> ENC_PCM_24
            C.ENCODING_PCM_32BIT -> ENC_PCM_32
            else -> return AudioFormat.NOT_SET
        }
        val sampleBytes = when (mapped) {
            ENC_PCM_16 -> 2
            ENC_FLOAT -> 4
            ENC_PCM_24 -> 3
            ENC_PCM_32 -> 4
            else -> return AudioFormat.NOT_SET
        }

        inEncoding = mapped
        inChannels = channels
        bytesPerInputFrame = sampleBytes * channels
        nativeInit(h, inputAudioFormat.sampleRate.toDouble())
        nativeSetPreset(h, preset, intensity)
        return AudioFormat(inputAudioFormat.sampleRate, 2, C.ENCODING_PCM_16BIT)
    }

    override fun queueInput(inputBuffer: ByteBuffer) {
        val h = handle
        if (h == 0L) return
        val remaining = inputBuffer.remaining()
        if (remaining <= 0) return
        val frames = remaining / bytesPerInputFrame
        if (frames <= 0) return
        val consumedBytes = frames * bytesPerInputFrame
        val outBytes = frames * 4 // interleaved stereo PCM16

        val out = replaceOutputBuffer(outBytes)
        val source: ByteBuffer
        val sourceOffset: Int
        if (inputBuffer.isDirect) {
            source = inputBuffer
            sourceOffset = inputBuffer.position()
        } else {
            var staging = stagingInput
            if (staging == null || staging.capacity() < consumedBytes) {
                staging = ByteBuffer.allocateDirect(consumedBytes).order(ByteOrder.nativeOrder())
                stagingInput = staging
            }
            staging.clear()
            val prevLimit = inputBuffer.limit()
            inputBuffer.limit(inputBuffer.position() + consumedBytes)
            staging.put(inputBuffer)
            inputBuffer.limit(prevLimit)
            staging.flip()
            source = staging
            sourceOffset = 0
        }

        nativeProcessDirect(
            h,
            source,
            sourceOffset,
            out,
            out.position(),
            frames,
            inChannels,
            inEncoding,
        )

        if (inputBuffer.isDirect) {
            inputBuffer.position(inputBuffer.position() + consumedBytes)
        }
        out.position(out.position() + outBytes)
        out.flip()
    }

    override fun onFlush(streamMetadata: AudioProcessor.StreamMetadata) {
        val h = handle
        if (h != 0L) nativeReset(h)
    }

    override fun onReset() {
        val h = handle
        if (h != 0L) nativeReset(h)
    }

    private external fun nativeCreate(): Long
    private external fun nativeDestroy(ptr: Long)
    private external fun nativeInit(ptr: Long, sampleRate: Double)
    private external fun nativeSetPreset(ptr: Long, preset: Int, intensity: Float)
    private external fun nativeReset(ptr: Long)
    private external fun nativeProcessDirect(
        ptr: Long,
        inputBuffer: ByteBuffer,
        inputOffsetBytes: Int,
        outputBuffer: ByteBuffer,
        outputOffsetBytes: Int,
        numFrames: Int,
        channels: Int,
        encoding: Int,
    )
}
