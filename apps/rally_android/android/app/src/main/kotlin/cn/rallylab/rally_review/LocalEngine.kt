package cn.rallylab.rally_review

import ai.onnxruntime.*
import android.content.Context
import android.graphics.*
import android.media.MediaMetadataRetriever
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.nio.FloatBuffer
import kotlin.math.*

internal class ReviewError(message: String): Exception(message)

internal class Frames(path: String) : AutoCloseable {
    val video = MediaMetadataRetriever().apply { setDataSource(path) }
    private fun info(key: Int) = video.extractMetadata(key)?.toIntOrNull() ?: 0
    val duration = info(MediaMetadataRetriever.METADATA_KEY_DURATION)
    private val swap = info(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION) % 180 != 0
    private val w = info(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH).coerceAtLeast(1)
    private val h = info(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT).coerceAtLeast(1)
    fun get(seconds: Double, maxSize: Int): Bitmap {
        val scale = min(1.0, maxSize.toDouble()/max(w,h))
        val bw = max(1,(w*scale).roundToInt())
        val bh = max(1,(h*scale).roundToInt())
        val time = (seconds*1e6).toLong().coerceIn(0L,max(0L,duration*1000L-1L))
        return video.getScaledFrameAtTime(time, MediaMetadataRetriever.OPTION_CLOSEST,
            if (swap) bh else bw, if (swap) bw else bh) ?: throw ReviewError("无法读取视频帧，请换用 MP4 视频")
    }
    override fun close() { video.release() }
}

internal class LocalEngine(private val context: Context, private val progress: (Double)->Unit) {
    private val env = OrtEnvironment.getEnvironment().apply { setTelemetry(false) }
    private val area = 512*288
    private val clip = FloatArray(32*area)
    private val body = FloatArray(3*640*640)
    private val pixels = IntArray(640*640)
    private val scores = FloatArray(area)
    private val fps = 12

    private fun network(name: String): OrtSession = OrtSession.SessionOptions().use {
        it.setIntraOpNumThreads(2)
        it.setInterOpNumThreads(1)
        it.addConfigEntry("session.intra_op.allow_spinning", "0")
        it.setOptimizationLevel(OrtSession.SessionOptions.OptLevel.BASIC_OPT)
        context.assets.open(name).use { file -> env.createSession(file.readBytes(), it) }
    }

    private fun resize(b: Bitmap,w: Int,h: Int, dest: IntArray) {
        val scaled = Bitmap.createScaledBitmap(b,w,h,true)
        scaled.getPixels(dest,0,w,0,0,w,h)
        if (scaled !== b) scaled.recycle()
    }

    private fun median(video: Frames) {
        val samples = Array(9) { i ->
            progress(.02 + i * .004)
            val bmp = video.get(video.duration*(i+.5)/9000, 640)
            IntArray(area).also { resize(bmp,512,288,it); bmp.recycle() }
        }
        val values = IntArray(samples.size)
        for (c in 0..2) {
            val shift = 16-8*c
            for (p in 0 until area) {
                for (s in samples.indices) values[s] = samples[s][p] ushr shift and 255
                values.sort()
                clip[area*c+p] = values[4]/255f
            }
        }
    }

    private fun track(net: OrtSession, count: Int, w: Int,h: Int, output: JSONArray) {
        for (i in count until 8) clip.copyInto(clip,3*area*(i+1),3*area*count,3*area*(count+1))
        OnnxTensor.createTensor(env,FloatBuffer.wrap(clip),longArrayOf(1,32,288,512)).use { tensor ->
            net.run(mapOf("input" to tensor)).use { results ->
                val data = (results[0] as OnnxTensor).floatBuffer
                repeat(count) {
                    data.get(scores)
                    var peak = 0
                    for (p in 1 until area) if (scores[p]>scores[peak]) peak = p
                    if (scores[peak] < .32f) output.put(JSONObject.NULL)
                    else {
                        val cx=peak%512
                        val cy=peak/512
                        var sx=0f
                        var sy=0f
                        var sum=0f
                        for (y in max(0,cy-5)..min(287,cy+5)) for (x in max(0,cx-5)..min(511,cx+5)) {
                            val v=scores[y*512+x]
                            if(v>=scores[peak]*.45f) { sx+=x*v;sy+=y*v;sum+=v }
                        }
                        output.put(JSONObject().put("x",(sx*w/512/sum).roundToInt())
                            .put("y",(sy*h/288/sum).roundToInt()).put("score",round(scores[peak]*1000.0)/1000))
                    }
                }
            }
        }
    }

    private fun pose(net: OrtSession,b: Bitmap, players:Int): JSONArray {
        val ratio=640.0/max(b.width,b.height)
        val w=(b.width*ratio).roundToInt()
        val h=(b.height*ratio).roundToInt()
        resize(b,w,h,pixels)
        body.fill(114f)
        for (y in 0 until h) for (x in 0 until w) {
            val rgb=pixels[y*w+x]
            val p=y*640+x
            // The pose export expects OpenCV BGR, unlike TrackNet's RGB.
            body[p]=(rgb and 255).toFloat()
            body[409600+p]=(rgb shr 8 and 255).toFloat()
            body[819200+p]=(rgb shr 16 and 255).toFloat()
        }
        val candidates=mutableListOf<Pair<Double,JSONObject>>()
        OnnxTensor.createTensor(env,FloatBuffer.wrap(body),longArrayOf(1,3,640,640)).use { tensor ->
            net.run(mapOf("input" to tensor)).use { results ->
                val boxes=(results[0] as OnnxTensor).floatBuffer
                val kp=(results[1] as OnnxTensor).floatBuffer
                for(i in 0 until boxes.remaining()/5) {
                    val score=boxes[5*i+4]
                    if(score<.36f) continue
                    val rect=IntArray(4) { n-> (boxes[5*i+n]/ratio).roundToInt().coerceIn(0, if(n%2==0)b.width-1 else b.height-1) }
                    val height=rect[3]-rect[1]
                    if(height<b.height*.095 || rect[2]-rect[0]<b.width*.016) continue
                    var visible=0
                    val points=JSONArray()
                    for (j in 0..16) {
                        val start=i*51+j*3
                        if(kp[start+2]>.3f) visible++
                        points.put(JSONArray().put((kp[start]/ratio).roundToInt()).put((kp[start+1]/ratio).roundToInt())
                            .put(round(kp[start+2]*100.0)/100))
                    }
                    if(visible<5) continue
                    val obj=JSONObject().put("box",JSONArray(rect)).put("kp",points).put("score",score.toDouble())
                    candidates.add(Pair(score*sqrt(height.toDouble()),obj))
                }
            }
        }
        return JSONArray(candidates.sortedByDescending { it.first }.take(players).map { it.second })
    }

    private fun court(net: OrtSession, b: Bitmap, players: Int): JSONArray {
        val found = pose(net,b,players)
        if(found.length()>=players) return found
        // Recover small players near the net in wide fixed-camera footage.
        val x=(b.width*.2).toInt()
        val y=(b.height*.22).toInt()
        val crop=Bitmap.createBitmap(b,x,y,b.width-2*x,(b.height*.58).toInt())
        try {
            val extra=pose(net,crop,players)
            for(i in 0 until extra.length()){
                val p=extra.getJSONObject(i)
                val box=p.getJSONArray("box")
                if(box.getInt(0)<4 || box.getInt(1)<4 || crop.width-box.getInt(2)<4 ||
                    crop.height-box.getInt(3)<4 || box.getInt(3)-box.getInt(1)<.075*b.height) continue
                for(k in 0..3) box.put(k,box.getInt(k)+if(k%2==0)x else y)
                val kp=p.getJSONArray("kp")
                for(j in 0..16){
                    val pt=kp.getJSONArray(j)
                    pt.put(0,pt.getInt(0)+x)
                    pt.put(1,pt.getInt(1)+y)
                }
                val existing=(0 until found.length()).firstOrNull { k ->
                    val q=found.getJSONObject(k).getJSONArray("box")
                    fun delta(a:Int)=(box.getInt(a)+box.getInt(a+2)-q.getInt(a)-q.getInt(a+2))*.5
                    hypot(delta(0),delta(1)) < .26*min(q.getInt(3)-q.getInt(1),box.getInt(3)-box.getInt(1))
                }
                if(existing!=null){
                    if(p.getDouble("score")>found.getJSONObject(existing).getDouble("score"))found.put(existing,p)
                } else if(found.length()<players)found.put(p)
            }
        } finally {crop.recycle()}
        return found
    }

    fun run(dir: File, players: Int) {
        Frames(File(dir,"video.mp4").path).use { video ->
            if (video.duration !in 250..90000) throw ReviewError("本机支持 0.25–90 秒片段，请先裁剪视频")
            val count=ceil(video.duration*fps/1000.0).toInt()
            val cover=video.get(video.duration/2000.0,960)
            val w=cover.width
            val h=cover.height
            File(dir,"cover.jpg").outputStream().use { cover.compress(Bitmap.CompressFormat.JPEG,87,it) }
            cover.recycle()
            val meta=JSONObject().put("width",w).put("height",h).put("fps",fps).put("duration",video.duration/1000.0).put("frames",count)
            val poses=JSONArray()
            val shuttle=JSONArray()
            median(video)
            network("rtmo_s.onnx").use { rtmo ->
                network("tracknet3_fp32.onnx").use { tracknet ->
                    for (i in 0 until count) {
                        progress(.06+.93*i/count)
                        val frame=video.get(i.toDouble()/fps,960)
                        try {
                            resize(frame,512,288,pixels)
                            val offset=(1+i%8)*3*area
                            for(p in 0 until area) {
                                val rgb=pixels[p]
                                clip[offset+p]=(rgb shr 16 and 255)/255f
                                clip[offset+area+p]=(rgb shr 8 and 255)/255f
                                clip[offset+2*area+p]=(rgb and 255)/255f
                            }
                            poses.put(court(rtmo,frame,players))
                            if(i%8==7 || i==count-1) track(tracknet,i%8+1,w,h,shuttle)
                        } finally { frame.recycle() }
                    }
                }
            }
            File(dir,"raw.json").writeText(JSONObject().put("meta",meta).put("shuttle",shuttle).put("poses",poses).toString())
        }
    }
}
