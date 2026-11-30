package dev.igol.flusso

import android.content.Context
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.content.res.ColorStateList
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.widget.LinearLayout
import android.widget.TextView

/**
 * A small floating card shown by the bubble when the dictated text couldn't
 * go into a text field (none was focused, or the app refused it): the text,
 * a Copy button and a close button. Plain views: it lives in an overlay
 * window of the accessibility service.
 */
class ResultCardView(
    context: Context,
    title: String,
    text: String,
    onCopy: () -> Unit,
    onClose: () -> Unit,
) : LinearLayout(context) {
    private val density = resources.displayMetrics.density
    private val dark = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
    private val fg = if (dark) 0xFFF2F1F8.toInt() else 0xFF16151F.toInt()
    private val secondary = if (dark) 0xFFA9A7BC.toInt() else 0xFF5E5C70.toInt()
    private val accent = if (dark) 0xFFA99CFF.toInt() else 0xFF5B4CF0.toInt()

    init {
        orientation = VERTICAL
        val pad = dp(16)
        setPadding(pad, dp(14), pad, dp(10))
        background = GradientDrawable().apply {
            cornerRadius = dp(22).toFloat()
            setColor(if (dark) 0xFF262533.toInt() else 0xFFFFFFFF.toInt())
            setStroke(dp(1), if (dark) 0x22FFFFFF else 0x14000000)
        }
        elevation = dp(8).toFloat()

        addView(TextView(context).apply {
            this.text = title
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            setTextColor(secondary)
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
        })
        addView(TextView(context).apply {
            this.text = text
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
            setTextColor(fg)
            maxLines = 4
            ellipsize = TextUtils.TruncateAt.END
            setPadding(0, dp(4), 0, dp(6))
        })
        val row = LinearLayout(context).apply {
            orientation = HORIZONTAL
            gravity = Gravity.END or Gravity.CENTER_VERTICAL
        }
        row.addView(button("Dismiss", filled = false, onClose))
        row.addView(button("Copy", filled = true, onCopy), LayoutParams(LayoutParams.WRAP_CONTENT, dp(48)).apply {
            marginStart = dp(8)
        })
        addView(row, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT))
    }

    private fun button(label: String, filled: Boolean, action: () -> Unit) = TextView(context).apply {
        text = label
        gravity = Gravity.CENTER
        minWidth = dp(72)
        minHeight = dp(48)
        setPadding(dp(18), 0, dp(18), 0)
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
        typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
        setTextColor(if (filled) Color.WHITE else accent)
        val shape = GradientDrawable().apply {
            cornerRadius = dp(20).toFloat()
            setColor(if (filled) accent else Color.TRANSPARENT)
        }
        background = RippleDrawable(ColorStateList.valueOf(0x33FFFFFF), shape, shape)
        isClickable = true
        isFocusable = true
        contentDescription = label
        setOnClickListener { action() }
    }

    private fun dp(value: Int) = (value * density).toInt()

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        // At most 420 dp wide on large screens.
        val max = dp(420)
        val width = MeasureSpec.getSize(widthMeasureSpec)
        val spec = if (width > max) MeasureSpec.makeMeasureSpec(max, MeasureSpec.EXACTLY) else widthMeasureSpec
        super.onMeasure(spec, heightMeasureSpec)
    }
}
