package io.github.ddjian.seebo

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.MethodChannel

/** 前台单次粗定位。设备坐标只交给本地城市匹配，不记录、不落盘。 */
internal class CityLocation(private val activity: Activity) : LocationListener {
    companion object {
        const val REQUEST = 0x5342
        private const val PERMISSION = Manifest.permission.ACCESS_COARSE_LOCATION
    }

    private val manager = activity.getSystemService(LocationManager::class.java)
    private val handler = Handler(Looper.getMainLooper())
    private val timeout = Runnable { finish("timeout") }
    private var pending: MethodChannel.Result? = null
    private var listening = false

    fun request(result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", null, null)
            return
        }
        pending = result
        if (activity.checkSelfPermission(PERMISSION) != PackageManager.PERMISSION_GRANTED) {
            activity.requestPermissions(arrayOf(PERMISSION), REQUEST)
        } else {
            onPermissionResult(true)
        }
    }

    @Suppress("MissingPermission", "DEPRECATION")
    fun onPermissionResult(granted: Boolean) {
        if (pending == null) return
        if (!granted) return finish("denied")
        val service = manager ?: return finish("unavailable")
        try {
            if (Build.VERSION.SDK_INT >= 28 && !service.isLocationEnabled) return finish("disabled")
            val providers = service.getProviders(true).filter {
                it == LocationManager.NETWORK_PROVIDER || it == "fused"
            }
            if (providers.isEmpty()) return finish("disabled")
            val recent = providers.mapNotNull { service.getLastKnownLocation(it) }
                .maxByOrNull { it.elapsedRealtimeNanos }
            if (recent != null && fresh(recent)) return finish(null, recent)
            for (provider in providers) {
                service.requestLocationUpdates(provider, 0L, 0f, this, Looper.getMainLooper())
                listening = true
            }
            handler.postDelayed(timeout, 12000)
        } catch (_: SecurityException) {
            finish("denied")
        } catch (_: RuntimeException) {
            finish("unavailable")
        }
    }

    private fun fresh(location: Location): Boolean =
        SystemClock.elapsedRealtimeNanos() - location.elapsedRealtimeNanos in 0L..300_000_000_000L

    override fun onLocationChanged(location: Location) {
        if (listening && fresh(location)) finish(null, location)
    }

    override fun onProviderDisabled(provider: String) {}
    override fun onProviderEnabled(provider: String) {}
    @Deprecated("Unused before Android Q")
    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}

    fun cancel() = finish("cancelled")

    private fun finish(error: String?, location: Location? = null) {
        val result = pending ?: return
        pending = null
        handler.removeCallbacks(timeout)
        if (listening) {
            listening = false
            runCatching { manager?.removeUpdates(this) }
        }
        if (location == null) result.error(error ?: "unavailable", null, null)
        else result.success(listOf(location.latitude, location.longitude))
    }
}
