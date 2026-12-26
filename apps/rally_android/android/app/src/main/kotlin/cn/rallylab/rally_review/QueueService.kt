package cn.rallylab.rally_review

import cn.rallylab.rally_review.weekly.*
import android.app.*
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import kotlin.concurrent.thread

// Lifecycle and mutations are serialized on the Android main looper. Only
// transitions are persisted. A new Activity can subscribe without owning the work.
internal object ReviewQueue {
    private lateinit var app: Context
    private val tasks = mutableListOf<JSONObject>()
    private val store get() = app.getSharedPreferences("review-queue",Context.MODE_PRIVATE)
    var ui:MethodChannel?=null
    var service:QueueService?=null
    private val supported = setOf("analyze","report","coach","weekly")
    private var starting=false

    fun init(context:Context) {
        if(::app.isInitialized)return
        app=context.applicationContext
        val saved=JSONArray(store.getString("records","[]")!!)
        for(i in 0 until saved.length()){
            val t=saved.getJSONObject(i)
            // Drop obsolete transfer metadata. Staged clips remain available for
            // an explicit local retry and can never restart a network transfer.
            t.remove("host")
            t.remove("job")
            t.remove("remoteId")
            val id=t.getString("id")
            val dir=File(app.filesDir,id)
            if(t.getString("kind")=="upload" && id.matches(Regex("phone[0-9]+"))
                && File(dir,"video.mp4").isFile && !File(dir,"job.json").exists()){
                t.put("kind","analyze")
                state(t,"failed","旧版任务已停止，可重试本机分析（限 90 秒）")
            }
            if(t.getString("kind") !in supported) continue
            if(t.getString("kind") !in listOf("analyze","weekly") && t.getString("state")!="done" &&
                !File(dir,"job.json").isFile){
                state(t,"cancelled","缺少本机复盘，请从相册导入视频")
            }
            tasks.add(t)
        }
        recover()
    }

    private fun recover() {
        for (task in tasks.filter{it.getString("state")=="running"}) {
            val kind=task.getString("kind")
            val dir=File(app.filesDir,task.getString("id"))
            val output=File(dir,task.getString("key"))
            // Never automatically replay a possibly billed API call.
            when {
                kind=="weekly" && movie(app.filesDir,task.getString("id")).isFile ->
                    state(task,"done","周报视频已完成")
                kind=="analyze" && File(dir,"job.json").isFile ->
                    state(task,"done","复盘已保存")
                kind in listOf("report","coach") && File(output,"review.pdf").isFile ->
                    state(task,"done","报告已生成")
                kind=="coach" ->
                    state(task,"failed","上次点评中断，请核对是否已计费后再重试")
                else -> state(task,"queued","等待恢复")
            }
        }
        save()
    }

    fun next()=tasks.firstOrNull {it.getString("state")=="queued"}
    fun snapshot()=JSONArray(tasks).toString()
    fun publish(){ui?.invokeMethod("tasks",snapshot())}
    fun save(){
        store.edit().putString("records",snapshot()).apply()
        publish()
    }
    fun state(t:JSONObject,status:String,stage:String) {
        t.put("state",status).put("stage",stage).put("updated",System.currentTimeMillis())
            .put("progress",if(status=="done")100 else 0)
    }
    fun resume(){
        if(service!=null || starting || next()==null)return
        starting=true
        try {
            app.startForegroundService(Intent(app,QueueService::class.java))
        }catch(_:Exception){ unavailable() }
    }
    fun started(s:QueueService){
        starting=false
        service=s
    }
    fun unavailable(){
        starting=false
        for(t in tasks.filter{it.getString("state")=="queued"}){
            state(t,"failed","后台服务未启动，请打开应用后重试")
        }
        save()
    }
    fun disconnected(s:QueueService){
        if(service!==s)return
        service=null
        recover()
    }
    fun enqueue(payload:String){
        val task=JSONObject(payload)
        val key=task.getString("key")
        require(key.matches(Regex("q[0-9]+")) && tasks.none {it.getString("key")==key})
        if(task.getString("kind")=="weekly"){
            val id=weeklyId(task.getString("id"))
            require(tasks.none{it.getString("id")==id})
            require(File(draft(app.filesDir,id),"plan.json").isFile)
        }else require(task.getString("id").matches(Regex("phone[0-9]+|[a-f0-9]{32}")))
        require(task.getString("kind") in supported)
        state(task,"queued","等待执行")
        tasks.add(task)
        save()
        resume()
    }
    fun change(key:String,op:String){
        val t=tasks.firstOrNull{it.getString("key")==key} ?: return
        val st=t.getString("state")
        when(op){
            "cancel" -> when(st){
                "running" -> { service?.cancel(t); return }
                "queued" -> {state(t,"cancelled","已取消");cleanup(t)}
                else -> return
            }
            "retry" -> {
                if(st!="failed")return
                tasks.remove(t)
                state(t,"queued","等待重试")
                tasks.add(t)
            }
            "remove" -> {
                if(st=="running"||st=="queued")return
                tasks.remove(t)
                cleanup(t)
            }
            else -> return
        }
        save()
        resume()
    }
    fun cleanup(t:JSONObject){
        val dir=File(app.filesDir,t.getString("id"))
        val kind=t.getString("kind")
        if(kind=="weekly"){
            draft(app.filesDir,t.getString("id")).deleteRecursively()
            movie(app.filesDir,t.getString("id")).delete()
        }else if(kind=="analyze"){
            if(dir.name.startsWith("phone") && !File(dir,"job.json").exists())dir.deleteRecursively()
        }else if(kind=="report"||kind=="coach"){
            File(dir,t.getString("key")).deleteRecursively()
        }
    }
    fun forget(id:String){
        require(tasks.none{it.getString("id")==id && it.getString("state") in listOf("running","queued")})
        tasks.removeAll{it.getString("id")==id}
        save()
    }
}

class QueueService:Service(){
    private val queue=ReviewQueue
    private val handler=Handler(Looper.getMainLooper())
    private var engine:FlutterEngine?=null
    private var channel:MethodChannel?=null
    private var lock:PowerManager.WakeLock?=null
    private var current:JSONObject?=null
    private var lastUpdate=0L
    private var stopped=false
    @Volatile private var cancelled=false
    private val manager by lazy {getSystemService(NotificationManager::class.java)}
    private val channelId="review-jobs"
    private val notice=7021

    override fun onBind(intent:Intent?)=null

    override fun onCreate(){
        super.onCreate()
        queue.init(this)
        queue.started(this)
        manager.createNotificationChannel(NotificationChannel(channelId,"后台复盘",NotificationManager.IMPORTANCE_LOW))
    }

    private fun notification(stage:String,progress:Int):Notification{
        val intent=Intent(this,MainActivity::class.java).apply {
            action="cn.rallylab.rally_review.TASKS"
            flags=Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        return Notification.Builder(this,channelId)
            .setSmallIcon(R.drawable.ic_status)
            .setContentTitle("Sigma Sports · 后台任务")
            .setContentText(if(progress>0)"$stage · $progress%" else stage)
            .setProgress(100,progress,progress==0)
            .setOngoing(true).setOnlyAlertOnce(true)
            .setContentIntent(PendingIntent.getActivity(this,14,intent,PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
            .build()
    }

    private fun foreground(){
        val message=notification("正在准备任务",0)
        if(Build.VERSION.SDK_INT>=29){
            val type=if(Build.VERSION.SDK_INT>=35)
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROCESSING else ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
            startForeground(notice,message,type)
        } else startForeground(notice,message)
    }

    override fun onStartCommand(intent:Intent?,flags:Int,startId:Int):Int {
        if(stopped)return START_NOT_STICKY
        try {
            foreground()
            if(engine==null){
                val flutter=FlutterEngine(applicationContext)
                engine=flutter
                channel=MethodChannel(flutter.dartExecutor.binaryMessenger,"rally/worker").also { pipe ->
                    pipe.setMethodCallHandler { call,result ->
                        when(call.method){
                            "ready" -> {result.success(filesDir.canonicalPath);handler.post{advance()}}
                            "progress" -> {
                                progress(call.argument<Int>("percent")!!,call.argument<String>("stage")!!)
                                result.success(null)
                            }
                            "analyze","generate" -> {
                                val task=current
                                if(task==null){result.error("done","任务已结束",null);return@setMethodCallHandler}
                                val data=call.argument<String>("data")
                                val dir=File(filesDir,task.getString("id"))
                                thread(name="rally-model"){
                                    android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_BACKGROUND)
                                    val error=try{
                                        checkActive()
                                        if(data==null){
                                            var last=-1
                                            LocalEngine(applicationContext){ value ->
                                                checkActive()
                                                val pct=(value*96).toInt()
                                                if(pct!=last){
                                                    last=pct
                                                    handler.post{if(current===task)progress(pct,"提取球路和人体骨架")}
                                                }
                                            }.run(dir,task.getInt("players"))
                                        }else{
                                            val dest=File(dir,task.getString("key"))
                                            dest.mkdirs()
                                            IllustratedReport().create(dir,dest,data){ page,total ->
                                                checkActive()
                                                handler.post{if(current===task)progress(70+page*29/total,"绘制图文报告 · ${page+1}/$total")}
                                            }
                                        }
                                        null
                                    }catch(e:Throwable){
                                        when(e){
                                            is ReviewError -> e.message
                                            is OutOfMemoryError -> "手机可用内存不足，请缩短片段"
                                            is ai.onnxruntime.OrtException -> "模型推理失败，请检查视频"
                                            else -> "处理失败，请检查视频格式和可用空间"
                                        }
                                    }
                                    handler.post{
                                        if(current===task&&!stopped){
                                            if(error==null)result.success(null) else result.error("process",error,null)
                                        }
                                    }
                                }
                            }
                            else -> result.notImplemented()
                        }
                    }
                }
                val path=FlutterInjector.instance().flutterLoader().findAppBundlePath()
                flutter.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(path,"queueMain"))
                handler.postDelayed({if(!stopped&&current==null){queue.unavailable();finishService()}},30000)
            }
        } catch(_:Exception){queue.unavailable();finishService()}
        return START_NOT_STICKY
    }

    private fun checkActive(){
        if(cancelled)throw ReviewError("已取消")
    }
    private fun advance(){
        if(stopped||current!=null)return
        val task=queue.next()
        if(task==null){finishService();return}
        current=task
        cancelled=false
        queue.state(task,"running","启动任务")
        queue.save()
        try{
            foreground()
            lock=getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK,"rally:review").apply { acquire(2*60*60*1000L) }
            if(task.getString("kind")=="weekly"){
                val id=task.getString("id")
                thread(name="weekly-encode"){
                    android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_BACKGROUND)
                    val success=runCatching {
                        WeeklyReel().create(filesDir,id){ value->
                            checkActive()
                            if(value>=0)handler.post{if(current===task)progress(value,"正在合成运动周报")}
                        }
                    }.onFailure { error -> android.util.Log.w("Weekly","Export: "+error.javaClass.simpleName+" at "+error.stackTrace.firstOrNull()?.lineNumber) }.isSuccess
                    handler.post{
                        if(current===task&&!stopped){
                            when {
                                cancelled -> {queue.state(task,"cancelled","已取消");queue.cleanup(task)}
                                success -> {
                                    queue.state(task,"done","周报视频已完成")
                                    thread{draft(filesDir,id).deleteRecursively()}
                                }
                                else -> queue.state(task,"failed","合成失败，请检查视频格式、H.264 编码能力与手机空间")
                            }
                            complete()
                        }
                    }
                }
                return
            }
            channel!!.invokeMethod("run",task.toString(),object:MethodChannel.Result{
                override fun success(result:Any?){
                    if(current!==task||stopped)return
                    val output=JSONObject(result as String)
                    val failure=output.optString("error")
                    when{
                        output.optBoolean("cancelled") || (cancelled && failure.isNotEmpty()) -> {
                            queue.state(task,"cancelled","已取消")
                            queue.cleanup(task)
                        }
                        failure.isNotEmpty()->queue.state(task,"failed",failure)
                        else -> {
                            queue.state(task,"done",output.optString("stage","已完成"))
                        }
                    }
                    complete()
                }
                override fun error(code:String,message:String?,details:Any?)=failed(task)
                override fun notImplemented()=failed(task)
            })
        }catch(_:Exception){failed(task)}
    }
    private fun failed(task:JSONObject){
        if(current!==task||stopped)return
        queue.state(task,"failed","后台处理异常，请重试")
        complete()
    }
    private fun complete(){
        queue.save()
        current=null
        if(lock?.isHeld==true)lock?.release()
        lock=null
        handler.post{advance()}
    }
    fun cancel(t:JSONObject){
        if(current!==t)return
        cancelled=true
        t.put("stage","正在取消")
        queue.publish()
        channel?.invokeMethod("cancel",null)
    }
    private fun progress(value:Int,stage:String){
        val t=current?:return
        if(cancelled||stopped)return
        val percent=value.coerceIn(0,99)
        t.put("progress",percent).put("stage",stage)
        queue.publish()
        val now=android.os.SystemClock.elapsedRealtime()
        if(now-lastUpdate>750||percent>=98){
            manager.notify(notice,notification(stage,percent))
            lastUpdate=now
        }
    }
    override fun onTimeout(startId:Int,fgsType:Int){
        current?.let {queue.state(it,"failed","系统后台时限已到，请回到应用后重试")}
        queue.save()
        finishService()
    }
    private fun finishService(){
        stopped=true
        cancelled=true
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }
    override fun onDestroy(){
        stopped=true
        cancelled=true
        handler.removeCallbacksAndMessages(null)
        if(lock?.isHeld==true)lock?.release()
        channel?.setMethodCallHandler(null)
        engine?.destroy()
        queue.disconnected(this)
        super.onDestroy()
    }
}
