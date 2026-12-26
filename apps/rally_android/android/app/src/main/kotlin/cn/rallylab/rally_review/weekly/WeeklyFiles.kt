package cn.rallylab.rally_review.weekly

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.graphics.*
import android.media.ExifInterface
import androidx.core.content.FileProvider
import cn.rallylab.rally_review.Frames
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import kotlin.concurrent.thread
import kotlin.math.*

internal fun weeklyRoot(base: File) = File(base,"weekly")
internal fun weeklyId(id: String): String {
    require(Regex("w[0-9]+").matches(id))
    return id
}
internal fun draft(base: File,id:String) = File(weeklyRoot(base),"jobs/${weeklyId(id)}")
internal fun movie(base: File,id:String) = File(weeklyRoot(base),"exports/${weeklyId(id)}.mp4")

internal fun photo(file:File): Bitmap {
    val config=BitmapFactory.Options().apply { inJustDecodeBounds=true }
    BitmapFactory.decodeFile(file.path,config)
    require(config.outHeight>0&&config.outWidth>0)
    config.inJustDecodeBounds=false
    config.inSampleSize=1
    while(max(config.outWidth,config.outHeight)/config.inSampleSize>2560)config.inSampleSize*=2
    val bitmap=checkNotNull(BitmapFactory.decodeFile(file.path,config))
    val orientation=runCatching{ExifInterface(file.path).getAttributeInt(ExifInterface.TAG_ORIENTATION,1)}.getOrDefault(1)
    val transform=Matrix().apply{
        when(orientation){
            2->setScale(-1f,1f)
            3->setRotate(180f)
            4->setScale(1f,-1f)
            5->{setRotate(90f);postScale(-1f,1f)}
            6->setRotate(90f)
            7->{setRotate(270f);postScale(-1f,1f)}
            8->setRotate(270f)
        }
    }
    if(transform.isIdentity)return bitmap
    return Bitmap.createBitmap(bitmap,0,0,bitmap.width,bitmap.height,transform,true).also{bitmap.recycle()}
}

internal class WeeklyFiles(private val activity:Activity) {
    private var reply: MethodChannel.Result?=null
    private var id=""
    private var room=0
    private var offset=0
    private val base get()=activity.filesDir
    private val resolver get()=activity.contentResolver

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        if(reply!=null){result.error("busy","请先完成当前文件操作",null);return}
        try {
            id=weeklyId(call.argument<String>("id")!!)
            if(call.method=="weekPick" || call.method=="mediaPick"){
                room=call.argument<Int>("room")!!.coerceIn(1,8)
                offset=call.argument<Int>("offset")!!
                require(offset>=0)
                val intent=Intent(Intent.ACTION_OPEN_DOCUMENT).apply{
                    type="*/*"
                    addCategory(Intent.CATEGORY_OPENABLE)
                    putExtra(Intent.EXTRA_MIME_TYPES,arrayOf("video/*","image/*"))
                    putExtra(Intent.EXTRA_ALLOW_MULTIPLE,room>1)
                }
                reply=result
                activity.startActivityForResult(intent, if (call.method=="mediaPick") 923 else 921)
                return
            }
            val file=movie(base,id)
            require(file.isFile)
            if(call.method=="weekSave"){
                val intent=Intent(Intent.ACTION_CREATE_DOCUMENT).apply{
                    type="video/mp4"
                    putExtra(Intent.EXTRA_TITLE,"Sigma-$id.mp4")
                    addCategory(Intent.CATEGORY_OPENABLE)
                }
                reply=result
                activity.startActivityForResult(intent,922)
            }else{
                val uri=FileProvider.getUriForFile(activity,activity.packageName+".weekly",file)
                val send=Intent(Intent.ACTION_SEND).apply{
                    type="video/mp4"
                    putExtra(Intent.EXTRA_STREAM,uri)
                    clipData=ClipData.newUri(resolver,"Sigma Sports",uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                activity.startActivity(Intent.createChooser(send,"分享运动周报"))
                result.success(true)
            }
        }catch(_:Exception){reply=null;result.error("media","无法打开文件，请检查视频和系统文件选择器",null)}
    }

    fun onResult(code:Int,status:Int,intent:Intent?) {
        val result=reply?:return
        if(status!=Activity.RESULT_OK||intent==null){reply=null;result.success(null);return}
        val batch=mutableListOf<File>()
        thread(name="weekly-import"){
            try{
                if(code==922){
                    checkNotNull(resolver.openOutputStream(checkNotNull(intent.data),"wt")).use { out ->
                        movie(base,id).inputStream().use{it.copyTo(out)}
                    }
                    activity.runOnUiThread{reply=null;result.success(true)}
                    return@thread
                }
                val list=intent.clipData?.let { c -> (0 until c.itemCount).map{c.getItemAt(it).uri} }?:listOfNotNull(intent.data)
                if(list.size>room)throw IllegalArgumentException("本次还可添加 $room 项素材")
                // A workout stages only the selected files. The Dart side moves
                // them into its private album after validating the complete batch.
                val dir=if(code==923) File(activity.cacheDir,"album-$id") else draft(base,id)
                dir.mkdirs()
                val data=JSONArray()
                var size=dir.listFiles()?.sumOf{it.length()}?:0L
                for((i,uri) in list.distinct().withIndex()){
                    val n=offset+i
                    val source=File(dir,"m$n")
                    require(!source.exists())
                    batch.add(source)
                    checkNotNull(resolver.openInputStream(uri)).use{input->
                        source.outputStream().use{out->
                            val buffer=ByteArray(256*1024)
                            while(true){
                                val bytes=input.read(buffer)
                                if(bytes<0)break
                                size+=bytes
                                if(size>1073741824L)throw IllegalArgumentException("本次素材总大小请控制在 1 GiB 内")
                                out.write(buffer,0,bytes)
                            }
                        }
                    }
                    val meta=JSONObject().put("n",n)
                    val isVideo=resolver.getType(uri)?.startsWith("video/")==true
                    val cover=if(isVideo){
                        Frames(source.path).use{frames->
                            require(frames.duration>=250)
                            meta.put("duration",frames.duration).put("video",true)
                            val candidates=JSONArray()
                            // Local luminance variance gives the planner usable frame candidates.
                            var best=-1.0
                            var start=0.0
                            for(j in 0..3){
                                val t=max(0.0,frames.duration/1000.0-3.0)*j/3.0
                                if(t==0.0&&j>0)break
                                val sample=frames.get(t,96)
                                val pixels=IntArray(sample.width*sample.height)
                                sample.getPixels(pixels,0,sample.width,0,0,sample.width,sample.height)
                                sample.recycle()
                                var sum=0.0;var sum2=0.0
                                for(pixel in pixels){
                                    val y=(Color.red(pixel)*3+Color.green(pixel)*6+Color.blue(pixel))/10
                                    sum+=y;sum2+=y*y
                                }
                                val mean=sum/pixels.size
                                val contrast=sqrt(max(0.0,sum2/pixels.size-mean*mean))
                                candidates.put(JSONObject().put("startMs",(t*1000).toInt()).put("brightness",mean.toInt()).put("contrast",contrast.toInt()))
                                val score=contrast-abs(mean-125)*0.15
                                if(score>best){best=score;start=t}
                            }
                            meta.put("candidates",candidates).put("start",(start*1000).roundToInt())
                            frames.get(start,320)
                        }
                    }else{
                        meta.put("duration",0).put("video",false).put("start",0)
                        photo(source)
                    }
                    meta.put("portrait",cover.height>cover.width)
                    val scale=min(1f,320f/max(cover.width,cover.height))
                    val thumb=Bitmap.createScaledBitmap(cover,max(1,(cover.width*scale).toInt()),max(1,(cover.height*scale).toInt()),true)
                    val file=File(dir,"m$n.jpg")
                    batch.add(file)
                    file.outputStream().use{thumb.compress(Bitmap.CompressFormat.JPEG,85,it)}
                    if(thumb!==cover)thumb.recycle()
                    cover.recycle()
                    data.put(meta)
                }
                val response = if(code==923) JSONObject().put("directory",dir.canonicalPath)
                    .put("items",data).toString() else data.toString()
                activity.runOnUiThread{reply=null;result.success(response)}
            }catch(e:Throwable){
                batch.forEach{it.delete()}
                android.util.Log.w("Weekly","Import: "+e.javaClass.simpleName+" at "+e.stackTrace.firstOrNull()?.lineNumber)
                val message=e.message?.takeIf{it.startsWith("本次")||it.startsWith("本期")}?:
                    if(code==922)"保存失败，请检查空间和保存位置" else "素材读取失败，请选择常见图片或至少 0.25 秒的视频"
                activity.runOnUiThread{reply=null;result.error("media",message,null)}
            }
        }
    }
}

