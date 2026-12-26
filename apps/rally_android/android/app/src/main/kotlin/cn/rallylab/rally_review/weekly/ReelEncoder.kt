package cn.rallylab.rally_review.weekly

import android.graphics.Bitmap
import android.media.*
import java.io.File

internal const val W=720
internal const val H=1280
internal const val FPS=24

/** Feeds uncompressed frames on the media worker, with an exact presentation
 * clock. Image planes may be padded, planar, or interleaved on different SoCs. */
internal class ReelEncoder {
    private val pixels=IntArray(W*H)
    private val y=ByteArray(W*H)
    private val u=ByteArray(W*H/4)
    private val v=ByteArray(W*H/4)

    private fun put(plane:Image.Plane,bytes:ByteArray,w:Int,h:Int) {
        val data=plane.buffer
        val base=data.position()
        if (plane.pixelStride==1 && plane.rowStride==w) {
            data.put(bytes)
            return
        }
        for(row in 0 until h){
            val pos=base+row*plane.rowStride
            if(plane.pixelStride==1){
                data.position(pos)
                data.put(bytes,row*w,w)
            }else{
                for(col in 0 until w)data.put(pos+col*plane.pixelStride,bytes[row*w+col])
            }
        }
    }

    private fun fill(bitmap:Bitmap,image:Image){
        bitmap.getPixels(pixels,0,W,0,0,W,H)
        var k=0
        var chroma=0
        for(row in 0 until H){
            for(col in 0 until W){
                val pixel=pixels[k]
                val r=(pixel shr 16) and 255
                val g=(pixel shr 8) and 255
                val b=pixel and 255
                y[k++]=(((66*r+129*g+25*b+128) shr 8)+16).toByte()
                if(((row or col) and 1)==0){
                    u[chroma]=(((-38*r-74*g+112*b+128) shr 8)+128).toByte()
                    v[chroma++]=(((112*r-94*g-18*b+128) shr 8)+128).toByte()
                }
            }
        }
        put(image.planes[0],y,W,H)
        put(image.planes[1],u,W/2,H/2)
        put(image.planes[2],v,W/2,H/2)
    }

    fun write(file:File,count:Int,render:(Int)->Bitmap){
        val format=MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC,W,H).apply{
            setInteger(MediaFormat.KEY_COLOR_FORMAT,MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible)
            setInteger(MediaFormat.KEY_BIT_RATE,4_800_000)
            setInteger(MediaFormat.KEY_FRAME_RATE,FPS)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL,1)
            setInteger(MediaFormat.KEY_COLOR_STANDARD,MediaFormat.COLOR_STANDARD_BT601_NTSC)
            setInteger(MediaFormat.KEY_COLOR_RANGE,MediaFormat.COLOR_RANGE_LIMITED)
        }
        val codec=MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        var muxer:MediaMuxer?=null
        try{
            codec.configure(format,null,null,MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()
            val out=MediaMuxer(file.path,MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            muxer=out
            val info=MediaCodec.BufferInfo()
            var track=-1
            var frame=0
            var stalls=0
            var samples=0
            while(true){
                var moved=false
                if(frame<=count){
                    val slot=codec.dequeueInputBuffer(10000)
                    if(slot>=0){
                        val done=frame==count
                        if(!done){
                            val bitmap=render(frame)
                            val image=checkNotNull(codec.getInputImage(slot))
                            fill(bitmap,image)
                        }
                        codec.queueInputBuffer(slot,0,if(done)0 else W*H*3/2,
                            frame*1000000L/FPS,if(done) MediaCodec.BUFFER_FLAG_END_OF_STREAM else 0)
                        frame++
                        moved=true
                    }
                }
                val slot=codec.dequeueOutputBuffer(info,if(moved)0L else 10000L)
                when{
                    slot==MediaCodec.INFO_OUTPUT_FORMAT_CHANGED->{
                        track=out.addTrack(codec.outputFormat)
                        out.start()
                        moved=true
                    }
                    slot>=0->{
                        if(info.size>0 && (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG)==0){
                            val buffer=checkNotNull(codec.getOutputBuffer(slot))
                            buffer.position(info.offset)
                            buffer.limit(info.offset+info.size)
                            out.writeSampleData(track,buffer,info)
                            samples++
                        }
                        codec.releaseOutputBuffer(slot,false)
                        if((info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM)!=0)break
                        moved=true
                    }
                }
                stalls=if(moved)0 else stalls+1
                check(stalls<600)
            }
            check(samples>0)
            out.stop()
        }finally{
            runCatching{codec.stop()}
            codec.release()
            muxer?.release()
        }
    }
}

