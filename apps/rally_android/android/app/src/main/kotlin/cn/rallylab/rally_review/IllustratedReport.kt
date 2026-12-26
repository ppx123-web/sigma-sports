package cn.rallylab.rally_review

import android.graphics.*
import android.text.*
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import kotlin.math.*

/** Keep the annotation source and the frame time together. Never borrow joints from a neighbour. */
internal class IllustratedReport {
    private val dark=Color.rgb(14,32,39)
    private val accent=Color.rgb(189,244,99)
    private val green=Color.rgb(14,105,85)
    private val slate=Color.rgb(68,86,94)
    private val orange=Color.rgb(255,150,55)
    private val paper=Color.rgb(244,247,245)
    private val text=TextPaint(Paint.ANTI_ALIAS_FLAG)
    private val pen=Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    private val bones=listOf(5 to 6,5 to 7,7 to 9,6 to 8,8 to 10,5 to 11,6 to 12,11 to 12,11 to 13,13 to 15,12 to 14,14 to 16)
    private lateinit var canvas: Canvas
    private var width=0f
    private var height=0f
    private var cachedTime=-1.0
    private var cachedImage:Bitmap?=null

    private fun rect(x:Int,y:Int,w:Int,h:Int,color:Int,r:Float=0f) {
        pen.style=Paint.Style.FILL
        pen.color=color
        canvas.drawRoundRect(RectF(x.toFloat(),y.toFloat(),(x+w).toFloat(),(y+h).toFloat()),r,r,pen)
    }
    private fun label(s:String,x:Int,y:Int,w:Int,size:Int,color:Int=dark,bold:Boolean=false,lines:Int=1): Int {
        text.textSize=size.toFloat()
        text.color=color
        text.isFakeBoldText=bold
        val layout=StaticLayout.Builder.obtain(s,0,s.length,text,w).setIncludePad(false)
            .setLineSpacing(3f,1f).setMaxLines(lines).setEllipsize(TextUtils.TruncateAt.END).build()
        canvas.save()
        canvas.translate(x.toFloat(),y.toFloat())
        layout.draw(canvas)
        canvas.restore()
        return y+layout.height
    }

    private fun frame(video:Frames, info:JSONObject,x:Int,y:Int,w:Int,h:Int,zoom:Boolean,hot:Int) {
        val time=info.getDouble("time")
        if (cachedTime != time) {
            cachedImage?.recycle()
            cachedImage=video.get(time,1920)
            cachedTime=time
        }
        val bitmap=requireNotNull(cachedImage)
        val pose=info.optJSONObject("pose")
        val box=pose?.getJSONArray("box")
        val target=RectF(x.toFloat(),y.toFloat(),(x+w).toFloat(),(y+h).toFloat())
        val src=RectF(0f,0f,width,height)
        if (zoom && box!=null) {
            val cx=(box.getInt(0)+box.getInt(2))/2f
            val cy=(box.getInt(1)+box.getInt(3))/2f
            val scale=min(w/(1.23f*max(1,box.getInt(2)-box.getInt(0))),h/(1.21f*max(1,box.getInt(3)-box.getInt(1))))
            val sw=min(width,w/scale)
            val sh=min(height,h/scale)
            val left=(cx-sw/2).coerceIn(0f,width-sw)
            val top=(cy-sh/2).coerceIn(0f,height-sh)
            src.set(left,top,left+sw,top+sh)
        }
        val matrix=Matrix().apply { setRectToRect(src,target,Matrix.ScaleToFit.CENTER) }
        val projected=RectF(0f,0f,width,height)
        matrix.mapRect(projected)
        canvas.save()
        canvas.clipRect(target)
        canvas.drawColor(dark)
        pen.color=Color.WHITE
        pen.style=Paint.Style.FILL
        canvas.drawBitmap(bitmap,null,projected,pen)
        fun point(row:JSONArray):PointF {
            val v=floatArrayOf(row.getDouble(0).toFloat(),row.getDouble(1).toFloat())
            matrix.mapPoints(v)
            return PointF(v[0],v[1])
        }
        if (pose!=null) {
            val kp=pose.getJSONArray("kp")
            val points=Array<PointF?>(17) { i->
                val row=kp.getJSONArray(i)
                if(row.getDouble(2)>=.4)point(row) else null
            }
            pen.strokeCap=Paint.Cap.ROUND
            for((a,b) in bones){
                val p=points[a]?:continue
                val q=points[b]?:continue
                pen.strokeWidth=if(zoom) 7f else 5f
                pen.color=0x99000000.toInt()
                canvas.drawLine(p.x,p.y,q.x,q.y,pen)
                pen.color=accent
                pen.strokeWidth=if(zoom) 4f else 3f
                canvas.drawLine(p.x,p.y,q.x,q.y,pen)
            }
            for(i in 5..16){
                val p=points[i]?:continue
                pen.style=Paint.Style.FILL
                pen.color=dark
                canvas.drawCircle(p.x,p.y,if(zoom)6f else 4f,pen)
                pen.color=Color.WHITE
                canvas.drawCircle(p.x,p.y,if(zoom)4f else 2.5f,pen)
                if(i==hot){
                    pen.style=Paint.Style.STROKE
                    pen.color=orange
                    pen.strokeWidth=5f
                    canvas.drawCircle(p.x,p.y,if(zoom)19f else 14f,pen)
                }
            }
        }
        info.optJSONArray("point")?.let {
            val p=point(it)
            pen.style=Paint.Style.STROKE
            pen.color=Color.CYAN
            pen.strokeWidth=3f
            canvas.drawCircle(p.x,p.y,11f,pen)
        }
        canvas.restore()
    }

    private fun mobileFrame(video:Frames, info:JSONObject, image:File, zoom:Boolean, hot:Int) {
        val pageCanvas=canvas
        val w=if(zoom) 440 else 640
        val h=if(zoom) 330 else 360
        val photo=Bitmap.createBitmap(w*2,h*2,Bitmap.Config.ARGB_8888)
        try {
            canvas=Canvas(photo)
            canvas.scale(2f,2f)
            frame(video,info,0,0,w,h,zoom,hot)
            image.outputStream().use { check(photo.compress(Bitmap.CompressFormat.JPEG,90,it)) }
        } finally { canvas=pageCanvas;photo.recycle() }
    }

    private fun render(video:Frames, shot:JSONObject, index:Int,total:Int, dir:File) {
        canvas.drawColor(paper)
        rect(0,0,1080,162,dark)
        rect(46,30,12,27,accent)
        label("RALLY LAB    /    羽球技术复盘",74,27,615,24,accent,true)
        label(shot.getString("source"),672,27,358,22,Color.WHITE)
        label("第 ${shot.getInt("n")} 拍   ${shot.getString("athlete")}  ·  ${shot.getString("label")}",46,76,982,41,Color.WHITE,true)
        val phases=shot.getJSONArray("phases")
        val hot=shot.optInt("joint",-1)
        val contact=phases.getJSONObject(1)
        frame(video,contact,46,185,633,356,false,hot)
        mobileFrame(video,contact,File(dir,"shot-$index-wide.jpg"),false,hot)
        frame(video,contact,689,185,345,356,true,hot)
        label(shot.getString("caption"),46,553,985,22,slate,true)
        for(i in 0..2) {
            val row=phases.getJSONObject(i)
            val x=46+333*i
            frame(video,row,x,605,322,247,true,if(i==1)hot else -1)
            mobileFrame(video,row,File(dir,"shot-$index-$i.jpg"),true,if(i==1)hot else -1)
            label(row.getString("title")+"   "+row.getString("stamp"),x,860,320,22,green,true)
            label(row.optString("stat"),x,895,322,19,slate,false,2)
        }
        rect(46,967,988,460,Color.WHITE,24f)
        val rows=listOf("观察依据" to "basis","问题与影响" to "issue","怎么改" to "fix","专项练习" to "drill","下次检查" to "check")
        var y=989
        for((title,key) in rows){
            label(title,70,y,130,23,green,true)
            val end=label(shot.getString(key),210,y,802,23,dark,false,if(key=="fix")3 else 2)
            y=max(y+65,end+17)
        }
        label(shot.getString("caution"),46,1441,982,20,slate,false,2)
        label("绿色  人体骨架      蓝圈  球位      橙圈  观察关节      角度为二维投影",46,1493,870,18,slate)
        label("$index / $total",951,1492,105,19,green,true)
    }

    fun create(source:File,dir:File,data:String,progress:(Int,Int)->Unit) {
        val obj=JSONObject(data)
        width=obj.getInt("width").toFloat()
        height=obj.getInt("height").toFloat()
        val shots=obj.getJSONArray("shots")
        require(shots.length() in 1..24)
        val temp=File(dir,"review.part")
        val dest=File(dir,"review.pdf")
        val page=Bitmap.createBitmap(1080,1528,Bitmap.Config.ARGB_8888)
        canvas=Canvas(page)
        try {
            Frames(File(source,"video.mp4").path).use { video ->
                for (i in 0 until shots.length()){
                    progress(i,shots.length())
                    render(video,shots.getJSONObject(i),i+1,shots.length(),dir)
                    File(dir,"page-$i.jpg").outputStream().use {
                        check(page.compress(Bitmap.CompressFormat.JPEG,94,it))
                    }
                }
            }
            File(dir,"content.json").writeText(data)
            writePdf(temp,List(shots.length()){File(dir,"page-$it.jpg")})
            check(temp.renameTo(dest))
        } finally { cachedImage?.recycle();page.recycle();temp.delete() }
    }

    // Embed each preview JPEG unchanged. Android's PdfDocument defers bitmap reads
    // until writeTo(), which makes reusing a mutable page unsafe.
    private fun writePdf(file:File, images:List<File>) {
        file.outputStream().use { out ->
            val offsets=mutableListOf<Long>()
            fun ascii(value:String) = out.write(value.toByteArray(Charsets.US_ASCII))
            fun start() {
                offsets.add(out.channel.position())
                ascii("${offsets.size} 0 obj\n")
            }
            ascii("%PDF-1.4\n")
            start()
            ascii("<< /Type /Catalog /Pages 2 0 R >>\nendobj\n")
            val refs=images.indices.joinToString(" ") { "${3+it*3} 0 R" }
            start()
            ascii("<< /Type /Pages /Count ${images.size} /Kids [$refs] >>\nendobj\n")
            for ((i,image) in images.withIndex()) {
                val id=3+3*i
                start()
                ascii("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 540 764] /Resources << /XObject << /Img ${id+2} 0 R >> >> /Contents ${id+1} 0 R >>\nendobj\n")
                val paint="q 540 0 0 764 0 0 cm /Img Do Q\n"
                start()
                ascii("<< /Length ${paint.length} >>\nstream\n${paint}endstream\nendobj\n")
                start()
                ascii("<< /Type /XObject /Subtype /Image /Width 1080 /Height 1528 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ${image.length()} >>\nstream\n")
                image.inputStream().use { it.copyTo(out) }
                ascii("\nendstream\nendobj\n")
            }
            val pos=out.channel.position()
            val count=offsets.size+1
            ascii("xref\n0 $count\n0000000000 65535 f \n")
            for(offset in offsets) ascii("${offset.toString().padStart(10,'0')} 00000 n \n")
            ascii("trailer\n<< /Size $count /Root 1 0 R >>\nstartxref\n$pos\n%%EOF\n")
        }
    }
}
