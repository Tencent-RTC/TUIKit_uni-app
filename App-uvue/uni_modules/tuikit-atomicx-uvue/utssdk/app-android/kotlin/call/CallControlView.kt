package uts.sdk.modules.atomicx.kotlin

import android.content.Context
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import com.bumptech.glide.Glide
import com.google.gson.Gson
import com.google.gson.reflect.TypeToken
import uts.sdk.modules.atomicx.kotlin.callview.CallImageLoader

/**
 * uniapp 侧自建的通话控制面板原生容器（替换原 nvue `CallControlPanel`，解决 nvue 过渡掉帧）。
 *
 * 职责边界：只做「容器 + 渲染 + 原生动画」，不含任何业务逻辑。
 * 由上层（nvue 适配壳）通过 [setPanelData] 下发整块布局数据（模式 / 行 / 按钮图标+文案+状态），
 * 原生据此构建按钮并以原生动画完成：沉浸态进出（滑出淡出）、收起↔展开、单排↔双排、按钮点按反馈。
 * 按钮点击经 [CallControlTapListener.onButtonTap] 回传，空隙点击经 [onSurfaceTap] 回传，业务动作仍由上层执行。
 */
class CallControlView(context: Context) : FrameLayout(context) {

    private val appContext = context.applicationContext
    private val gson = Gson()

    private val contentLayout = LinearLayout(context)

    private val cells = mutableMapOf<String, ControlCell>()
    private var currentSignature = ""
    private var showBackground = false
    private var mode = "expanded"
    private var bottomInsetPx = 0

    private var tapListener: CallControlTapListener? = null

    init {
        setBackgroundColor(Color.TRANSPARENT)

        contentLayout.orientation = LinearLayout.VERTICAL
        contentLayout.gravity = Gravity.BOTTOM
        contentLayout.layoutTransition = null
        addView(
            contentLayout,
            LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT, Gravity.BOTTOM)
        )

        isClickable = true
        setOnClickListener { tapListener?.onSurfaceTap() }
    }

    fun setTapListener(listener: CallControlTapListener) {
        this.tapListener = listener
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        refreshBottomInset()
        requestApplyInsets()
    }

    override fun onApplyWindowInsets(insets: WindowInsets): WindowInsets {
        refreshBottomInset(insets)
        return super.onApplyWindowInsets(insets)
    }

    fun setPanelData(data: Any?) {
        val json = data as? String ?: return
        if (json.isEmpty()) return
        val root = try {
            gson.fromJson<Map<String, Any>>(json, object : TypeToken<Map<String, Any>>() {}.type)
        } catch (e: Exception) {
            return
        } ?: return

        mode = (root["mode"] as? String) ?: "expanded"
        showBackground = (root["background"] as? Boolean) ?: false
        val rows = parseRows(root["rows"])

        // 沉浸态隐藏：保留当前按钮视图，整体淡出 + 下滑（原生过渡），不清空以便返回时淡入
        if (mode == "hidden") {
            applyModeVisibility(MODE_FADE_MS)
            return
        }

        val signature = buildSignature(rows)
        var crossfade = false
        if (signature == currentSignature && contentLayout.childCount > 0) {
            updateStates(rows)
        } else {
            crossfade = contentLayout.childCount > 0 && contentLayout.alpha > 0.5f
            currentSignature = signature
            rebuild(rows)
        }
        if (crossfade) {
            contentLayout.animate().cancel()
            contentLayout.alpha = 0f
            contentLayout.translationY = 0f
            applyModeVisibility(REBUILD_FADE_MS)
        } else {
            applyModeVisibility(MODE_FADE_MS)
        }
    }

    // region layout build

    private fun rebuild(rows: List<PanelRow>) {
        contentLayout.removeAllViews()
        val desiredKeys = rows.flatMap { row -> row.items.map { it.key } }.toSet()
        cells.keys.filter { it !in desiredKeys }.forEach { cells.remove(it) }

        refreshBottomInset()
        applyContentPadding()

        rows.forEachIndexed { index, row ->
            val rowView = buildRow(row)
            val params = LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT)
            if (index > 0) params.topMargin = rpx(52f)
            contentLayout.addView(rowView, params)
        }
    }

    private fun updateStates(rows: List<PanelRow>) {
        rows.forEach { row ->
            row.items.forEach { item -> cells[item.key]?.configure(item) }
        }
    }

    private fun buildRow(row: PanelRow): LinearLayout {
        val rowLayout = LinearLayout(context)
        rowLayout.orientation = LinearLayout.HORIZONTAL
        rowLayout.gravity = Gravity.CENTER_VERTICAL

        val items = row.items
        val firstArrow = row.kind == "mini" && items.isNotEmpty() && items.first().arrow

        if (firstArrow) {
            val arrowItem = items.first()
            val arrowCell = obtainCell(arrowItem)
            val arrowParams = LinearLayout.LayoutParams(rpx(56f), LayoutParams.WRAP_CONTENT)
            arrowParams.marginStart = rpx(20f)
            rowLayout.addView(arrowCell, arrowParams)
            items.drop(1).forEach { item ->
                rowLayout.addView(obtainCell(item), weightParams())
            }
        } else {
            items.forEach { item ->
                rowLayout.addView(obtainCell(item), weightParams())
            }
        }
        return rowLayout
    }

    private fun weightParams(): LinearLayout.LayoutParams {
        val params = LinearLayout.LayoutParams(0, LayoutParams.WRAP_CONTENT, 1f)
        params.gravity = Gravity.CENTER
        return params
    }

    private fun obtainCell(item: PanelItem): ControlCell {
        val parent = cells[item.key]?.parent as? ViewGroup
        parent?.removeView(cells[item.key])
        val cell = cells[item.key] ?: ControlCell(context).also { cells[item.key] = it }
        cell.rpx = { value -> rpx(value) }
        cell.configure(item)
        return cell
    }

    private fun applyModeVisibility(durationMs: Long) {
        val hidden = mode == "hidden"
        contentLayout.background = if (showBackground && !hidden) {
            GradientDrawable().apply {
                setColor(0x14FFFFFF)
                cornerRadii = floatArrayOf(
                    rpx(44f).toFloat(), rpx(44f).toFloat(),
                    rpx(44f).toFloat(), rpx(44f).toFloat(),
                    0f, 0f, 0f, 0f
                )
            }
        } else {
            null
        }
        contentLayout.animate()
            .alpha(if (hidden) 0f else 1f)
            .translationY(if (hidden) rpx(60f).toFloat() else 0f)
            .setDuration(durationMs)
            .start()
    }

    // endregion

    // region parse

    private fun parseRows(raw: Any?): List<PanelRow> {
        val list = raw as? List<*> ?: return emptyList()
        return list.mapNotNull { element ->
            val dict = element as? Map<*, *> ?: return@mapNotNull null
            val kind = (dict["kind"] as? String) ?: "primary"
            val itemsRaw = dict["items"] as? List<*> ?: emptyList<Any>()
            val items = itemsRaw.mapNotNull { parseItem(it, kind == "mini") }
            PanelRow(kind, items)
        }
    }

    private fun parseItem(raw: Any?, compact: Boolean): PanelItem? {
        val dict = raw as? Map<*, *> ?: return null
        return PanelItem(
            compact = compact,
            key = (dict["key"] as? String) ?: return null,
            icon = (dict["icon"] as? String) ?: "",
            label = (dict["label"] as? String) ?: "",
            state = (dict["state"] as? String) ?: "off",
            showLabel = (dict["showLabel"] as? Boolean) ?: false,
            arrow = (dict["arrow"] as? Boolean) ?: false
        )
    }

    private fun buildSignature(rows: List<PanelRow>): String {
        val builder = StringBuilder(mode)
        rows.forEach { row ->
            builder.append('|').append(row.kind).append(':')
            row.items.forEach { builder.append(it.key).append(if (it.arrow) "A" else "").append(',') }
        }
        return builder.toString()
    }

    // endregion

    private fun refreshBottomInset(source: WindowInsets? = rootWindowInsets) {
        val inset = bottomInset(source)
        if (inset == bottomInsetPx) return
        bottomInsetPx = inset
        applyContentPadding()
        tapListener?.onBottomInsetChanged(inset / resources.displayMetrics.density)
    }

    private fun applyContentPadding() {
        val top = rpx(28f)
        val bottom = rpx(48f) + bottomInsetPx
        if (contentLayout.paddingTop == top && contentLayout.paddingBottom == bottom) return
        contentLayout.setPadding(0, top, 0, bottom)
    }

    private fun bottomInset(source: WindowInsets?): Int = SystemInsetsHelper.navigationBarBottomPx(source)

    private fun rpx(value: Float): Int {
        val widthPx = if (width > 0) width else resources.displayMetrics.widthPixels
        return (value * widthPx / 750f + 0.5f).toInt()
    }

    /** 控制按钮：圆形底 + 图标（或 chevron）+ 可选文案，自带原生点按反馈。 */
    private inner class ControlCell(context: Context) : LinearLayout(context) {

        private val circle = FrameLayout(context)
        private val icon = ImageView(context)
        private val arrow = ChevronView(context)
        private val title = TextView(context)

        private var item: PanelItem? = null
        private var lastIconPath: String? = null
        var rpx: ((Float) -> Int)? = null

        init {
            orientation = VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL

            icon.scaleType = ImageView.ScaleType.FIT_CENTER
            circle.addView(icon, FrameLayout.LayoutParams(0, 0, Gravity.CENTER))

            // 收起态「展开」手柄：用矢量 chevron（朝上）替代字形（原 "\u203F" 实为朝下弧线，方向画反），
            // 对齐设计稿 `chev` path，透明底、白色、round 线帽。
            arrow.visibility = GONE
            addView(arrow, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT))

            addView(circle, LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT))

            title.setTextColor(0xE6FFFFFF.toInt())
            title.gravity = Gravity.CENTER
            title.maxLines = 1
            title.ellipsize = android.text.TextUtils.TruncateAt.END
            title.visibility = GONE
            addView(title, LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT))

            isClickable = true
            setOnClickListener {
                val key = item?.key ?: return@setOnClickListener
                playPressFeedback()
                tapListener?.onButtonTap(key)
            }
        }

        internal fun configure(item: PanelItem) {
            // 状态未变时直接跳过：避免点一个按钮就重配置整排 cell（重建背景 / 重载图标 / 重排版），
            // 只让真正变化的按钮刷新，消除点击后的视觉掉帧。
            if (this.item == item) return
            this.item = item
            val px = rpx ?: { v: Float -> v.toInt() }

            if (item.arrow) {
                circle.visibility = GONE
                title.visibility = GONE
                arrow.visibility = VISIBLE
                // 对齐设计稿：箭头外框约 29×15rpx（半宽 11.5 / 半高 4.5 / 线宽 6），比圆按钮(92rpx)小得多、偏扁
                arrow.setMetrics(px(11.5f), px(4.5f), px(6f))
                val arrowParams = arrow.layoutParams
                arrowParams.height = px(44f)
                arrow.layoutParams = arrowParams
                return
            }
            arrow.visibility = GONE
            circle.visibility = VISIBLE

            val diameter = when {
                item.showLabel -> px(116f)
                item.compact -> px(92f)
                else -> px(104f)
            }
            val circleParams = circle.layoutParams
            circleParams.width = diameter
            circleParams.height = diameter
            circle.layoutParams = circleParams
            // spacer：只占一个等宽格子保持其余按钮的位置，不画底、不画图标、不可点
            val spacer = item.state == "spacer"
            isClickable = !spacer
            circle.visibility = if (spacer) INVISIBLE else VISIBLE
            circle.background = if (spacer) null else GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(backgroundColorFor(item.state))
            }

            val iconSize = iconSizeFor(item, px)
            val iconParams = icon.layoutParams as FrameLayout.LayoutParams
            iconParams.width = iconSize
            iconParams.height = iconSize
            iconParams.gravity = Gravity.CENTER
            icon.layoutParams = iconParams
            loadIcon(item.icon)

            if (item.showLabel) {
                title.visibility = VISIBLE
                title.text = item.label
                title.setTextSize(android.util.TypedValue.COMPLEX_UNIT_PX, px(26f).toFloat())
                val titleParams = title.layoutParams as LayoutParams
                titleParams.topMargin = px(20f)
                title.layoutParams = titleParams
            } else {
                title.visibility = GONE
            }
        }

        private fun iconSizeFor(item: PanelItem, px: (Float) -> Int): Int {
            val hangup = item.state == "hangup"
            return when {
                item.compact && hangup -> px(92f)
                item.compact -> px(44f)
                hangup -> px(100f)
                else -> px(52f)
            }
        }

        private fun backgroundColorFor(state: String): Int {
            return when (state) {
                "on" -> Color.WHITE
                "hangup" -> 0xFFED4651.toInt()
                else -> 0x33FFFFFF
            }
        }

        private fun loadIcon(path: String) {
            val normalizedPath = CallImageLoader.normalizeLocalPath(path)
            // 图标路径没变就不重载：开关态切换只改变化的那个图标，避免整排图标重新走 Glide。
            if (normalizedPath == lastIconPath) return
            lastIconPath = normalizedPath
            if (normalizedPath.isEmpty()) {
                icon.setImageDrawable(null)
                return
            }
            if (CallImageLoader.isAssetPath(normalizedPath)) {
                val assetPath = CallImageLoader.assetRelativePath(normalizedPath)
                val bitmap = appContext.assets.open(assetPath).use { BitmapFactory.decodeStream(it) }
                if (bitmap != null) {
                    icon.setImageBitmap(bitmap)
                } else {
                    lastIconPath = null
                    icon.setImageDrawable(null)
                }
                return
            }
            try {
                // dontAnimate 关掉 Glide 默认的淡入过渡：本地小图标无需渐变，渐变会让开关态切换看起来“慢半拍/闪一下”。
                Glide.with(appContext).load(normalizedPath).dontAnimate().into(icon)
            } catch (e: Throwable) {
                lastIconPath = null
                icon.setImageDrawable(null)
            }
        }

        private fun playPressFeedback() {
            animate().cancel()
            scaleX = 0.92f
            scaleY = 0.92f
            alpha = 0.6f
            animate()
                .scaleX(1f)
                .scaleY(1f)
                .alpha(1f)
                .setDuration(160)
                .start()
        }
    }

    /** 朝上 chevron（∧）自绘：两条等长斜线在顶点相交，白色、round 线帽，透明底，对齐设计稿 `chev`。 */
    private inner class ChevronView(context: Context) : View(context) {

        private var halfW = 0
        private var halfH = 0
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            color = 0xE6FFFFFF.toInt()
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
        }
        private val path = Path()

        fun setMetrics(halfWidthPx: Int, halfHeightPx: Int, strokeWidthPx: Int) {
            halfW = halfWidthPx
            halfH = halfHeightPx
            paint.strokeWidth = strokeWidthPx.toFloat()
            invalidate()
        }

        override fun onDraw(canvas: Canvas) {
            if (halfW <= 0 || halfH <= 0) return
            val cx = width / 2f
            val cy = height / 2f
            path.reset()
            path.moveTo(cx - halfW, cy + halfH)
            path.lineTo(cx, cy - halfH)
            path.lineTo(cx + halfW, cy + halfH)
            canvas.drawPath(path, paint)
        }
    }

    private companion object {
        const val MODE_FADE_MS = 260L
        const val REBUILD_FADE_MS = 160L
    }

    internal data class PanelRow(val kind: String, val items: List<PanelItem>)

    internal data class PanelItem(
        val key: String,
        val icon: String,
        val label: String,
        val state: String,
        val showLabel: Boolean,
        val arrow: Boolean,
        val compact: Boolean
    )
}

/**
 * 控制面板点击回调：按钮点击回传 key；空隙点击回传 onSurfaceTap。
 * 由 callcontrolview.vue 在 NVLoad 时注入，转成 buttontap / surfacetap 事件上抛给 uniapp 宿主。
 */
interface CallControlTapListener {
    fun onButtonTap(key: String)
    fun onSurfaceTap()
    fun onBottomInsetChanged(bottomLogicalPx: Float) {}
}
