package py.jmontiel.kinex32

import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.wifi.WifiNetworkSuggestion
import android.os.Build
import android.provider.Settings
import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.handlandmarker.HandLandmarker
import com.google.mediapipe.tasks.vision.poselandmarker.PoseLandmarker
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

// Puente entre Flutter, la interfaz Wi-Fi de la placa y los detectores locales de MediaPipe.
class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val ui = Handler(Looper.getMainLooper())
    private val hand = lazy {
        HandLandmarker.createFromOptions(applicationContext,
            HandLandmarker.HandLandmarkerOptions.builder()
                .setBaseOptions(BaseOptions.builder().setModelAssetPath("hand_landmarker.task").build())
                .setRunningMode(RunningMode.VIDEO).setNumHands(1)
                .setMinHandDetectionConfidence(.40f)
                .setMinHandPresenceConfidence(.40f)
                .setMinTrackingConfidence(.40f).build())
    }
    private val body = lazy {
        PoseLandmarker.createFromOptions(applicationContext,
            PoseLandmarker.PoseLandmarkerOptions.builder()
                .setBaseOptions(BaseOptions.builder().setModelAssetPath("pose_landmarker_lite.task").build())
                .setRunningMode(RunningMode.VIDEO).setNumPoses(1).build())
    }
    private fun abrirWifi() {
        if (Build.VERSION.SDK_INT >= 30) {
            val red = WifiNetworkSuggestion.Builder()
                .setSsid("Kinex32")
                .setWpa2Passphrase("jugar321")
                .build()
            val intent = Intent(Settings.ACTION_WIFI_ADD_NETWORKS)
                .putParcelableArrayListExtra(Settings.EXTRA_WIFI_NETWORK_LIST, arrayListOf(red))
            try {
                startActivityForResult(intent, 3201)
                return
            } catch (_: android.content.ActivityNotFoundException) {
                // El fabricante puede ofrecer únicamente la lista de redes.
            }
        }
        startActivity(Intent(Settings.ACTION_WIFI_SETTINGS))
    }

    // Android puede dejar los datos móviles como ruta predeterminada sin internet.
    @Suppress("DEPRECATION")
    private fun vincularRed() {
        val cm = getSystemService(ConnectivityManager::class.java)
        val red = cm.allNetworks.firstOrNull { n ->
            cm.getNetworkCapabilities(n)?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true &&
                cm.getLinkProperties(n)?.routes?.any { it.gateway?.hostAddress == "192.168.4.1" } == true
        }
        if (cm.boundNetworkForProcess != red) cm.bindProcessToNetwork(red)
    }

    private var pixels = IntArray(0)
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "kinex32/postura")
            .setMethodCallHandler { call, result ->
                if (call.method == "navegador") {
                    try {
                        startActivity(Intent(Intent.ACTION_VIEW, android.net.Uri.parse("http://192.168.4.1/")))
                        result.success(null)
                    } catch (e: Exception) { result.error("web",e.message,null) }
                    return@setMethodCallHandler
                }
                if (call.method == "abrirWifi" || call.method == "vincularRed") {
                    try {
                        if (call.method == "abrirWifi") abrirWifi() else vincularRed()
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("wifi", e.message, null)
                    }
                    return@setMethodCallHandler
                }
                if (call.method == "instalador") { result.success(applicationInfo.sourceDir); return@setMethodCallHandler }
                if (call.method == "prepararMano") {
                    worker.execute {
                        try {
                            hand.value
                            ui.post { result.success(null) }
                        } catch (e: Exception) {
                            ui.post { result.error("mano",e.message,null) }
                        }
                    }
                    return@setMethodCallHandler
                }
                if (call.method != "detectar") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val w = call.argument<Int>("w")!!
                val h = call.argument<Int>("h")!!
                val rot = call.argument<Int>("rot")!!
                val front = call.argument<Boolean>("front")!!
                val hands = call.argument<Boolean>("mano")!!
                val planes = call.argument<List<ByteArray>>("planes")!!
                val rows = call.argument<List<Int>>("rows")!!
                val strides = call.argument<List<Int>>("pixels")!!
                worker.execute {
                    try {
                        val width = if (rot % 180 == 0) w else h
                        val height = if (rot % 180 == 0) h else w
                        if (pixels.size != w*h) pixels = IntArray(w*h)
                        val yPlane=planes[0]; val uPlane=planes[1]; val vPlane=planes[2]
                        val strideU=strides[1]; val strideV=strides[2]
                        // Una pasada, sin JPEG y sin transferir imágenes por red.
                        for (y in 0 until h) {
                            val rowY=y*rows[0]; val rowU=y/2*rows[1]; val rowV=y/2*rows[2]
                            for (x in 0 until w) {
                                val l=298*((yPlane[rowY+x].toInt() and 255)-16)
                                val u=(uPlane[rowU+x/2*strideU].toInt() and 255)-128
                                val v=(vPlane[rowV+x/2*strideV].toInt() and 255)-128
                                val r=((l+409*v+128) shr 8).coerceIn(0,255)
                                val g=((l-100*u-208*v+128) shr 8).coerceIn(0,255)
                                val b=((l+516*u+128) shr 8).coerceIn(0,255)
                                val dst=when(rot){
                                    90 -> x*h+h-1-y
                                    180 -> w*h-1-(y*w+x)
                                    270 -> (w-1-x)*h+y
                                    else -> y*w+x
                                }
                                pixels[dst]=(255 shl 24) or (r shl 16) or (g shl 8) or b
                            }
                        }
                        val bitmap=Bitmap.createBitmap(pixels,width,height,Bitmap.Config.ARGB_8888)
                        val image=BitmapImageBuilder(bitmap).build()
                        val now=SystemClock.elapsedRealtime()
                        val points = arrayListOf<List<Double>>()
                        try {
                            val landmarks=if(hands) hand.value.detectForVideo(image,now).landmarks()
                                else body.value.detectForVideo(image,now).landmarks()
                            landmarks.firstOrNull()?.forEachIndexed { i,p ->
                                val x=p.x().toDouble()
                                val y=p.y().toDouble()
                                if (p.visibility().orElse(1f) >= .4f && x in 0.0..1.0 && y in 0.0..1.0)
                                    points.add(listOf(i.toDouble(),if(front) 1-x else x,y))
                            }
                        } finally { image.close() }
                        ui.post { result.success(points) }
                    } catch(e: Exception) {
                        ui.post { result.error("deteccion",e.message,null) }
                    }
                }
            }
    }
    override fun onDestroy() {
        worker.execute {
            if(hand.isInitialized()) hand.value.close()
            if(body.isInitialized()) body.value.close()
        }
        worker.shutdown()
        super.onDestroy()
    }
}
