package uts.sdk.modules.atomicx.kotlin

import android.content.Context
import android.util.AttributeSet
import com.tencent.rtmp.ui.TXCloudVideoView

/**
 * atomicx-core 的 TUIVideoView 属于内部类，无法直接访问，这里基于 TXCloudVideoView 自实现，
 * 与 atomicx-core 中的定义保持一致。
 */
class TUIVideoView @JvmOverloads constructor(
    context: Context,
    attrs: AttributeSet? = null,
) : TXCloudVideoView(context, attrs)
