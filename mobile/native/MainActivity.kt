package com.jaylooloomi.fairway

import android.media.*
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val field by lazy { FieldTools(applicationContext) }
    private var export:Pair<String,MethodChannel.Result>?=null

    override fun onActivityResult(requestCode:Int,resultCode:Int,data:Intent?) {
        if(requestCode!=6932) { super.onActivityResult(requestCode,resultCode,data);return }
        val (csv,result)=export ?: return
        export=null
        val uri=data?.data
        if(resultCode!=RESULT_OK || uri==null){result.success(false);return}
        worker.execute {
            try {
                requireNotNull(contentResolver.openOutputStream(uri,"wt")).use { it.write(csv.toByteArray()) }
                runOnUiThread { result.success(true) }
            } catch(e:Exception){ runOnUiThread {result.error("save",e.message,null)} }
        }
    }
    private val worker = Executors.newSingleThreadExecutor()
    private external fun openTrack(w:Int,h:Int):Long
    private external fun closeTrack(handle:Long)
    private external fun frame(handle:Long,y:ByteBuffer,stride:Int,rotation:Int,
                              full:Boolean,time:Double,point:FloatArray):Int

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        System.loadLibrary("flight")
        MethodChannel(engine.dartExecutor.binaryMessenger,"fairway/track").setMethodCallHandler { call,result ->
            if(call.method=="awake"){
                val flag=android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                if(call.arguments==true) window.addFlags(flag) else window.clearFlags(flag)
                result.success(null)
            }else if(call.method=="export"){
                if(export!=null){result.error("busy",null,null);return@setMethodCallHandler}
                export=Pair(call.arguments as String,result)
                try{
                    startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type="text/csv"
                        putExtra(Intent.EXTRA_TITLE,"Fairway.csv")
                    },6932)
                }catch(e:Exception){export=null;result.error("save",e.message,null)}
            }else if(call.method=="speak"){
                field.speak(call.argument<String>("lang")!!,call.argument<String>("text")!!)
                result.success(null)
            } else worker.execute {
                try {
                    val data:Any=when(call.method){
                        "analyze" -> analyze(call.arguments as String,false)
                        "session" -> analyze(call.arguments as String,true)
                        "safe" -> field.safeToRecord()
                        "rates" -> field.rates(call.arguments as String)
                        "pose" -> field.pose(call.argument<String>("path")!!,call.argument<Number>("us")!!.toLong())
                        else -> { runOnUiThread { result.notImplemented() }; return@execute }
                    }
                    runOnUiThread { result.success(data) }
                } catch(e:Exception) {
                    runOnUiThread { result.error((e as? InvalidClip)?.reason ?: "video",e.message,null) }
                }
            }
        }
    }
    override fun onDestroy() {
        field.close()
        worker.shutdownNow()
        super.onDestroy()
    }

    private class InvalidClip(val reason:String):Exception(reason)

    private fun analyze(path:String, multi:Boolean):Map<String,Any> {
        val input=MediaExtractor()
        var handle=0L
        var decoder:MediaCodec?=null
        val points=mutableListOf<List<Number>>()
        try {
            input.setDataSource(path)
            val track=(0 until input.trackCount).first {
                input.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("video/")==true
            }
            input.selectTrack(track)
            val format=input.getTrackFormat(track)
            val limitUs=if(multi) 3_600_000_000L else 60_000_000L
            if(format.containsKey(MediaFormat.KEY_DURATION) && format.getLong(MediaFormat.KEY_DURATION)>limitUs) throw InvalidClip("length")
            val angle=if(format.containsKey(MediaFormat.KEY_ROTATION)) format.getInteger(MediaFormat.KEY_ROTATION) else 0
            require(angle in listOf(0,90,180,270))
            val w=format.getInteger(MediaFormat.KEY_WIDTH)
            val h=format.getInteger(MediaFormat.KEY_HEIGHT)
            if((angle%180==0 && w>h) || (angle%180!=0 && h>w)) throw InvalidClip("portrait")
            handle=if(angle%180==0) openTrack(w,h) else openTrack(h,w)
            require(handle!=0L)
            format.setInteger(MediaFormat.KEY_ROTATION,0)
            format.setInteger(MediaFormat.KEY_COLOR_FORMAT,MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible)
            val codec=MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
            decoder=codec
            codec.configure(format,null,null,0)
            codec.start()
            val info=MediaCodec.BufferInfo()
            val xy=FloatArray(2)
            var eof=false
            var first=-1L
            var full=false
            var stalls=0
            var hits=0
            var frameNumber=0
            var lastUs=0L
            var bright=0L
            var sampled=0L
            while(!Thread.currentThread().isInterrupted) {
                if(!eof) {
                    val index=codec.dequeueInputBuffer(5000)
                    if(index>=0) {
                        val size=input.readSampleData(codec.getInputBuffer(index)!!,0)
                        eof=size<0
                        if(eof) codec.queueInputBuffer(index,0,0,0,MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        else {
                            codec.queueInputBuffer(index,0,size,input.sampleTime,0)
                            input.advance()
                        }
                    }
                }
                val out=codec.dequeueOutputBuffer(info,10000)
                if(out==MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    val fmt=codec.outputFormat
                    full=fmt.containsKey(MediaFormat.KEY_COLOR_RANGE) &&
                        fmt.getInteger(MediaFormat.KEY_COLOR_RANGE)==MediaFormat.COLOR_RANGE_FULL
                    continue
                }
                if(out<0) { require(++stalls<500); continue }
                stalls=0
                try {
                    if(info.size>0) codec.getOutputImage(out)!!.use { image ->
                        val plane=image.planes[0]
                        val crop=image.cropRect
                        require(crop.width()==w && crop.height()==h && plane.pixelStride==1)
                        val buffer=plane.buffer
                        buffer.position(crop.top*plane.rowStride+crop.left)
                        if(first<0) first=info.presentationTimeUs
                        val us=info.presentationTimeUs-first
                        if(us>limitUs) throw InvalidClip("length")
                        lastUs=us
                        if(frameNumber%10==0) {
                            val start=buffer.position()
                            for(y in 0 until h step 32) for(x in 0 until w step 32) {
                                val value=buffer.get(start+y*plane.rowStride+x).toInt() and 255
                                if(value >= (if(full) 250 else 231)) bright++
                                sampled++
                            }
                        }
                        val status=frame(handle,buffer.slice(),plane.rowStride,angle,full,us/1e6,xy)
                        require(status>=0)
                        frameNumber++
                        if(status==2 && ++hits>1 && !multi) throw InvalidClip("multiple")
                        if(status>0) points.add(listOf<Number>(us,xy[0].toDouble(),xy[1].toDouble(),frameNumber,hits))
                    }
                } finally { codec.releaseOutputBuffer(out,false) }
                if(info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
            }
            require(first>=0)
            return mapOf("rows" to points, "frames" to frameNumber,
                "fps" to if(lastUs>0) (frameNumber-1)*1e6/lastUs else 0.0,
                "glare" to if(sampled>0) bright.toDouble()/sampled else 0.0,
                "device" to android.os.Build.MODEL)
        } finally {
            closeTrack(handle)
            decoder?.release()
            input.release()
        }
    }
}
