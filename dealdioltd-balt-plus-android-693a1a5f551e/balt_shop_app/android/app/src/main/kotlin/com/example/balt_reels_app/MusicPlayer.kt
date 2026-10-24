package com.example.balt_reels_app

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer

class MusicPlayer(private val context: Context) {
    private var player: ExoPlayer = ExoPlayer.Builder(context).build()
    private var clipStartMs: Long = 0L
    private var clipDurationMs: Long = 15000L
    private val handler = Handler(Looper.getMainLooper())
    private var isDisposed = false

    private val clipMonitor = object : Runnable {
        override fun run() {
            if (!isDisposed && player.isPlaying) {
                val position = player.currentPosition
                val clipEnd = clipStartMs + clipDurationMs
                if (position >= clipEnd || position < (clipStartMs - 500)) {
                    player.seekTo(clipStartMs)
                }
            }
            if (!isDisposed) {
                handler.postDelayed(this, 35)
            }
        }
    }

    init {
        player.repeatMode = Player.REPEAT_MODE_OFF
        handler.post(clipMonitor)
    }

    fun load(url: String, startMs: Long, durationMs: Long, autoPlay: Boolean = true) {
        clipStartMs = startMs
        clipDurationMs = durationMs
        val uri = if (url.startsWith("/") || url.startsWith("file://")) {
            Uri.parse(if (url.startsWith("file://")) url else "file://$url")
        } else {
            Uri.parse(url)
        }
        val mediaItem = MediaItem.fromUri(uri)
        player.setMediaItem(mediaItem)
        player.prepare()
        player.seekTo(startMs)
        if (autoPlay) {
            player.play()
        }
    }

    fun play() {
        player.play()
    }

    fun pause() {
        player.pause()
    }

    fun seek(positionMs: Long) {
        clipStartMs = positionMs
        player.seekTo(positionMs)
    }

    fun setClip(startMs: Long, durationMs: Long) {
        clipStartMs = startMs
        clipDurationMs = durationMs
        player.seekTo(startMs)
    }

    fun position(): Long {
        return player.currentPosition
    }

    fun duration(): Long {
        val dur = player.duration
        return if (dur > 0) dur else 0L
    }

    fun isPlaying(): Boolean {
        return player.isPlaying
    }

    fun release() {
        isDisposed = true
        handler.removeCallbacks(clipMonitor)
        player.release()
    }
}
