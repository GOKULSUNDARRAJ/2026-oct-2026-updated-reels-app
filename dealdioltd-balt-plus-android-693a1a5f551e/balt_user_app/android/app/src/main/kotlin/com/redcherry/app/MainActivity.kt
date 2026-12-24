package com.redcherry.app

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Address
import android.location.Geocoder
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.renderer.FlutterRenderer
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : FlutterActivity() {
    private var musicPlayer: MusicPlayer? = null
    private val CHANNEL = "instagram_music_player"
    private val LOCATION_CHANNEL = "balt_device_location"
    private var locationChannel: MethodChannel? = null
    private var locationListener: LocationListener? = null
    private var wantsLocationUpdates: Boolean = false
    private val mainHandler = Handler(Looper.getMainLooper())
    private val geoExecutor = Executors.newSingleThreadExecutor()

    private fun hasLocationPermission(): Boolean {
        val hasFine = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        val hasCoarse = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_COARSE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        return hasFine || hasCoarse
    }

    private fun getBestLastKnownLocation(lm: LocationManager): Location? {
        val providers = try {
            lm.getProviders(true)
        } catch (_: Exception) {
            emptyList()
        }
        var best: Location? = null
        for (provider in providers) {
            val loc = try {
                lm.getLastKnownLocation(provider)
            } catch (_: SecurityException) {
                null
            } ?: continue
            if (loc.latitude == 0.0 && loc.longitude == 0.0) continue
            if (best == null ||
                loc.time > best.time + 120_000L ||
                (loc.time >= best.time - 120_000L && loc.accuracy < best.accuracy)
            ) {
                best = loc
            }
        }
        return best
    }

    private fun isNoiseLocationToken(raw: String?): Boolean {
        val s = raw?.trim() ?: return true
        if (s.isEmpty() || s.length < 2) return true
        val lower = s.lowercase(Locale.ROOT)
        if (lower.startsWith("unnamed") || lower == "null") return true
        // Skip Google Plus Codes (e.g. 363F+396)
        if (Regex("^[A-Za-z0-9]{4,8}\\+[A-Za-z0-9]{2,4}$").matches(s)) return true
        // Skip pure house/building numbers or postal codes (e.g. 12, 45/2, No 14, 600024)
        if (Regex("^(no\\.?\\s*)?[0-9\\-/\\s]+[a-zA-Z]?$").matches(s)) return true
        return false
    }

    private fun extractExactArea(address: Address?): String? {
        if (address == null) return null
        val subLocality = address.subLocality?.trim()?.takeUnless { isNoiseLocationToken(it) }
        val locality = address.locality?.trim()?.takeUnless { isNoiseLocationToken(it) }
        val thoroughfare = address.thoroughfare?.trim()?.takeUnless { isNoiseLocationToken(it) }
        val featureName = address.featureName?.trim()?.takeUnless { isNoiseLocationToken(it) }
        val fullLine = try { address.getAddressLine(0)?.trim() } catch (_: Exception) { null }

        // Parse comma-separated segments from Google Geocoder's full formatted address
        val segments = fullLine
            ?.split(",")
            ?.map { it.trim() }
            ?.filter { !isNoiseLocationToken(it) }
            ?: emptyList()

        // Try to find a more specific neighborhood right before subLocality (e.g. "Trustpuram" before "Kodambakkam")
        if (subLocality != null) {
            val subIdx = segments.indexOfFirst { it.equals(subLocality, ignoreCase = true) }
            if (subIdx > 0) {
                val prev = segments[subIdx - 1]
                val isStreetLike = Regex("\\b(st|street|rd|road|ave|avenue|ln|lane|cross|block|floor|flat|apt|plot|door)\\b", RegexOption.IGNORE_CASE).containsMatchIn(prev)
                if (!isStreetLike &&
                    !prev.equals(subLocality, ignoreCase = true) &&
                    !prev.equals(locality ?: "", ignoreCase = true) &&
                    prev.length <= 28
                ) {
                    val combined = "$prev, $subLocality"
                    return if (combined.length <= 32) combined else prev
                }
            }
            if (!subLocality.equals(locality ?: "", ignoreCase = true)) {
                return subLocality
            }
        }

        // If subLocality wasn't distinct, check the segment immediately before locality (city) in addressLine(0)
        if (locality != null) {
            val locIdx = segments.indexOfFirst { it.equals(locality, ignoreCase = true) }
            if (locIdx > 0) {
                val prev = segments[locIdx - 1]
                if (!prev.equals(locality, ignoreCase = true) && prev.length <= 30) {
                    return prev
                }
            }
        }

        return subLocality ?: thoroughfare ?: featureName ?: locality ?: address.subAdminArea?.trim() ?: address.adminArea?.trim()
    }

    private fun extractAddressPayload(loc: Location, address: Address?): Map<String, Any?> {
        val exactArea = extractExactArea(address)
        val subLocality = address?.subLocality?.trim()?.takeIf { it.isNotEmpty() }
        val thoroughfare = address?.thoroughfare?.trim()?.takeIf { it.isNotEmpty() }
        val city = listOf(
            address?.locality,
            address?.subAdminArea,
            address?.subLocality,
            address?.adminArea
        ).firstOrNull { !it.isNullOrBlank() }?.trim()
        val region = address?.adminArea?.trim()?.takeIf { it.isNotEmpty() }
        val country = address?.countryName?.trim()?.takeIf { it.isNotEmpty() }
        val fullAddress = try {
            address?.getAddressLine(0)?.trim()?.takeIf { it.isNotEmpty() }
        } catch (_: Exception) {
            null
        }
        android.util.Log.d(
            "BaltLocation",
            "Geocode (${loc.latitude}, ${loc.longitude}): exactArea=$exactArea | subLocality=$subLocality | thoroughfare=$thoroughfare | city=$city | full=$fullAddress"
        )
        return mapOf(
            "lat" to loc.latitude,
            "lng" to loc.longitude,
            "area" to (exactArea ?: city),
            "subLocality" to subLocality,
            "thoroughfare" to thoroughfare,
            "city" to city,
            "region" to region,
            "country" to country,
            "fullAddress" to fullAddress,
            "accuracy" to loc.accuracy.toDouble(),
            "time" to loc.time
        )
    }

    private fun resolveLocationPayload(loc: Location, onDone: (Map<String, Any?>) -> Unit) {
        if (!Geocoder.isPresent()) {
            mainHandler.post { onDone(extractAddressPayload(loc, null)) }
            return
        }
        val geocoder = Geocoder(this, Locale.getDefault())
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            try {
                geocoder.getFromLocation(loc.latitude, loc.longitude, 1, object : Geocoder.GeocodeListener {
                    override fun onGeocode(addresses: MutableList<Address>) {
                        mainHandler.post { onDone(extractAddressPayload(loc, addresses.firstOrNull())) }
                    }

                    override fun onError(errorMessage: String?) {
                        mainHandler.post { onDone(extractAddressPayload(loc, null)) }
                    }
                })
            } catch (_: Exception) {
                mainHandler.post { onDone(extractAddressPayload(loc, null)) }
            }
        } else {
            geoExecutor.execute {
                val addr = try {
                    @Suppress("DEPRECATION")
                    geocoder.getFromLocation(loc.latitude, loc.longitude, 1)?.firstOrNull()
                } catch (_: Exception) {
                    null
                }
                mainHandler.post { onDone(extractAddressPayload(loc, addr)) }
            }
        }
    }

    private fun pickFreshProvider(lm: LocationManager): String? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            try {
                if (lm.isProviderEnabled(LocationManager.FUSED_PROVIDER)) {
                    return LocationManager.FUSED_PROVIDER
                }
            } catch (_: Exception) {
            }
        }
        return when {
            runCatching { lm.isProviderEnabled(LocationManager.GPS_PROVIDER) }.getOrDefault(false) ->
                LocationManager.GPS_PROVIDER
            runCatching { lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER) }.getOrDefault(false) ->
                LocationManager.NETWORK_PROVIDER
            else -> null
        }
    }

    private fun fetchCurrentLocation(forceFresh: Boolean, result: MethodChannel.Result) {
        if (!hasLocationPermission()) {
            result.success(null)
            return
        }
        val lm = try {
            getSystemService(Context.LOCATION_SERVICE) as LocationManager
        } catch (_: Exception) {
            result.success(null)
            return
        }

        val cached = getBestLastKnownLocation(lm)
        val cachedAgeMs = if (cached != null) System.currentTimeMillis() - cached.time else Long.MAX_VALUE
        if (!forceFresh || (cached != null && cachedAgeMs in 0..30_000L && cached.accuracy <= 100f)) {
            if (cached != null) {
                resolveLocationPayload(cached) { payload -> result.success(payload) }
            } else {
                result.success(null)
            }
            return
        }

        val provider = pickFreshProvider(lm)
        if (provider == null) {
            if (cached != null) {
                resolveLocationPayload(cached) { payload -> result.success(payload) }
            } else {
                result.success(null)
            }
            return
        }

        val replied = AtomicBoolean(false)
        val cancellationSignal = CancellationSignal()
        var legacyListener: LocationListener? = null

        fun finishWith(loc: Location?) {
            if (!replied.compareAndSet(false, true)) return
            legacyListener?.let {
                try {
                    lm.removeUpdates(it)
                } catch (_: Exception) {
                }
            }
            val finalLoc = if (loc != null && (loc.latitude != 0.0 || loc.longitude != 0.0)) loc else cached
            if (finalLoc != null) {
                resolveLocationPayload(finalLoc) { payload -> result.success(payload) }
            } else {
                result.success(null)
            }
        }

        val timeoutRunnable = Runnable {
            try {
                cancellationSignal.cancel()
            } catch (_: Exception) {
            }
            finishWith(null)
        }
        mainHandler.postDelayed(timeoutRunnable, 4500L)

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                lm.getCurrentLocation(provider, cancellationSignal, mainExecutor) { loc ->
                    mainHandler.removeCallbacks(timeoutRunnable)
                    finishWith(loc)
                }
            } else {
                val listener = object : LocationListener {
                    override fun onLocationChanged(location: Location) {
                        mainHandler.removeCallbacks(timeoutRunnable)
                        finishWith(location)
                    }

                    @Deprecated("Deprecated in Java")
                    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
                    override fun onProviderEnabled(provider: String) {}
                    override fun onProviderDisabled(provider: String) {}
                }
                legacyListener = listener
                @Suppress("DEPRECATION")
                lm.requestSingleUpdate(provider, listener, Looper.getMainLooper())
            }
        } catch (_: Exception) {
            mainHandler.removeCallbacks(timeoutRunnable)
            finishWith(null)
        }
    }

    private fun startForegroundLocationUpdates() {
        if (!hasLocationPermission()) return
        stopForegroundLocationUpdates()
        val lm = try {
            getSystemService(Context.LOCATION_SERVICE) as LocationManager
        } catch (_: Exception) {
            return
        }
        val listener = object : LocationListener {
            override fun onLocationChanged(location: Location) {
                if (location.latitude == 0.0 && location.longitude == 0.0) return
                resolveLocationPayload(location) { payload ->
                    try {
                        locationChannel?.invokeMethod("onLocationChanged", payload)
                    } catch (_: Exception) {
                    }
                }
            }

            @Deprecated("Deprecated in Java")
            override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
            override fun onProviderEnabled(provider: String) {}
            override fun onProviderDisabled(provider: String) {}
        }
        locationListener = listener

        val providersToWatch = mutableListOf<String>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            runCatching {
                if (lm.isProviderEnabled(LocationManager.FUSED_PROVIDER)) {
                    providersToWatch.add(LocationManager.FUSED_PROVIDER)
                }
            }
        }
        if (providersToWatch.isEmpty()) {
            if (runCatching { lm.isProviderEnabled(LocationManager.GPS_PROVIDER) }.getOrDefault(false)) {
                providersToWatch.add(LocationManager.GPS_PROVIDER)
            }
            if (runCatching { lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER) }.getOrDefault(false)) {
                providersToWatch.add(LocationManager.NETWORK_PROVIDER)
            }
        }

        for (p in providersToWatch) {
            try {
                // Lightweight foreground listener: updates when user moves >= 150m (min 10s)
                lm.requestLocationUpdates(p, 10_000L, 150f, listener, Looper.getMainLooper())
            } catch (_: Exception) {
            }
        }
    }

    private fun stopForegroundLocationUpdates() {
        val listener = locationListener ?: return
        locationListener = null
        try {
            val lm = getSystemService(Context.LOCATION_SERVICE) as LocationManager
            lm.removeUpdates(listener)
        } catch (_: Exception) {
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Bypass ImageReader/AHardwareBuffer stride corruption on Xiaomi/Redmi/MediaTek GPUs
        // by routing video_player SurfaceProducer through OpenGL ES SurfaceTexture.
        FlutterRenderer.debugForceSurfaceProducerGlTextures = true
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        FlutterRenderer.debugForceSurfaceProducerGlTextures = true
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

        locationChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LOCATION_CHANNEL)
        locationChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getCurrentLocation" -> fetchCurrentLocation(forceFresh = true, result = result)
                "getLastKnownLocation" -> fetchCurrentLocation(forceFresh = false, result = result)
                "reverseGeocode" -> {
                    val lat = (call.argument<Number>("lat"))?.toDouble()
                    val lng = (call.argument<Number>("lng"))?.toDouble()
                    if (lat == null || lng == null || (lat == 0.0 && lng == 0.0)) {
                        result.success(null)
                    } else {
                        val loc = Location("manual").apply {
                            latitude = lat
                            longitude = lng
                        }
                        resolveLocationPayload(loc) { payload -> result.success(payload) }
                    }
                }
                "startLocationUpdates" -> {
                    wantsLocationUpdates = true
                    startForegroundLocationUpdates()
                    result.success(true)
                }
                "stopLocationUpdates" -> {
                    wantsLocationUpdates = false
                    stopForegroundLocationUpdates()
                    result.success(true)
                }
                else -> result.notImplemented()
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

    override fun onResume() {
        super.onResume()
        if (wantsLocationUpdates && hasLocationPermission()) {
            startForegroundLocationUpdates()
        }
    }

    override fun onPause() {
        stopForegroundLocationUpdates()
        super.onPause()
    }

    override fun onDestroy() {
        wantsLocationUpdates = false
        stopForegroundLocationUpdates()
        geoExecutor.shutdownNow()
        musicPlayer?.release()
        musicPlayer = null
        super.onDestroy()
    }
}
