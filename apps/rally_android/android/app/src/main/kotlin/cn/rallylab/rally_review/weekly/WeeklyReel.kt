package cn.rallylab.rally_review.weekly

import android.graphics.*
import cn.rallylab.rally_review.Frames
import org.json.JSONObject
import java.io.File
import kotlin.math.*

internal class WeeklyReel {
    private val bg=0xff0d1513.toInt()
    private val acid=0xffb8f25a.toInt()
    private val soft=0xffc9d6cc.toInt()
    private val frame=Bitmap.createBitmap(W,H,Bitmap.Config.ARGB_8888)
    private val canvas=Canvas(frame)
    private val paint=Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    private val bold=Typeface.create("sans-serif",Typeface.BOLD)
    private val shade=LinearGradient(0f,0f,0f,H.toFloat(),
        intArrayOf(0xa008100e.toInt(),0x0608100e,0x1808100e,0xef08100e.toInt()),
        floatArrayOf(0f,.22f,.55f,1f),Shader.TileMode.CLAMP)
    private fun text(s:String,x:Float,y:Float,size:Float,color:Int=Color.WHITE,maxWidth:Float=620f) {
        paint.color=color;paint.typeface=bold;paint.textSize=size
        val width=paint.measureText(s)
        if(width>maxWidth)paint.textSize=size*maxWidth/width
        canvas.drawText(s,x,y,paint)
    }
    private fun bar(x:Float,y:Float,w:Float,h:Float,color:Int){
        paint.color=color
        canvas.drawRoundRect(x,y,x+w,y+h,6f,6f,paint)
    }
    private val ambient=Bitmap.createBitmap(14,24,Bitmap.Config.ARGB_8888)
    private val ambientCanvas=Canvas(ambient)
    private fun image(bitmap:Bitmap,t:Float,portrait:Boolean){
        // Use a low-resolution sample behind wide shots, preserving their field of view.
        if(!portrait){
            paint.color=Color.WHITE
            ambientCanvas.drawBitmap(bitmap,null,Rect(0,0,14,24),paint)
            canvas.drawBitmap(ambient,null,Rect(-60,-60,W+60,H+60),paint)
            canvas.drawColor(0x99081310.toInt())
        }
        val scale=if(portrait)max(W.toFloat()/bitmap.width,H.toFloat()/bitmap.height)
            else min(W.toFloat()/bitmap.width,700f/bitmap.height)
        val zoom=scale*(1f+(if(portrait).046f else .019f)*t)
        val halfW=bitmap.width*zoom/2
        val halfH=bitmap.height*zoom/2
        paint.color=Color.WHITE
        val cx=360f;val cy=if(portrait)640f else 603f
        canvas.drawBitmap(bitmap,null,RectF(cx-halfW,cy-halfH,cx+halfW,cy+halfH),paint)
        if(!portrait){
            bar(50f,cy-halfH-22f,112f,5f,acid)
            bar(50f,cy+halfH+16f,620f,2f,0x50ffffff)
        }
        paint.shader=shade
        canvas.drawRect(0f,0f,W.toFloat(),H.toFloat(),paint)
        paint.shader=null
    }

    private fun title(plan:JSONObject,t:Float,ending:Boolean){
        val ease=1-(1-t.coerceIn(0f,1f)).pow(3)
        val stats=plan.getJSONArray("stats")
        val runs=plan.getJSONArray("bars")
        paint.shader=RadialGradient(635f,330f,750f,0xff29412f.toInt(),bg,Shader.TileMode.CLAMP)
        canvas.drawRect(0f,0f,720f,1280f,paint);paint.shader=null
        paint.style=Paint.Style.STROKE;paint.strokeWidth=2f;paint.color=0x3089d861
        repeat(14){i->
            val x=710f+i*18f-t*70f
            canvas.drawCircle(x,190f,275f,paint)
        }
        paint.style=Paint.Style.FILL
        text(if(ending)"WEEK  /  STATS" else "WEEKLY  /  RECAP",50f,240f,28f,acid)
        text(if(ending)"这周的足迹" else plan.getString("title"),50f,365f+35*(1-ease),84f)
        text(plan.getString("period"),50f,435f,32f,soft)
        if(!ending) {
            val km=plan.optString("distance")
            val sports=plan.getString("sports")
            text(if(km.isBlank())sports else "$sports    ·    $km",50f,560f,40f)
            text(plan.getString("headline"),50f,706f,82f,acid)
            text(plan.getString("tagline"),50f,820f,39f)
            for(i in 0..6){
                val h=5f+155f*runs.getDouble(i).toFloat()*ease
                bar(52f+89*i,1080f-h,69f,h,if(h>6)acid else 0x40ffffff)
                text("一二三四五六日"[i].toString(),74f+89*i,1120f,22f,soft)
            }
            text("每日运动时长",50f,902f,22f,soft)
        }else{
            for(i in 0 until stats.length()){
                val row=stats.getJSONObject(i)
                val y=540f+125f*i+30f*(1-ease)
                text(row.getString("name"),50f,y,29f,soft,220f)
                text(row.getString("value"),294f,y,46f,acid,366f)
                bar(50f,y+31f,616f,2f,0x30ffffff)
            }
            text(plan.getString("closing"),50f,1120f,39f)
        }
    }

    fun create(base:File,id:String,progress:(Int)->Unit){
        val dir=draft(base,id)
        val plan=JSONObject(File(dir,"plan.json").readText())
        val scenes=plan.getJSONArray("scenes")
        require(scenes.length() in 1..8)
        val durations=IntArray(scenes.length()){i->
            val ms=scenes.getJSONObject(i).getInt("length")
            require(ms in 250..5000)
            (ms*FPS/1000f).roundToInt()
        }
        val intro=FPS*2
        val total=intro+durations.sum()+FPS*3
        require(total<=FPS*31)
        val output=movie(base,id)
        output.parentFile!!.mkdirs()
        val temp=File(dir,"draft.mp4")
        var index=-1
        var video:Frames?=null
        var still:Bitmap?=null
        var previous=-1
        try {
            ReelEncoder().write(temp,total){number->
                val pct=number*99/total
                progress(if(previous==pct)-1 else pct)
                previous=pct
                canvas.drawColor(bg)
                var left=number-intro
                var current=0
                while(current<durations.size && left>=durations[current]){
                    left-=durations[current];current++
                }
                val pos:Int
                val len:Int
                if(number<intro){
                    pos=number;len=intro
                    title(plan,number.toFloat()/intro,false)
                }else if(current==durations.size){
                    pos=left;len=FPS*3
                    title(plan,left.toFloat()/len,true)
                }else{
                    pos=left;len=durations[current]
                    val row=scenes.getJSONObject(current)
                    if(index!=current){
                        index=current
                        video?.close();video=null
                        still?.recycle();still=null
                        val path=File(dir,"m"+row.getInt("n"))
                        if(row.getBoolean("video"))video=Frames(path.path) else still=photo(path)
                    }
                    val t=left.toFloat()/len
                    val b=still?:video!!.get(row.getInt("start")/1000.0+left.toDouble()/FPS,1280)
                    image(b,t,b.height>b.width)
                    if(still==null)b.recycle()
                    text("0${current+1}   /   0${durations.size}",50f,235f,28f,acid)
                    text(row.getString("caption"),50f,1035f+24f*max(0f,1-t*6),58f)
                    text(plan.getString("period"),50f,1102f,28f,soft)
                }
                text("Σ   SIGMA SPORTS",50f,119f,30f)
                bar(50f,1174f,620f,7f,0x50ffffff)
                bar(50f,1174f,620f*(number+1)/total,7f,acid)
                val fade=min(min(pos,len-1-pos)/4f,1f)
                if(fade<1)canvas.drawColor(Color.argb(((1-fade)*160).toInt(),10,14,13))
                frame
            }
            check(temp.length()>1024)
            check(temp.renameTo(output))
        }finally{
            video?.close();still?.recycle();ambient.recycle();frame.recycle();temp.delete()
        }
    }
}

