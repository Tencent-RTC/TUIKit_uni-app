package uts.sdk.modules.atomicx.kotlin.callview

import android.content.Context
import android.util.AttributeSet
import android.widget.ImageView
import androidx.constraintlayout.utils.widget.ImageFilterView
import com.tencent.imsdk.v2.V2TIMManager
import com.tencent.imsdk.v2.V2TIMUserFullInfo
import com.tencent.imsdk.v2.V2TIMValueCallback

/**
 * 通话头像视图（对齐原生 impl.view.call.AtomicAvatarView）。
 * 优先用显式 avatarURL，缺省时按 userID 向 IMSDK 拉取资料头像；默认占位走 [CallViewAssets.defaultAvatarImage]。
 */
class CallAvatarView : ImageFilterView {

    private val logger = CallViewLogger.getLogger("CallAvatarView")
    private var currentUserID: String? = null
    private var currentAvatarURL: String = ""
    private var avatarRequestToken: Int = 0

    private val defaultAvatar
        get() = CallViewAssets.defaultAvatarImage

    constructor(context: Context) : super(context) {
        setupUI()
    }

    constructor(context: Context, attrs: AttributeSet?) : super(context, attrs) {
        setupUI()
    }

    constructor(context: Context, attrs: AttributeSet?, defStyleAttr: Int) :
        super(context, attrs, defStyleAttr) {
        setupUI()
    }

    constructor(context: Context, userID: String) : super(context) {
        setupUI()
        loadAvatar(userID)
    }

    fun setUser(userID: String, avatarURL: String = "") {
        if (currentUserID == userID && currentAvatarURL == avatarURL) return
        currentAvatarURL = avatarURL
        loadAvatar(userID, avatarURL)
    }

    /** 本地图片直接写入前调用，同时使旧资料查询和 URL 下载失效。 */
    fun invalidateAvatarRequests() {
        avatarRequestToken++
        CallImageLoader.cancel(this)
        currentUserID = null
        currentAvatarURL = ""
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        currentUserID?.let { loadAvatar(it, currentAvatarURL) }
    }

    override fun onDetachedFromWindow() {
        avatarRequestToken++
        CallImageLoader.cancel(this)
        super.onDetachedFromWindow()
    }

    private fun setupUI() {
        scaleType = ImageView.ScaleType.CENTER_CROP
        setImageDrawable(defaultAvatar)
    }

    private fun loadAvatar(userID: String, avatarURL: String = "") {
        if (userID.isEmpty()) return

        val requestToken = ++avatarRequestToken
        CallImageLoader.cancel(this)
        currentUserID = userID
        setImageDrawable(defaultAvatar)
        if (avatarURL.isNotEmpty()) {
            CallImageLoader.load(context, this, avatarURL, defaultAvatar)
            return
        }

        V2TIMManager.getInstance().getUsersInfo(
            listOf(userID),
            object : V2TIMValueCallback<List<V2TIMUserFullInfo>> {
                override fun onSuccess(infoList: List<V2TIMUserFullInfo>?) {
                    if (requestToken != avatarRequestToken || currentUserID != userID) return

                    val resolvedURL = infoList?.firstOrNull()?.faceUrl.orEmpty()
                    if (resolvedURL.isEmpty()) return

                    CallImageLoader.load(context, this@CallAvatarView, resolvedURL, defaultAvatar)
                }

                override fun onError(code: Int, desc: String?) {
                    logger.info("[CallAvatarView] getUsersInfo failed: code=$code desc=$desc")
                }
            }
        )
    }
}
