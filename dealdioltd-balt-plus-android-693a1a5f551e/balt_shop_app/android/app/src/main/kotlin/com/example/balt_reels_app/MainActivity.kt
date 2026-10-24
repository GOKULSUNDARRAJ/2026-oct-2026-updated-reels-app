package com.example.balt_reels_app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var musicPlayer: MusicPlayer? = null
    private val CHANNEL = "instagram_music_player"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        musicPlayer = MusicPlayer(this)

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
