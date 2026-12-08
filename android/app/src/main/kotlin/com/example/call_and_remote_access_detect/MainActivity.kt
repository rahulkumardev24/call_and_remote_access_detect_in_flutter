
package com.example.call_and_remote_access_detect

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel

class MainActivity : FlutterActivity() {

    private var eventSink: EventChannel.EventSink? = null

    private val channelName = "device_security/events"

    private val screenCaptureCallback =
        android.app.Activity.ScreenCaptureCallback {
            sendEvent(
                type = "screenshot",
                title = "Screenshot detected",
                message = "A screenshot was attempted while your app was visible.",
                detected = true
            )
        }

    private var callbackRegistered = false

    override fun configureFlutterEngine(
        flutterEngine: FlutterEngine
    ) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            channelName
        ).setStreamHandler(
            object : EventChannel.StreamHandler {

                override fun onListen(
                    arguments: Any?,
                    events: EventChannel.EventSink?
                ) {
                    eventSink = events
                    registerCaptureCallback()
                }

                override fun onCancel(arguments: Any?) {
                    unregisterCaptureCallback()
                    eventSink = null
                }
            }
        )
    }

    override fun onResume() {
        super.onResume()

        if (eventSink != null) {
            registerCaptureCallback()
        }
    }

    override fun onPause() {
        unregisterCaptureCallback()
        super.onPause()
    }

    private fun registerCaptureCallback() {
        if (
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE &&
            !callbackRegistered
        ) {
            try {
                registerScreenCaptureCallback(
                    mainExecutor,
                    screenCaptureCallback
                )
                callbackRegistered = true
            } catch (e: Exception) {
                android.util.Log.e(
                    "DeviceSecurity",
                    "Capture callback registration failed",
                    e
                )
            }
        }
    }

    private fun unregisterCaptureCallback() {
        if (
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE &&
            callbackRegistered
        ) {
            try {
                unregisterScreenCaptureCallback(
                    screenCaptureCallback
                )
                callbackRegistered = false
            } catch (e: Exception) {
                android.util.Log.e(
                    "DeviceSecurity",
                    "Capture callback removal failed",
                    e
                )
            }
        }
    }

    private fun sendEvent(
        type: String,
        title: String,
        message: String,
        detected: Boolean
    ) {
        runOnUiThread {
            eventSink?.success(
                mapOf(
                    "type" to type,
                    "level" to "warning",
                    "title" to title,
                    "message" to message,
                    "detected" to detected,
                    "source" to "android_native"
                )
            )
        }
    }
}
