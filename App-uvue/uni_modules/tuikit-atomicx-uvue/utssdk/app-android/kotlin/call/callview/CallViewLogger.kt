package uts.sdk.modules.atomicx.kotlin.callview

import android.util.Log

/**
 * callview 包内自带的日志工具，替换原生 impl.common.Log（内部类，aar 外不可访问）。
 * 仅写 logcat，保证渲染层日志可本地排查；不影响 UI 行为。
 */
class CallViewLogger private constructor(private val fileName: String) {

    companion object {
        private const val TAG = "CallView"

        @JvmStatic
        fun getLogger(file: String): CallViewLogger = CallViewLogger(file)
    }

    fun info(message: String) {
        Log.i(TAG, "[$fileName] $message")
    }

    fun warn(message: String) {
        Log.w(TAG, "[$fileName] $message")
    }

    fun error(message: String) {
        Log.e(TAG, "[$fileName] $message")
    }
}
