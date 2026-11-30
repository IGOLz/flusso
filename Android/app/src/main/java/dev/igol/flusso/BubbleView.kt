package dev.igol.flusso

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.os.SystemClock
import android.view.View
import kotlin.math.PI
import kotlin.math.sin

/**
 * The floating button: the app icon in a circle when idle, live waveform
 * bars while listening, a spinning ring while transcribing.
 */
class BubbleView(context: Context) : View(context) {
    enum class Mode { Idle, Recording, Transcribing }

    var mode = Mode.Idle
        set(value) {
            field = value
            level = 0f
            contentDescription = when (value) {
                Mode.Idle -> "Flusso: start dictating"
                Mode.Recording -> "Flusso is listening: stop and insert"
                Mode.Transcribing -> "Flusso is transcribing"
            }
            invalidate()
        }

    private var level = 0f
    private var targetLevel = 0f

    private val density = resources.displayMetrics.density
    val circleSize = (48 * density).toInt()
    val totalSize = (64 * density).toInt()

    private val background: Bitmap = BitmapFactory.decodeResource(resources, R.drawable.ic_launcher_bg)
    private val foreground: Bitmap = BitmapFactory.decodeResource(resources, R.drawable.ic_launcher_fg)
    private val bitmapPaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    private val shadowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(70, 20, 16, 90)
        setShadowLayer(4 * density, 0f, 1.5f * density, Color.argb(90, 0, 0, 0))
    }
    private val barPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE }
    private val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        strokeWidth = 3 * density
        color = Color.WHITE
    }
    private val pulsePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.rgb(0x6D, 0x5B, 0xF5) }
    private val clip = Path()
    private val rect = RectF()

    init {
        contentDescription = "Flusso: start dictating"
        isClickable = true
        isLongClickable = true
    }

    /** From any thread. */
    fun setLevel(value: Float) {
        targetLevel = value
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) =
        setMeasuredDimension(totalSize, totalSize)

    override fun onDraw(canvas: Canvas) {
        val cx = width / 2f
        val cy = height / 2f
        val r = circleSize / 2f
        val now = SystemClock.uptimeMillis()

        if (mode == Mode.Recording) {
            level += (targetLevel - level) * 0.35f
            // Halo that breathes with the voice.
            pulsePaint.alpha = (60 + 80 * level).toInt()
            canvas.drawCircle(cx, cy, r + (2 + 6 * level) * density, pulsePaint)
        }
        canvas.drawCircle(cx, cy, r, shadowPaint)

        // The icon's layers are 108 dp with the visible part in the middle 72.
        clip.reset()
        clip.addCircle(cx, cy, r, Path.Direction.CW)
        val half = r * 108f / 72f
        rect.set(cx - half, cy - half, cx + half, cy + half)
        canvas.save()
        canvas.clipPath(clip)
        canvas.drawBitmap(background, null, rect, bitmapPaint)
        when (mode) {
            Mode.Idle -> canvas.drawBitmap(foreground, null, rect, bitmapPaint)
            Mode.Recording -> drawBars(canvas, cx, cy, r, now)
            Mode.Transcribing -> {
                bitmapPaint.alpha = 110
                canvas.drawBitmap(foreground, null, rect, bitmapPaint)
                bitmapPaint.alpha = 255
            }
        }
        canvas.restore()

        if (mode == Mode.Transcribing) {
            val inset = 5 * density
            rect.set(cx - r + inset, cy - r + inset, cx + r - inset, cy + r - inset)
            val start = (now % 900) / 900f * 360f
            canvas.drawArc(rect, start, 100f, false, ringPaint)
        }
        if (mode != Mode.Idle) postInvalidateOnAnimation()
    }

    private fun drawBars(canvas: Canvas, cx: Float, cy: Float, r: Float, now: Long) {
        val count = 5
        val barW = 3.2f * density
        val gap = 2.6f * density
        val total = count * barW + (count - 1) * gap
        var x = cx - total / 2
        val maxH = r * 1.1f
        val minH = barW
        val shape = floatArrayOf(0.45f, 0.8f, 1f, 0.7f, 0.5f)
        for (i in 0 until count) {
            val wobble = 0.75f + 0.25f * sin(now / 140.0 + i * 1.3).toFloat()
            val idle = 0.18f + 0.06f * sin(now / 300.0 + i * PI / 2).toFloat()
            val h = minH + (maxH - minH) * maxOf(idle, level * shape[i] * wobble)
            rect.set(x, cy - h / 2, x + barW, cy + h / 2)
            canvas.drawRoundRect(rect, barW / 2, barW / 2, barPaint)
            x += barW + gap
        }
    }
}
