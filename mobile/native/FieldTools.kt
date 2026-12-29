package com.jaylooloomi.fairway

import android.content.Context
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.MediaMetadataRetriever
import android.os.Build
import android.os.PowerManager
import android.speech.tts.TextToSpeech
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.pose.PoseDetection
import com.google.mlkit.vision.pose.defaults.PoseDetectorOptions
import java.util.Locale
import java.util.concurrent.TimeUnit

class FieldTools(private val context: Context) {
    private var voice: TextToSpeech? = null
    private var ready = false
    private var pending: Pair<String,String>? = null

    fun speak(lang: String, text: String) {
        if (voice == null) {
            pending = Pair(lang,text)
            voice = TextToSpeech(context) { status ->
                ready = status == TextToSpeech.SUCCESS
                if (ready) pending?.let { speak(it.first,it.second) }
                pending = null
            }
        } else if (ready) {
            val engine = voice ?: return
            if (engine.setLanguage(Locale.forLanguageTag(lang)) >= 0) {
                engine.speak(text,TextToSpeech.QUEUE_FLUSH,null,"field")
            }
        } else pending = Pair(lang,text)
    }
    fun close() { pending=null; voice?.shutdown(); voice=null }
    fun safeToRecord():Boolean {
        val power = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        return context.filesDir.usableSpace > 600_000_000L &&
            (Build.VERSION.SDK_INT < 29 || power.currentThermalStatus < PowerManager.THERMAL_STATUS_SEVERE)
    }
    fun rates(id:String): List<Int> {
        val manager=context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
        val ranges=manager.getCameraCharacteristics(id)
            .get(CameraCharacteristics.CONTROL_AE_AVAILABLE_TARGET_FPS_RANGES) ?: return emptyList()
        return listOf(30,60,120,240).filter { fps -> ranges.any { it.lower==fps && it.upper==fps } }
    }
    // Decode one requested position. Normalized coordinates refer to the upright bitmap.
    fun pose(path:String, us:Long):List<List<Number>> {
        val reader=MediaMetadataRetriever()
        val detector=PoseDetection.getClient(PoseDetectorOptions.Builder()
            .setDetectorMode(PoseDetectorOptions.SINGLE_IMAGE_MODE).build())
        try {
            reader.setDataSource(path)
            val image = (if (Build.VERSION.SDK_INT >= 27)
                reader.getScaledFrameAtTime(us,MediaMetadataRetriever.OPTION_CLOSEST,720,960)
            else reader.getFrameAtTime(us,MediaMetadataRetriever.OPTION_CLOSEST)) ?: return emptyList()
            val pose=Tasks.await(detector.process(InputImage.fromBitmap(image,0)),12,TimeUnit.SECONDS)
            return pose.allPoseLandmarks.filter { it.inFrameLikelihood >= .65f }.map {
                listOf<Number>(it.landmarkType,it.position.x.toDouble()/image.width,
                    it.position.y.toDouble()/image.height)
            }
        } finally { detector.close(); reader.release() }
    }
}
