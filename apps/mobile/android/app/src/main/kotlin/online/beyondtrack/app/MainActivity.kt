package online.beyondtrack.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.KeyguardManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.CancellationSignal
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.content.Intent
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var saveResult: MethodChannel.Result? = null
    private var saveBytes: ByteArray? = null
    private var fileSelection: MethodChannel.Result? = null
    private var captureUri: Uri? = null
    private var pending: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(channelId, "BEYOND TRACK", NotificationManager.IMPORTANCE_HIGH)
            channel.setSound(soundUri(), AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION).build())
            getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
        }
    }

    private val channelId = "track_updates_v1"

    private fun soundUri(): Uri {
        // Keep the resource name stable across application upgrades.
        val name = resources.getResourceEntryName(R.raw.track_notification)
        return Uri.parse("android.resource://$packageName/raw/$name")
    }

    private fun notificationSound(): Uri? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return soundUri()
        return getSystemService(NotificationManager::class.java)
            ?.getNotificationChannel(channelId)
            ?.takeIf { it.importance >= NotificationManager.IMPORTANCE_DEFAULT }
            ?.sound
    }

    private var unlockSignal: CancellationSignal? = null

    private fun unlock(result: MethodChannel.Result) {
        val manager = getSystemService(KeyguardManager::class.java)
        if (pending != null || manager?.isDeviceSecure != true) {
            result.success(false)
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val methods = BiometricManager.Authenticators.BIOMETRIC_STRONG or
                BiometricManager.Authenticators.DEVICE_CREDENTIAL
            val biometrics = getSystemService(BiometricManager::class.java)
            if (biometrics?.canAuthenticate(methods) == BiometricManager.BIOMETRIC_SUCCESS) {
                val prompt = BiometricPrompt.Builder(this)
                    .setTitle("BEYOND TRACK")
                    .setAllowedAuthenticators(methods)
                    .build()
                val signal = CancellationSignal()
                unlockSignal = signal
                pending = result
                try {
                    prompt.authenticate(signal, mainExecutor, object : BiometricPrompt.AuthenticationCallback() {
                        private fun complete(success: Boolean) {
                            if (unlockSignal !== signal) return
                            unlockSignal = null
                            pending = null
                            result.success(success)
                        }
                        override fun onAuthenticationSucceeded(auth: BiometricPrompt.AuthenticationResult) = complete(true)
                        override fun onAuthenticationError(code: Int, message: CharSequence) = complete(false)
                    })
                    return
                } catch (_: RuntimeException) {
                    unlockSignal = null
                    pending = null
                }
            }
        }
        // Older devices and unsupported combinations keep the system credential prompt.
        val credential = manager.createConfirmDeviceCredentialIntent("BEYOND TRACK", null)
        if (credential == null) {
            result.success(false)
            return
        }
        pending = result
        try {
            startActivityForResult(credential, 7511)
        } catch (_: android.content.ActivityNotFoundException) {
            pending = null
            result.success(false)
        }
    }

    override fun onDestroy() {
        unlockSignal?.cancel()
        unlockSignal = null
        super.onDestroy()
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "online.beyondtrack.app/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "deviceModel" -> {
                        val model = android.os.Build.MODEL
                        val brand = android.os.Build.MANUFACTURER
                        result.success(if (model.startsWith(brand, ignoreCase = true)) model else "$brand $model")
                        return@setMethodCallHandler
                    }
                    "openLegalPage" -> {
                        val page = call.arguments
                        if (page != "privacy" && page != "terms") {
                            result.error("invalid_page", "Unknown page", null)
                        } else {
                            try {
                                startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://www.beyond-track.online/$page")))
                                result.success(null)
                            } catch (_: android.content.ActivityNotFoundException) {
                                result.error("no_browser", "Browser unavailable", null)
                            }
                        }
                        return@setMethodCallHandler
                    }
                    "notificationSettings" -> {
                        val settings = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, packageName)
                        } else {
                            Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                        }
                        startActivity(settings)
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    "saveFile" -> {
                        if(saveResult != null){result.error("busy","File picker is active",null); return@setMethodCallHandler}
                        saveBytes=call.argument<ByteArray>("bytes")
                        saveResult=result
                        try {
                            startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type=call.argument<String>("mime")
                                putExtra(Intent.EXTRA_TITLE,call.argument<String>("name"))
                            },7513)
                        } catch(e:Exception){saveResult=null;saveBytes=null;result.error("save",e.message,null)}
                        return@setMethodCallHandler
                    }
                    "pickFiles" -> {
                        if (fileSelection != null) { result.success(emptyList<String>()); return@setMethodCallHandler }
                        fileSelection = result
                        val types = call.argument<List<String>>("accept").orEmpty().filter { it.contains('/') }
                        val picker = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = types.singleOrNull() ?: "*/*"
                            if (types.size > 1) putExtra(Intent.EXTRA_MIME_TYPES, types.toTypedArray())
                            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, call.argument<Boolean>("multiple") == true)
                        }
                        try {
                            if (call.argument<Boolean>("capture") == true) {
                                val folder = java.io.File(cacheDir, "captures").apply { mkdirs() }
                                val photo = java.io.File.createTempFile("track-", ".jpg", folder)
                                captureUri = androidx.core.content.FileProvider.getUriForFile(this, "$packageName.captures", photo)
                                val camera = Intent(android.provider.MediaStore.ACTION_IMAGE_CAPTURE).apply {
                                    putExtra(android.provider.MediaStore.EXTRA_OUTPUT, captureUri)
                                    addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                }
                                try { startActivityForResult(camera, 7512) }
                                catch (_: android.content.ActivityNotFoundException) { captureUri = null; startActivityForResult(picker, 7512) }
                            } else startActivityForResult(picker, 7512)
                        } catch (_: Exception) {
                            captureUri = null
                            fileSelection = null
                            result.success(emptyList<String>())
                        }
                        return@setMethodCallHandler
                    }
                    "openAttachment" -> {
                        val uri = Uri.parse(call.argument<String>("url").orEmpty())
                        if (uri.scheme == "https" && uri.host == "res.cloudinary.com") {
                            try { startActivity(Intent(Intent.ACTION_VIEW, uri)) } catch (_: android.content.ActivityNotFoundException) {}
                        }
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    "notificationSoundEnabled" -> {
                        result.success(notificationSound() != null)
                        return@setMethodCallHandler
                    }
                    "foregroundTone" -> {
                        val manager = getSystemService(NotificationManager::class.java)
                        val sound = notificationSound()
                        if (sound != null && getSystemService(AudioManager::class.java)?.ringerMode == AudioManager.RINGER_MODE_NORMAL && manager?.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_ALL)
                            RingtoneManager.getRingtone(this, sound)?.play()
                        result.success(null)
                        return@setMethodCallHandler
                    }
                }
                if (call.method != "unlock") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                unlock(result)
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if(requestCode==7513){
            try {
                val uri=data?.data
                if(resultCode==RESULT_OK && uri!=null){
                    val stream=contentResolver.openOutputStream(uri) ?: throw java.io.IOException("Unavailable document")
                    stream.use { it.write(requireNotNull(saveBytes)) }
                }
                saveResult?.success(null)
            } catch(e:Exception){saveResult?.error("save",e.message,null)}
            finally {saveResult=null;saveBytes=null}
        }
        if (requestCode == 7512) {
            val files = mutableListOf<String>()
            if (resultCode == RESULT_OK) {
                captureUri?.let { files.add(it.toString()) }
                data?.data?.takeIf { it.scheme == "content" }?.let { files.add(it.toString()) }
                data?.clipData?.let { clip -> for (i in 0 until clip.itemCount) {
                    clip.getItemAt(i).uri?.takeIf { it.scheme == "content" }?.let { files.add(it.toString()) }
                } }
            }
            fileSelection?.success(files.distinct())
            fileSelection = null
            captureUri = null
        }
        if (requestCode == 7511 && unlockSignal == null) {
            pending?.success(resultCode == RESULT_OK)
            pending = null
        }
    }
}
