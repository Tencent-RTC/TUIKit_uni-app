package uts.sdk.modules.atomicx.kotlin.callview

import android.content.Context
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.widget.ImageView
import com.bumptech.glide.Glide
import com.bumptech.glide.load.engine.DiskCacheStrategy
import com.bumptech.glide.request.RequestOptions

/**
 * callview 包内自带的图片加载器，替换原生 impl.extension.ImageLoader（内部类，aar 外不可访问）。
 * 基于 Glide（已在 config.json 依赖）实现渲染层所需的三种能力：
 *  - [load]      ：加载 url 到 ImageView，失败回退占位 Drawable；
 *  - [cancel]    ：取消某 ImageView 上未完成的请求；
 *  - [loadToFile]：仅下载到磁盘并回调本地文件绝对路径（供背景高斯模糊使用）。
 */
internal object CallImageLoader {

    private val mainHandler = Handler(Looper.getMainLooper())

    fun isAssetPath(path: String): Boolean {
        return path.startsWith("file:///android_asset/")
            || path.startsWith("/android_asset/")
            || path.startsWith("android_asset/")
    }

    fun assetRelativePath(path: String): String {
        return when {
            path.startsWith("file:///android_asset/") -> path.substring("file:///android_asset/".length)
            path.startsWith("/android_asset/") -> path.substring("/android_asset/".length)
            path.startsWith("android_asset/") -> path.substring("android_asset/".length)
            else -> path
        }
    }

    fun normalizeLocalPath(path: String): String {
        if (isAssetPath(path)) return path
        if (!path.startsWith("file:")) return path
        val parsedPath = Uri.parse(path).path
        if (!parsedPath.isNullOrEmpty()) return parsedPath
        return if (path.startsWith("file://")) path.substring(7) else path.substring(5)
    }

    fun load(context: Context, target: ImageView?, url: String?, placeholder: Drawable?) {
        if (target == null) return
        if (url.isNullOrEmpty()) {
            if (placeholder != null) target.setImageDrawable(placeholder)
            return
        }
        try {
            val options = RequestOptions()
                .centerCrop()
                .diskCacheStrategy(DiskCacheStrategy.ALL)
            if (placeholder != null) {
                options.placeholder(placeholder).error(placeholder)
            }
            Glide.with(context.applicationContext)
                .load(url)
                .apply(options)
                .into(target)
        } catch (_: Throwable) {
            if (placeholder != null) target.setImageDrawable(placeholder)
        }
    }

    fun cancel(target: ImageView?) {
        if (target == null) return
        try {
            Glide.with(target.context.applicationContext).clear(target)
        } catch (_: Throwable) {
        }
    }

    fun loadToFile(context: Context, url: String?, onReady: (String) -> Unit) {
        if (url.isNullOrEmpty()) return
        val appContext = context.applicationContext
        Thread {
            try {
                val file = Glide.with(appContext).asFile().load(url).submit().get()
                val path = file?.absolutePath ?: return@Thread
                mainHandler.post { onReady(path) }
            } catch (_: Throwable) {
            }
        }.start()
    }
}
