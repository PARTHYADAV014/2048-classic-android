package com.desi.arcademinigames

import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.WindowManager
import android.view.inputmethod.InputMethodManager
import android.webkit.CookieManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.math.hypot

/**
 * Host activity for the 2048 Classic game.
 *
 * Bridges Flutter and Android over the "system_guard" channel:
 *  - secure-window toggling, so screenshots and the recents preview stay blank;
 *  - guard flags for system pickers and permission prompts;
 *  - gesture triggers (volume down, two-finger swipe, three-finger tap) that
 *    only run while the portal screen is active;
 *  - instant cleanup helpers used by the quick-switch path.
 *
 * All delayed work and every outbound call ride on the single [mainHandler] so
 * nothing can race on the UI thread. The handler is fully drained in
 * [onDestroy].
 */
class MainActivity : FlutterActivity() {

    private val channelName = "com.desi.arcademinigames/system_guard"

    private var channel: MethodChannel? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var isSystemDialogActive = false

    @Volatile
    private var isPortalActive = false

    @Volatile
    private var twoFingerEnabled = false

    @Volatile
    private var threeFingerEnabled = false

    @Volatile
    private var volumeDoubleEnabled = false

    /** Single cancelable reset used by every dialog guard path. */
    private val resetDialogRunnable = Runnable {
        isSystemDialogActive = false
        emitEvent("onSystemDialogChanged", false)
    }

    private var lastVolumeDownAt = 0L
    private var consumeNextVolDownUp = false

    private var lastTouchMs = 0L
    private val twoFingerStart = HashMap<Int, Pair<Float, Float>>()
    private var twoFingerFired = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "enableSecure" -> {
                    window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(true)
                }

                "disableSecure" -> {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(true)
                }

                "isSecureEnabled" -> {
                    val flags = window.attributes.flags
                    result.success((flags and WindowManager.LayoutParams.FLAG_SECURE) != 0)
                }

                "setPortalActive" -> {
                    isPortalActive = call.arguments as? Boolean ?: false
                    result.success(true)
                }

                "syncTriggerFlags" -> {
                    val args = call.arguments as? Map<*, *>
                    twoFingerEnabled =
                        args?.get("twoFingerEnabled") as? Boolean ?: twoFingerEnabled
                    threeFingerEnabled =
                        args?.get("threeFingerEnabled") as? Boolean ?: threeFingerEnabled
                    volumeDoubleEnabled =
                        args?.get("volumeDoubleEnabled") as? Boolean ?: volumeDoubleEnabled
                    result.success(true)
                }

                "markSystemDialogActive" -> {
                    val active = call.arguments as? Boolean ?: false
                    if (active) markDialogActive() else scheduleDialogReset()
                    result.success(true)
                }

                "flushCookies" -> {
                    flushCookies()
                    result.success(true)
                }

                "setKeepScreenOn" -> {
                    val on = call.arguments as? Boolean ?: false
                    mainHandler.post {
                        if (on) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                    }
                    result.success(true)
                }

                "instantCleanup" -> {
                    runInstantCleanup()
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }
    }

    // --------------------------------------------------------------- emitters

    /** Sends a method call back to Dart on the main thread. */
    private fun emitEvent(name: String, args: Any? = null) {
        mainHandler.post { channel?.invokeMethod(name, args) }
    }

    // ----------------------------------------------------------- dialog guard

    /** Raises the dialog guard and cancels any pending reset. */
    private fun markDialogActive() {
        mainHandler.removeCallbacks(resetDialogRunnable)
        isSystemDialogActive = true
        emitEvent("onSystemDialogChanged", true)
    }

    /** Lowers the dialog guard shortly after a dialog result is delivered. */
    private fun scheduleDialogReset() {
        mainHandler.removeCallbacks(resetDialogRunnable)
        mainHandler.postDelayed(resetDialogRunnable, 500L)
    }

    private fun flushCookies() {
        try {
            CookieManager.getInstance().flush()
        } catch (_: Exception) {
            // Cookie flush is best-effort only.
        }
    }

    /**
     * Runs the four quick-switch cleanups back to back:
     * cut web audio, drop the keyboard, clear the clipboard, persist cookies.
     */
    private fun runInstantCleanup() {
        mainHandler.post {
            try {
                val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                val focusRequest =
                    AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT).build()
                audioManager.requestAudioFocus(focusRequest)
                mainHandler.postDelayed({
                    try {
                        audioManager.abandonAudioFocusRequest(focusRequest)
                    } catch (_: Exception) {
                        // Ignore, focus may already be gone.
                    }
                }, 400L)
            } catch (_: Exception) {
                // Audio focus is best-effort.
            }

            try {
                val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
                imm.hideSoftInputFromWindow(window.decorView.windowToken, 0)
            } catch (_: Exception) {
                // Keyboard hide is best-effort.
            }

            try {
                val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                clipboard.clearPrimaryClip()
            } catch (_: Exception) {
                // Clipboard clear is best-effort.
            }

            flushCookies()
        }
    }

    // ------------------------------------------------------------ activity hooks

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!hasFocus && isPortalActive && !isSystemDialogActive) {
            emitEvent("focusLost")
        }
    }

    override fun startActivityForResult(intent: Intent?, requestCode: Int, options: Bundle?) {
        markDialogActive()
        super.startActivityForResult(intent, requestCode, options)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        scheduleDialogReset()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        scheduleDialogReset()
    }

    override fun onResume() {
        super.onResume()
        // Safety net so the guard can never stay stuck raised.
        if (isSystemDialogActive) {
            scheduleDialogReset()
        }
    }

    // -------------------------------------------------------------- key events

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN &&
            isPortalActive &&
            volumeDoubleEnabled
        ) {
            when (event.action) {
                KeyEvent.ACTION_DOWN -> {
                    // Only the first sample of a real press counts, so holding
                    // the key down can never double-trigger.
                    if (event.repeatCount == 0) {
                        val now = System.currentTimeMillis()
                        if (now - lastVolumeDownAt <= 600L) {
                            lastVolumeDownAt = 0L
                            consumeNextVolDownUp = true
                            emitEvent("volumeDoublePress")
                            return true
                        }
                        lastVolumeDownAt = now
                    }
                }

                KeyEvent.ACTION_UP -> {
                    if (consumeNextVolDownUp) {
                        consumeNextVolDownUp = false
                        // Swallow the release too, so no volume bar pops up.
                        return true
                    }
                }
            }
        }
        return super.dispatchKeyEvent(event)
    }

    // ------------------------------------------------------------ touch events

    override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
        if (isPortalActive) {
            when (ev.actionMasked) {
                MotionEvent.ACTION_DOWN -> throttleTouchActivity()

                MotionEvent.ACTION_MOVE -> {
                    throttleTouchActivity()
                    handleTwoFingerMove(ev)
                }

                MotionEvent.ACTION_POINTER_DOWN -> {
                    if (threeFingerEnabled && ev.pointerCount >= 3) {
                        emitEvent("threeFingerTap")
                    }
                    if (twoFingerEnabled && ev.pointerCount == 2) {
                        val index = ev.actionIndex
                        twoFingerStart[ev.getPointerId(index)] =
                            Pair(ev.getX(index), ev.getY(index))
                        twoFingerFired = false
                    }
                }

                MotionEvent.ACTION_POINTER_UP,
                MotionEvent.ACTION_UP,
                MotionEvent.ACTION_CANCEL -> {
                    twoFingerStart.clear()
                    twoFingerFired = false
                }
            }
        }
        // Always let the WebView keep its normal scrolling and tapping.
        return super.dispatchTouchEvent(ev)
    }

    private fun throttleTouchActivity() {
        val now = System.currentTimeMillis()
        if (now - lastTouchMs >= 2000L) {
            lastTouchMs = now
            emitEvent("nativeTouchActivity")
        }
    }

    private fun handleTwoFingerMove(ev: MotionEvent) {
        if (!twoFingerEnabled || twoFingerFired || ev.pointerCount != 2) return

        val start0 = twoFingerStart[ev.getPointerId(0)] ?: return
        val start1 = twoFingerStart[ev.getPointerId(1)] ?: return

        val dx0 = ev.getX(0) - start0.first
        val dy0 = ev.getY(0) - start0.second
        val dx1 = ev.getX(1) - start1.first
        val dy1 = ev.getY(1) - start1.second

        val threshold = 50f * resources.displayMetrics.density
        val length0 = hypot(dx0.toDouble(), dy0.toDouble())
        val length1 = hypot(dx1.toDouble(), dy1.toDouble())
        if (length0 < threshold || length1 < threshold) return

        // Both fingers must travel in broadly the same direction.
        val dot = (dx0 * dx1 + dy0 * dy1) / (length0 * length1)
        if (dot > 0.7) {
            twoFingerFired = true
            emitEvent("twoFingerSwipe")
        }
    }

    override fun onDestroy() {
        mainHandler.removeCallbacksAndMessages(null)
        channel?.setMethodCallHandler(null)
        channel = null
        super.onDestroy()
    }
}
