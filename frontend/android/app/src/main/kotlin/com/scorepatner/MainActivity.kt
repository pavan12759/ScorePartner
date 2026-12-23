package com.scorepatner

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.scorepatner.bubble.BubbleSettingsManager
import com.scorepatner.bubble.FloatingBubbleService

class MainActivity : FlutterActivity() {

    companion object {
        private const val CHANNEL = "com.scorepatner/floating_bubble"
        private const val OVERLAY_PERMISSION_REQUEST_CODE = 1234
        private const val ALERT_CHANNEL_ID = "scorepartner_alerts"
    }

    private var pendingResult: MethodChannel.Result? = null
    private var pendingBubbleMatchId: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationAlertChannel()
        captureBubbleMatchIntent(intent)
    }

    private fun captureBubbleMatchIntent(intent: Intent?) {
        val matchId = intent?.getStringExtra("matchId")
        val route = intent?.getStringExtra("route")
        if (!matchId.isNullOrEmpty() && !route.isNullOrEmpty()) {
            pendingBubbleMatchId = matchId
        }
    }

    private fun createNotificationAlertChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(ALERT_CHANNEL_ID) != null) return

        val soundUri = Uri.parse("android.resource://$packageName/${R.raw.scorepartner_notification}")
        val audioAttributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        val channel = NotificationChannel(
            ALERT_CHANNEL_ID,
            "ScorePartner Notifications",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Match, team, and tournament notifications"
            setSound(soundUri, audioAttributes)
            enableVibration(true)
        }
        manager.createNotificationChannel(channel)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startBubble" -> {
                        val matchId = call.argument<String>("matchId")
                        if (matchId.isNullOrEmpty()) {
                            result.error("INVALID_ARGS", "matchId is required", null)
                            return@setMethodCallHandler
                        }

                        if (!Settings.canDrawOverlays(this)) {
                            result.error(
                                "PERMISSION_DENIED",
                                "Overlay permission not granted",
                                null
                            )
                            return@setMethodCallHandler
                        }

                        val intent = Intent(this, FloatingBubbleService::class.java).apply {
                            putExtra(FloatingBubbleService.EXTRA_MATCH_ID, matchId)
                        }
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                startForegroundService(intent)
                            } else {
                                startService(intent)
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SERVICE_START_FAILED", e.message, null)
                        }
                    }

                    "stopBubble" -> {
                        try {
                            stopService(Intent(this, FloatingBubbleService::class.java))
                        } catch (_: Exception) {
                            // Ignore if service is not running
                        }
                        result.success(true)
                    }

                    "isBubbleActive" -> {
                        result.success(FloatingBubbleService.isRunning)
                    }

                    "getPinnedMatchId" -> {
                        result.success(FloatingBubbleService.currentMatchId)
                    }

                    "consumePendingBubbleMatchId" -> {
                        val matchId = pendingBubbleMatchId
                        pendingBubbleMatchId = null
                        result.success(matchId)
                    }

                    "checkOverlayPermission" -> {
                        result.success(Settings.canDrawOverlays(this))
                    }

                    "requestOverlayPermission" -> {
                        if (Settings.canDrawOverlays(this)) {
                            result.success(true)
                            return@setMethodCallHandler
                        }
                        pendingResult?.success(false)
                        pendingResult = result
                        val intent = Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:$packageName")
                        )
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, OVERLAY_PERMISSION_REQUEST_CODE)
                    }

                    "updateSettings" -> {
                        val settingsMap = call.arguments as? Map<String, Any?> ?: emptyMap()
                        val manager = BubbleSettingsManager(this)
                        manager.fromMap(settingsMap)

                        // Notify running service to refresh
                        if (FloatingBubbleService.isRunning) {
                            val intent = Intent(this, FloatingBubbleService::class.java).apply {
                                action = FloatingBubbleService.ACTION_UPDATE_SETTINGS
                            }
                            try {
                                startService(intent)
                            } catch (_: Exception) {
                                // Settings are saved in SharedPreferences and will apply on next start
                            }
                        }
                        result.success(true)
                    }

                    "getSettings" -> {
                        val manager = BubbleSettingsManager(this)
                        result.success(manager.toMap())
                    }

                    else -> result.notImplemented()
                }
            }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == OVERLAY_PERMISSION_REQUEST_CODE) {
            val granted = Settings.canDrawOverlays(this)
            pendingResult?.success(granted)
            pendingResult = null
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        // Handle deep link from bubble double-tap
        val matchId = intent.getStringExtra("matchId")
        val route = intent.getStringExtra("route")
        if (!matchId.isNullOrEmpty() && !route.isNullOrEmpty()) {
            val messenger = flutterEngine?.dartExecutor?.binaryMessenger
            if (messenger != null) {
                MethodChannel(messenger, CHANNEL).invokeMethod(
                    "openMatch", mapOf("matchId" to matchId)
                )
            } else {
                pendingBubbleMatchId = matchId
            }
        }
    }
}
