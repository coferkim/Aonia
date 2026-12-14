package com.aonia.aonia

import android.app.Activity
import android.content.ContentResolver
import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
import android.provider.MediaStore
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Use a single-photo grant, without retaining access to the user's library. */
internal class PhotoPicker(private val activity: Activity) {
    private var pending: MethodChannel.Result? = null
    private val request = 18948

    @Suppress("DEPRECATION")
    fun pick(reply: MethodChannel.Result) {
        if (pending != null) {
            reply.error("busy", "请先完成当前选图", null)
            return
        }
        pending = reply
        // Try the system action directly so backported pickers can handle it
        // too. If absent, target a gallery rather than the document browser.
        val picker = Intent(MediaStore.ACTION_PICK_IMAGES).setType("image/*")
        val gallery = Intent(Intent.ACTION_PICK).setDataAndType(
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI, "image/*"
        )
        for (intent in listOf(picker, gallery)) {
            try {
                activity.startActivityForResult(intent, request)
                return
            } catch (_: android.content.ActivityNotFoundException) {
                continue
            } catch (_: SecurityException) {
                continue
            }
        }
        pending = null
        reply.error("unavailable", "未找到可用的系统相册", null)
    }

    fun cancel() {
        pending?.success(null)
        pending = null
    }

    fun onResult(code: Int, result: Int, data: Intent?): Boolean {
        if (code != request) return false
        val reply = pending ?: return true
        if (result != Activity.RESULT_OK) {
            cancel()
            return true
        }
        val uri = data?.data ?: data?.clipData?.let { if (it.itemCount > 0) it.getItemAt(0).uri else null }
        if (uri == null || uri.scheme != ContentResolver.SCHEME_CONTENT) {
            pending = null
            reply.error("invalid", "无法读取选中的照片，请换一张重试", null)
            return true
        }
        // Cloud providers may stream slowly or omit a length. Keep the copy
        // bounded and off the UI thread, and pass only a path across Flutter.
        Thread {
            var cache: File? = null
            try {
                val folder = File(activity.cacheDir, "photo-picker").apply { mkdirs() }
                // Recover any orphan left if the app was killed during import.
                val stale = System.currentTimeMillis() - 24L * 60 * 60 * 1000
                folder.listFiles()?.filter { it.lastModified() < stale }?.forEach { it.delete() }
                val file = File.createTempFile("image-", ".tmp", folder)
                cache = file
                val mime = copyImage(uri, file)
                activity.runOnUiThread {
                    if (pending === reply) {
                        pending = null
                        reply.success(mapOf("path" to file.path, "mime" to mime))
                    } else {
                        file.delete()
                    }
                }
            } catch (e: Exception) {
                cache?.delete()
                activity.runOnUiThread {
                    if (pending === reply) {
                        pending = null
                        val message = if (e is InvalidPhoto) e.message else "未能读取照片，请检查存储空间或换一张重试"
                        reply.error("image", message, null)
                    }
                }
            }
        }.start()
        return true
    }

    private class InvalidPhoto(message: String) : Exception(message)

    private fun copyImage(uri: Uri, file: File): String {
        val source = activity.contentResolver.openInputStream(uri) ?: throw InvalidPhoto("无法打开所选照片")
        source.use { input ->
            file.outputStream().use { output ->
                val buffer = ByteArray(64 * 1024)
                var total = 0
                while (true) {
                    val count = input.read(buffer)
                    if (count < 0) break
                    total += count
                    if (total > 20 * 1024 * 1024) throw InvalidPhoto("请选择 20 MB 以内的图片")
                    output.write(buffer, 0, count)
                }
            }
        }
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0 ||
            bounds.outMimeType !in setOf("image/jpeg", "image/png", "image/webp")) {
            throw InvalidPhoto("请选择 JPG、PNG 或 WebP 图片")
        }
        if (bounds.outWidth.toLong() * bounds.outHeight > 64L * 1024 * 1024) {
            throw InvalidPhoto("图片尺寸过大")
        }
        return bounds.outMimeType
    }
}
