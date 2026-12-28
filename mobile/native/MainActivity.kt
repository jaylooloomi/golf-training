package com.jaylooloomi.fairway

import android.media.*
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private external fun openTrack(w:Int,h:Int):Long
    private external fun closeTrack(handle:Long)
    private external fun frame(handle:Long,y:ByteBuffer,stride:Int,rotation:Int,
                              full:Boolean,time:Double,point:FloatArray):Int

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        System.loadLibrary("flight")
        MethodChannel(engine.dartExecutor.binaryMessenger,"fairway/track").setMethodCallHandler { call,result ->
            if(call.method!="analyze") result.notImplemented()
            else worker.execute {
                try {
                    val data=analyze(call.arguments as String)
                    runOnUiThread { result.success(data) }
                } catch(e:Exception) {
                    runOnUiThread { result.error((e as? InvalidClip)?.reason ?: "video",e.message,null) }
                }
            }
        }
    }
    override fun onDestroy() {
        worker.shutdownNow()
        super.onDestroy()
    }

    private class InvalidClip(val reason:String):Exception(reason)

    private fun analyze(path:String):List<List<Number>> {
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
            if(format.containsKey(MediaFormat.KEY_DURATION) && format.getLong(MediaFormat.KEY_DURATION)>60000000L) throw InvalidClip("length")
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
            var stalls=0
            var hits=0
            var frameNumber=0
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
                if(out<0) { require(++stalls<500); continue }
                stalls=0
                try {
                    if(info.size>0) codec.getOutputImage(out)!!.use { image ->
                        val plane=image.planes[0]
                        val crop=image.cropRect
                        require(crop.width()==w && crop.height()==h && plane.pixelStride==1)
                        val buffer=plane.buffer
                        buffer.position(crop.top*plane.rowStride+crop.left)
                        val fmt=codec.outputFormat
                        val full=fmt.containsKey(MediaFormat.KEY_COLOR_RANGE) &&
                            fmt.getInteger(MediaFormat.KEY_COLOR_RANGE)==MediaFormat.COLOR_RANGE_FULL
                        if(first<0) first=info.presentationTimeUs
                        val us=info.presentationTimeUs-first
                        if(us>60000000) throw InvalidClip("length")
                        val status=frame(handle,buffer.slice(),plane.rowStride,angle,full,us/1e6,xy)
                        require(status>=0)
                        frameNumber++
                        if(status==2 && ++hits>1) throw InvalidClip("multiple")
                        if(status>0) points.add(listOf<Number>(us,xy[0].toDouble(),xy[1].toDouble(),frameNumber))
                    }
                } finally { codec.releaseOutputBuffer(out,false) }
                if(info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
            }
            require(first>=0)
            return points
        } finally {
            closeTrack(handle)
            decoder?.release()
            input.release()
        }
    }
}
