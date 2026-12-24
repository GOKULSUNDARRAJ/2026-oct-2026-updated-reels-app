package com.cherryshop.app

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private var musicPlayer: MusicPlayer? = null
    private val CHANNEL = "instagram_music_player"
    private val LOCATION_CHANNEL = "balt_device_location"
    private val SHARE_INTENT_CHANNEL = "cherry_shop_share_intent"
    private var shareChannel: MethodChannel? = null
    private var pendingSharedPayload: Map<String, String>? = null

    private fun extractSharedPayload(intent: Intent?, onReady: (Map<String, String>?) -> Unit) {
        if (intent == null) {
            onReady(null)
            return
        }
        if (intent.action == Intent.ACTION_VIEW) {
            val data = intent.data
            if (data != null && data.scheme == "baltreels" && data.host == "instagram-connected") {
                onReady(
                    mapOf(
                        "type" to "oauth_callback",
                        "status" to (data.getQueryParameter("status") ?: ""),
                        "username" to (data.getQueryParameter("username") ?: "")
                    )
                )
                return
            }
            onReady(null)
            return
        }
        if (intent.action != Intent.ACTION_SEND) {
            onReady(null)
            return
        }
        val mime = intent.type ?: ""
        val extraText = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim() ?: ""

        if (mime.startsWith("video/")) {
            val streamUri: Uri? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra(Intent.EXTRA_STREAM)
            }
            if (streamUri != null) {
                Thread {
                    val copiedPath = copyUriToCache(streamUri)
                    Handler(Looper.getMainLooper()).post {
                        if (copiedPath != null) {
                            onReady(mapOf("type" to "video", "path" to copiedPath, "text" to extraText))
                        } else if (extraText.isNotEmpty()) {
                            onReady(mapOf("type" to "text", "text" to extraText))
                        } else {
                            onReady(null)
                        }
                    }
                }.start()
                return
            }
        }

        if (extraText.isNotEmpty()) {
            onReady(mapOf("type" to "text", "text" to extraText))
        } else {
            onReady(null)
        }
    }

    private fun copyUriToCache(uri: Uri): String? {
        return try {
            val outFile = File(cacheDir, "shared_ig_reel_${System.currentTimeMillis()}.mp4")
            contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(outFile).use { output ->
                    input.copyTo(output)
                }
            }
            if (outFile.exists() && outFile.length() > 1024) outFile.absolutePath else null
        } catch (_: Exception) {
            null
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        extractSharedPayload(intent) { payload ->
            if (payload != null) {
                pendingSharedPayload = payload
                shareChannel?.invokeMethod("onSharedPayload", payload)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        musicPlayer = MusicPlayer(this)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "balt_app_info").setMethodCallHandler { call, result ->
            if (call.method == "getBuildNumber") {
                try {
                    val info = packageManager.getPackageInfo(packageName, 0)
                    val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode else @Suppress("DEPRECATION") info.versionCode.toLong()
                    result.success(code.toInt())
                } catch (_: Exception) {
                    result.success(null)
                }
            } else {
                result.notImplemented()
            }
        }

        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_INTENT_CHANNEL)
        shareChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialSharedPayload" -> {
                    val cached = pendingSharedPayload
                    if (cached != null) {
                        pendingSharedPayload = null
                        result.success(cached)
                    } else {
                        extractSharedPayload(intent) { payload ->
                            if (payload != null) {
                                // Clear action so re-opening doesn't re-import the same share
                                intent?.action = Intent.ACTION_MAIN
                            }
                            result.success(payload)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LOCATION_CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "getLastKnownLocation") {
                val hasFine = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
                val hasCoarse = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
                if (!hasFine && !hasCoarse) {
                    result.success(null)
                    return@setMethodCallHandler
                }
                try {
                    val lm = getSystemService(Context.LOCATION_SERVICE) as LocationManager
                    val providers = lm.getProviders(true)
                    var best: Location? = null
                    for (provider in providers) {
                        val loc = try { lm.getLastKnownLocation(provider) } catch (_: SecurityException) { null } ?: continue
                        if (best == null || loc.time > best.time + 120_000L || (loc.time >= best.time - 120_000L && loc.accuracy < best.accuracy)) {
                            best = loc
                        }
                    }
                    if (best != null && (best.latitude != 0.0 || best.longitude != 0.0)) {
                        result.success(mapOf("lat" to best.latitude, "lng" to best.longitude))
                    } else {
                        result.success(null)
                    }
                } catch (_: Exception) {
                    result.success(null)
                }
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            val player = musicPlayer
            if (player == null) {
                result.error("NOT_INITIALIZED", "Player not initialized", null)
                return@setMethodCallHandler
            }

            when (call.method) {
                "load" -> {
                    val url = call.argument<String>("url") ?: ""
                    val start = (call.argument<Number>("startMs"))?.toLong() ?: 0L
                    val duration = (call.argument<Number>("durationMs"))?.toLong() ?: 15000L
                    val autoPlay = call.argument<Boolean>("autoPlay") ?: true
                    player.load(url, start, duration, autoPlay)
                    result.success(true)
                }
                "play" -> {
                    player.play()
                    result.success(true)
                }
                "pause" -> {
                    player.pause()
                    result.success(true)
                }
                "seek" -> {
                    val position = (call.argument<Number>("positionMs"))?.toLong() ?: 0L
                    player.seek(position)
                    result.success(true)
                }
                "setClip" -> {
                    val start = (call.argument<Number>("startMs"))?.toLong() ?: 0L
                    val duration = (call.argument<Number>("durationMs"))?.toLong() ?: 15000L
                    player.setClip(start, duration)
                    result.success(true)
                }
                "position" -> {
                    result.success(player.position())
                }
                "duration" -> {
                    result.success(player.duration())
                }
                "isPlaying" -> {
                    result.success(player.isPlaying())
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onDestroy() {
        musicPlayer?.release()
        musicPlayer = null
        super.onDestroy()
    }
}
