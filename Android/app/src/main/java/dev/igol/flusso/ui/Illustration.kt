package dev.igol.flusso.ui

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.igol.flusso.R
import kotlin.math.sin

/**
 * A drawn phone showing how the bubble works, for the tutorial:
 * 0 = a text field is focused and the bubble sits above the keyboard,
 * 1 = listening, 2 = the words are in the field.
 */
@Composable
fun PhoneIllustration(step: Int, modifier: Modifier = Modifier) {
    val scheme = MaterialTheme.colorScheme
    val frame = scheme.surfaceContainerHighest
    val screen = scheme.surfaceContainerLowest
    Box(
        modifier
            .size(width = 210.dp, height = 380.dp)
            .clip(RoundedCornerShape(34.dp))
            .background(frame)
            .padding(7.dp)
            .clip(RoundedCornerShape(28.dp))
            .background(screen)
            .clearAndSetSemantics { },
    ) {
        Column(Modifier.fillMaxSize()) {
            // A chat.
            Column(Modifier.weight(1f).fillMaxWidth().padding(12.dp), verticalArrangement = Arrangement.Bottom) {
                Bubble("Are you on your way?", mine = false)
                Spacer(Modifier.height(6.dp))
                Bubble("Leaving now!", mine = true)
                // Room for the bubble, which floats just above the field.
                Spacer(Modifier.height(58.dp))
                // The text field.
                Box(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(16.dp))
                        .border(1.5.dp, scheme.primary.copy(alpha = 0.7f), RoundedCornerShape(16.dp))
                        .background(scheme.surfaceContainer)
                        .padding(horizontal = 10.dp, vertical = 8.dp),
                ) {
                    AnimatedContent(step == 2, transitionSpec = { fadeIn(tween(400)) togetherWith fadeOut(tween(200)) }, label = "field") { done ->
                        if (done) {
                            Text("Running 10 minutes late, see you at 8!", fontSize = 10.sp, color = scheme.onSurface, lineHeight = 13.sp)
                        } else {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Box(Modifier.width(1.5.dp).height(12.dp).background(scheme.primary))
                                Text("  Message", fontSize = 10.sp, color = scheme.onSurfaceVariant)
                            }
                        }
                    }
                }
            }
            // The keyboard, with the bubble just above it.
            Box(Modifier.fillMaxWidth()) {
                Keyboard()
                BubbleBadge(listening = step == 1, modifier = Modifier.align(Alignment.TopEnd).offset(x = (-6).dp, y = (-106).dp))
            }
        }
    }
}

@Composable
private fun Bubble(text: String, mine: Boolean) {
    val scheme = MaterialTheme.colorScheme
    Box(Modifier.fillMaxWidth(), contentAlignment = if (mine) Alignment.CenterEnd else Alignment.CenterStart) {
        Text(
            text,
            fontSize = 10.sp,
            color = if (mine) Color.White else scheme.onSurface,
            modifier = Modifier
                .clip(RoundedCornerShape(12.dp))
                .background(if (mine) scheme.primary else scheme.surfaceContainerHigh)
                .padding(horizontal = 10.dp, vertical = 6.dp),
        )
    }
}

@Composable
private fun Keyboard() {
    val scheme = MaterialTheme.colorScheme
    Column(
        Modifier.fillMaxWidth().background(scheme.surfaceContainerHigh).padding(6.dp),
        verticalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        for (row in listOf(10, 9, 9)) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterHorizontally)) {
                repeat(row) {
                    Box(Modifier.size(width = 15.dp, height = 22.dp).clip(RoundedCornerShape(4.dp)).background(scheme.surfaceContainerLowest))
                }
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterHorizontally)) {
            Box(Modifier.size(width = 30.dp, height = 22.dp).clip(RoundedCornerShape(4.dp)).background(scheme.surfaceContainerLowest))
            Box(Modifier.size(width = 100.dp, height = 22.dp).clip(RoundedCornerShape(4.dp)).background(scheme.surfaceContainerLowest))
            Box(Modifier.size(width = 30.dp, height = 22.dp).clip(RoundedCornerShape(4.dp)).background(scheme.surfaceContainerLowest))
        }
    }
}

/** The floating bubble: the icon, or live bars while listening. */
@Composable
fun BubbleBadge(listening: Boolean, modifier: Modifier = Modifier, size: androidx.compose.ui.unit.Dp = 42.dp) {
    val transition = rememberInfiniteTransition(label = "bubble")
    val t by transition.animateFloat(0f, 6.283f, infiniteRepeatable(tween(1200, easing = LinearEasing)), label = "t")
    val halo = MaterialTheme.colorScheme.primary
    Box(modifier.size(size * 1.3f), contentAlignment = Alignment.Center) {
        if (listening) {
            Canvas(Modifier.fillMaxSize()) {
                drawCircle(halo.copy(alpha = 0.25f), radius = this.size.minDimension / 2 * (0.86f + 0.1f * sin(t)))
            }
        }
        Box(Modifier.size(size).clip(CircleShape), contentAlignment = Alignment.Center) {
            val scale = 108f / 72f
            androidx.compose.foundation.Image(painterResource(R.drawable.ic_launcher_bg), null, Modifier.fillMaxSize().scale(scale))
            if (listening) {
                Canvas(Modifier.size(size * 0.55f)) {
                    val bars = 5
                    val w = this.size.width / (bars * 1.8f)
                    val gap = (this.size.width - bars * w) / (bars - 1)
                    val shape = floatArrayOf(0.45f, 0.8f, 1f, 0.7f, 0.5f)
                    for (i in 0 until bars) {
                        val h = this.size.height * (0.3f + 0.7f * shape[i] * (0.6f + 0.4f * sin(t * 2 + i * 1.3f)))
                        drawRoundRect(
                            Color.White,
                            topLeft = Offset(i * (w + gap), (this.size.height - h) / 2),
                            size = Size(w, h),
                            cornerRadius = CornerRadius(w / 2),
                        )
                    }
                }
            } else {
                androidx.compose.foundation.Image(painterResource(R.drawable.ic_launcher_fg), null, Modifier.fillMaxSize().scale(scale))
            }
        }
    }
}
