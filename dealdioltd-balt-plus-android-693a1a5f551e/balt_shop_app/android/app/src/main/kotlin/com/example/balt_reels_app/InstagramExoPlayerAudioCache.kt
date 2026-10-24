package com.example.balt_reels_app

import android.content.Context
import androidx.annotation.OptIn
import androidx.media3.common.MediaItem
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.datasource.cache.CacheDataSource
import androidx.media3.datasource.cache.LeastRecentlyUsedCacheEvictor
import androidx.media3.datasource.cache.SimpleCache
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import java.io.File

@OptIn(UnstableApi::class)
object InstagramExoPlayerAudioCache {

    private const val MAX_CACHE_BYTES: Long = 100 * 1024 * 1024 // 100 MB max cache limit
    private var simpleCache: SimpleCache? = null

    @Synchronized
    fun getCache(context: Context): SimpleCache {
        if (simpleCache == null) {
            val cacheDir = File(context.cacheDir, "instagram_audio_cache")
            val evictor = LeastRecentlyUsedCacheEvictor(MAX_CACHE_BYTES)
            simpleCache = SimpleCache(cacheDir, evictor)
        }
        return simpleCache!!
    }

    /**
     * Creates an ExoPlayer instance tuned specifically for Instagram/Reels instant playback.
     * Starts playback as soon as 250ms of audio buffer is ready.
     */
    fun createInstantExoPlayer(context: Context): ExoPlayer {
        val loadControl = DefaultLoadControl.Builder()
            .setBufferDurationsMs(
                1000,   // Min buffer before stopping download (1s)
                15000,  // Max buffer limit (15s)
                250,    // Buffer required for initial playback (250ms - INSTANT START!)
                500     // Buffer required after re-buffer (500ms)
            )
            .setPrioritizeTimeOverSizeThresholds(true)
            .build()

        return ExoPlayer.Builder(context)
            .setLoadControl(loadControl)
            .build()
    }

    /**
     * Creates a CacheDataSource.Factory that automatically handles reading from disk cache
     * and writing HTTP range requests in the background.
     */
    fun createCacheDataSourceFactory(context: Context): CacheDataSource.Factory {
        val cache = getCache(context)
        val httpDataSourceFactory = DefaultHttpDataSource.Factory()
            .setAllowCrossProtocolRedirects(true)
            .setConnectTimeoutMs(8000)
            .setReadTimeoutMs(8000)

        return CacheDataSource.Factory()
            .setCache(cache)
            .setUpstreamDataSourceFactory(httpDataSourceFactory)
            .setFlags(CacheDataSource.FLAG_IGNORE_CACHE_ON_ERROR)
    }

    /**
     * Helper to build a ProgressiveMediaSource for a given audio URL using disk cache.
     */
    fun buildMediaSource(context: Context, audioUrl: String): ProgressiveMediaSource {
        val mediaItem = MediaItem.fromUri(audioUrl)
        return ProgressiveMediaSource.Factory(createCacheDataSourceFactory(context))
            .createMediaSource(mediaItem)
    }
}
