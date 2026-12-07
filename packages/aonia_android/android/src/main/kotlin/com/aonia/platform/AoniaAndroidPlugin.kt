package com.aonia.platform

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class AoniaAndroidPlugin : FlutterPlugin, ActivityAware, EventChannel.StreamHandler {
    private lateinit var context: Context
    private lateinit var routes: EventChannel
    private lateinit var account: MethodChannel
    private lateinit var network: MethodChannel
    private lateinit var fxChannel: MethodChannel
    private lateinit var fxEvents: EventChannel
    private lateinit var mvChannel: MethodChannel
    private var fxPlayer: AndroidFxPlayer? = null
    private var mvPlayer: AndroidMvPlayer? = null
    private var receiver: BroadcastReceiver? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        account = registerAccountProtection(binding.binaryMessenger)
        routes = EventChannel(binding.binaryMessenger, "aonia/audio-route")
        routes.setStreamHandler(this)
        val player = AndroidFxPlayer(context)
        fxPlayer = player
        fxChannel = MethodChannel(binding.binaryMessenger, "aonia/fx-player")
        fxChannel.setMethodCallHandler(player)
        fxEvents = EventChannel(binding.binaryMessenger, "aonia/fx-player-events")
        fxEvents.setStreamHandler(player)
        mvChannel = MethodChannel(binding.binaryMessenger, "aonia/mv-player")
        val mv = AndroidMvPlayer(mvChannel)
        mvPlayer = mv
        mvChannel.setMethodCallHandler(mv)
        network = MethodChannel(binding.binaryMessenger, "aonia/network")
        network.setMethodCallHandler { call, result ->
            if (call.method != "unmetered") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val manager = context.getSystemService(ConnectivityManager::class.java)
            val active = manager?.activeNetwork?.let { manager.getNetworkCapabilities(it) }
            result.success(active?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true &&
                active.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED))
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        onCancel(null)
        val listener = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (intent.action == AudioManager.ACTION_AUDIO_BECOMING_NOISY) events.success("noisy")
            }
        }
        val filter = IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY)
        if (Build.VERSION.SDK_INT >= 33) context.registerReceiver(listener, filter, Context.RECEIVER_NOT_EXPORTED)
        else @Suppress("DEPRECATION") context.registerReceiver(listener, filter)
        receiver = listener
    }

    override fun onCancel(arguments: Any?) {
        receiver?.let { context.unregisterReceiver(it) }
        receiver = null
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        onCancel(null)
        routes.setStreamHandler(null)
        account.setMethodCallHandler(null)
        network.setMethodCallHandler(null)
        fxChannel.setMethodCallHandler(null)
        fxEvents.setStreamHandler(null)
        mvChannel.setMethodCallHandler(null)
        fxPlayer?.release()
        fxPlayer = null
        mvPlayer?.release()
        mvPlayer = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        mvPlayer?.setActivity(binding.activity)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        mvPlayer?.setActivity(null)
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        mvPlayer?.setActivity(binding.activity)
    }

    override fun onDetachedFromActivity() {
        mvPlayer?.setActivity(null)
    }
}
