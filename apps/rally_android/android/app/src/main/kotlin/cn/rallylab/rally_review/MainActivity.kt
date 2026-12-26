package cn.rallylab.rally_review

import cn.rallylab.rally_review.weekly.WeeklyFiles
import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.provider.OpenableColumns
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private val weekly by lazy { WeeklyFiles(this) }
    private var pending: MethodChannel.Result? = null
    private var exporting: File? = null
    private var pipe:MethodChannel?=null
    private var openTasks=false

    override fun onCreate(state: Bundle?) {
        openTasks=intent?.action=="cn.rallylab.rally_review.TASKS"
        super.onCreate(state)
        // Discard interrupted imports on the next cold start.
        if (state == null) cacheDir.listFiles()?.filter { it.name.startsWith("rally-clip-") }?.forEach { it.delete() }
        if (state == null) cacheDir.listFiles()?.filter { it.name.matches(Regex("album-w[0-9]+")) }
            ?.forEach { it.deleteRecursively() }
    }

    override fun onNewIntent(intent:Intent) {
        super.onNewIntent(intent)
        if(intent.action=="cn.rallylab.rally_review.TASKS"){
            openTasks=true
            pipe?.invokeMethod("openTasks",null)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine:FlutterEngine) {
        if (ReviewQueue.ui===pipe) ReviewQueue.ui=null
        pipe?.setMethodCallHandler(null)
        pipe=null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "rally/device")
        pipe=channel
        ReviewQueue.init(this)
        ReviewQueue.ui=channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "mediaPick","weekPick","weekShare","weekSave" -> weekly.handle(call,result)
                "root" -> result.success(filesDir.canonicalPath)
                "watch","enqueue","cancel","retry","remove","forget" -> {
                    try {
                        val value=call.arguments as? String ?: ""
                        when(call.method){
                            "watch" -> ReviewQueue.resume()
                            "enqueue" -> ReviewQueue.enqueue(value)
                            "forget" -> ReviewQueue.forget(value)
                            else -> ReviewQueue.change(value,call.method)
                        }
                        result.success(ReviewQueue.snapshot())
                    }catch(_:Exception){result.error("queue","无法更新队列，请检查是否有任务正在使用这份复盘",null)}
                }
                "taskLink" -> {result.success(openTasks);openTasks=false}
                "notifications" -> {
                    if(android.os.Build.VERSION.SDK_INT>=33){
                        val permission=android.Manifest.permission.POST_NOTIFICATIONS
                        if(checkSelfPermission(permission)!=android.content.pm.PackageManager.PERMISSION_GRANTED){
                            requestPermissions(arrayOf(permission),914)
                        }
                    }
                    result.success(null)
                }
                "legacyPages" -> {
                    val f=File(call.arguments as String).canonicalFile
                    if(f.parentFile?.parentFile!=filesDir.canonicalFile || f.name!="review.pdf"){
                        result.success(0)
                        return@setMethodCallHandler
                    }
                    thread{
                        val count=runCatching{
                            val fd=android.os.ParcelFileDescriptor.open(f,android.os.ParcelFileDescriptor.MODE_READ_ONLY)
                            try {
                                val pdf=android.graphics.pdf.PdfRenderer(fd)
                                try { pdf.pageCount } finally { pdf.close() }
                            }finally{fd.close()}
                        }.getOrDefault(0)
                        runOnUiThread{result.success(count)}
                    }
                }
                "export" -> {
                    val file = File(call.arguments as String).canonicalFile
                    if (pending != null || !file.toPath().startsWith(filesDir.canonicalFile.toPath()) || file.name != "review.pdf" || !file.isFile) {
                        result.error("pdf","请重新生成报告",null)
                        return@setMethodCallHandler
                    }
                    pending = result
                    exporting = file
                    try {
                        startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            type = "application/pdf"
                            addCategory(Intent.CATEGORY_OPENABLE)
                            putExtra(Intent.EXTRA_TITLE, "羽球复盘-${System.currentTimeMillis()}.pdf")
                        }, 913)
                    } catch (_: Exception) {
                        pending = null
                        exporting = null
                        result.error("pdf","无法打开系统文件选择器",null)
                    }
                }
                "private" -> {
                    val flag = WindowManager.LayoutParams.FLAG_SECURE
                    if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
                    result.success(null)
                }
                "pick" -> {
                    if (pending != null) {
                        result.error("busy", "请先完成选片", null)
                    } else {
                        pending = result
                        val pick = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            type = "video/*"
                            addCategory(Intent.CATEGORY_OPENABLE)
                        }
                        try {
                            startActivityForResult(pick, 912)
                        } catch (_: Exception) {
                            pending = null
                            result.error("picker", "无法启动系统视频选择器", null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onActivityResult(code: Int, status: Int, data: Intent?) {
        if(code==921 || code==922 || code==923){ weekly.onResult(code,status,data);return }
        if (code != 912 && code != 913) {
            super.onActivityResult(code, status, data)
            return
        }
        val result = pending ?: return
        val uri = data?.data
        val export = exporting
        exporting = null
        if (status != Activity.RESULT_OK || uri == null) {
            pending = null
            result.success(null)
            return
        }
        thread {
            var temp: File? = null
            try {
                if (code == 913) {
                    requireNotNull(contentResolver.openOutputStream(uri,"wt")).use { out ->
                        requireNotNull(export).inputStream().use { it.copyTo(out) }
                    }
                    runOnUiThread { pending = null; result.success(true) }
                    return@thread
                }
                val name = contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                    if (it.moveToFirst()) it.getString(0) else null
                } ?: "match.mp4"
                val file = File.createTempFile("rally-clip-", ".video", cacheDir)
                temp = file
                requireNotNull(contentResolver.openInputStream(uri)).use { input ->
                    file.outputStream().use { output ->
                        val buffer = ByteArray(256 * 1024)
                        var size = 0L
                        while (true) {
                            val count = input.read(buffer)
                            if (count < 0) break
                            size += count
                            if (size > 1073741824L) throw TooLarge()
                            output.write(buffer, 0, count)
                        }
                    }
                }
                runOnUiThread {
                    pending = null
                    result.success(mapOf("name" to name, "path" to file.absolutePath))
                }
            } catch (e: Exception) {
                temp?.delete()
                runOnUiThread {
                    pending = null
                    result.error("file", if (e is TooLarge) "视频超过 1 GiB，请先裁剪" else "视频读取失败，请检查文件和可用空间", null)
                }
            }
        }
    }
    private class TooLarge : Exception()
}
