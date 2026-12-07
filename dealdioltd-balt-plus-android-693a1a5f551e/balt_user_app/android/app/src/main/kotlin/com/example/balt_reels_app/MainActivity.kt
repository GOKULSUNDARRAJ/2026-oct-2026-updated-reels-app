package com.example.balt_reels_app

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var musicPlayer: MusicPlayer? = null
    private val CHANNEL = "instagram_music_player"
    private val LOCATION_CHANNEL = "balt_device_location"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        musicPlayer = MusicPlayer(this)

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
