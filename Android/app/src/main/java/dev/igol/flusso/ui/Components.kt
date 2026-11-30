package dev.igol.flusso.ui

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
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
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.igol.flusso.R
import kotlin.math.PI
import kotlin.math.sin

/** The launcher icon (its adaptive layers), as a rounded square. */
@Composable
fun AppIcon(size: Dp, modifier: Modifier = Modifier) {
    Box(
        modifier
            .size(size)
            .clip(RoundedCornerShape(size * 0.27f))
            .semantics { contentDescription = "Flusso" }
    ) {
        // The layers are 108 dp with the visible part in the middle 72.
        val scale = 108f / 72f
        Image(painterResource(R.drawable.ic_launcher_bg), null, Modifier.fillMaxSize().scale(scale))
        Image(painterResource(R.drawable.ic_launcher_fg), null, Modifier.fillMaxSize().scale(scale))
    }
}

/** A white (or dark) rounded card with padding. */
@Composable
fun Card(
    modifier: Modifier = Modifier,
    padding: PaddingValues = PaddingValues(18.dp),
    onClick: (() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    val shape = MaterialTheme.shapes.large
    Column(
        modifier
            .fillMaxWidth()
            .clip(shape)
            .background(MaterialTheme.colorScheme.surfaceContainerLow)
            .border(1.dp, MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.6f), shape)
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
            .padding(padding),
        content = content,
    )
}

@Composable
fun SectionTitle(text: String, modifier: Modifier = Modifier) {
    Text(
        text.uppercase(),
        style = MaterialTheme.typography.labelMedium,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = modifier.padding(start = 6.dp, top = 22.dp, bottom = 8.dp),
    )
}

/** A big gradient button for the main action of a screen. */
@Composable
fun GradientButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    icon: ImageVector? = null,
) {
    val alpha by animateFloatAsState(if (enabled) 1f else 0.4f, label = "alpha")
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .graphicsLayer { this.alpha = alpha }
            .clip(RoundedCornerShape(28.dp))
            .background(Brand.gradient)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .padding(horizontal = 24.dp, vertical = 14.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) {
            Icon(icon, null, tint = Color.White, modifier = Modifier.size(20.dp))
            Spacer(Modifier.width(8.dp))
        }
        Text(text, color = Color.White, style = MaterialTheme.typography.labelLarge, textAlign = TextAlign.Center)
    }
}

/** A settings row: icon, title, optional subtitle, and a trailing element. */
@Composable
fun SettingsRow(
    title: String,
    subtitle: String? = null,
    icon: ImageVector? = null,
    iconTint: Color = MaterialTheme.colorScheme.primary,
    onClick: (() -> Unit)? = null,
    trailing: @Composable (() -> Unit)? = if (onClick != null) {
        { Icon(Icons.AutoMirrored.Rounded.KeyboardArrowRight, null, tint = MaterialTheme.colorScheme.onSurfaceVariant) }
    } else null,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
            .heightIn(min = 56.dp)
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) {
            Box(
                Modifier.size(34.dp).clip(RoundedCornerShape(10.dp)).background(iconTint.copy(alpha = 0.14f)),
                contentAlignment = Alignment.Center,
            ) { Icon(icon, null, tint = iconTint, modifier = Modifier.size(20.dp)) }
            Spacer(Modifier.width(14.dp))
        }
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurface)
            if (subtitle != null) {
                Text(subtitle, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        if (trailing != null) {
            Spacer(Modifier.width(12.dp))
            trailing()
        }
    }
}

@Composable
fun SwitchRow(
    title: String,
    subtitle: String?,
    checked: Boolean,
    icon: ImageVector? = null,
    onChange: (Boolean) -> Unit,
) = SettingsRow(
    title = title, subtitle = subtitle, icon = icon,
    onClick = { onChange(!checked) },
    trailing = { Switch(checked = checked, onCheckedChange = onChange) },
)

/** A group of rows on one card, with thin separators. */
@Composable
fun RowGroup(content: @Composable ColumnScope.() -> Unit) {
    val shape = MaterialTheme.shapes.large
    Column(
        Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(MaterialTheme.colorScheme.surfaceContainerLow)
            .border(1.dp, MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.6f), shape),
        content = content,
    )
}

/**
 * The round dictation button: a microphone when idle, a breathing halo
 * and a stop square while recording, a spinning arc while transcribing.
 */
@Composable
fun MicButton(
    mode: InAppDictation.Mode,
    level: Float,
    onClick: () -> Unit,
    size: Dp = 112.dp,
) {
    val transition = rememberInfiniteTransition(label = "mic")
    val spin by transition.animateFloat(0f, 360f, infiniteRepeatable(tween(900, easing = LinearEasing)), label = "spin")
    val breathe by transition.animateFloat(0f, 1f, infiniteRepeatable(tween(1400), RepeatMode.Reverse), label = "breathe")
    val shownLevel by animateFloatAsState(level, tween(90), label = "level")
    val label = when (mode) {
        InAppDictation.Mode.Idle -> "Start dictating"
        InAppDictation.Mode.Recording -> "Stop and transcribe"
        InAppDictation.Mode.Transcribing -> "Transcribing"
    }
    Box(Modifier.size(size * 1.45f), contentAlignment = Alignment.Center) {
        if (mode == InAppDictation.Mode.Recording) {
            val halo = MaterialTheme.colorScheme.primary
            Canvas(Modifier.fillMaxSize()) {
                val base = this.size.minDimension / 2 / 1.45f
                val r = base * (1.08f + 0.18f * shownLevel + 0.05f * breathe)
                drawCircle(halo.copy(alpha = 0.16f), radius = r * 1.12f)
                drawCircle(halo.copy(alpha = 0.22f), radius = r)
            }
        }
        Box(
            Modifier
                .size(size)
                .clip(CircleShape)
                .background(Brand.gradient)
                .clickable(role = Role.Button, enabled = mode != InAppDictation.Mode.Transcribing, onClick = onClick)
                .semantics { contentDescription = label },
            contentAlignment = Alignment.Center,
        ) {
            when (mode) {
                InAppDictation.Mode.Idle -> Icon(Icons.Rounded.Mic, null, tint = Color.White, modifier = Modifier.size(size * 0.42f))
                InAppDictation.Mode.Recording -> Icon(Icons.Rounded.Stop, null, tint = Color.White, modifier = Modifier.size(size * 0.42f))
                InAppDictation.Mode.Transcribing -> Canvas(Modifier.size(size * 0.5f)) {
                    drawArc(
                        Color.White, startAngle = spin, sweepAngle = 110f, useCenter = false,
                        style = androidx.compose.ui.graphics.drawscope.Stroke(width = 4.dp.toPx(), cap = androidx.compose.ui.graphics.StrokeCap.Round),
                    )
                }
            }
        }
    }
}

/** Live waveform bars, like the bubble's. */
@Composable
fun Waveform(level: Float, modifier: Modifier = Modifier, color: Color = MaterialTheme.colorScheme.primary, bars: Int = 24) {
    val transition = rememberInfiniteTransition(label = "wave")
    val t by transition.animateFloat(0f, (2 * PI).toFloat(), infiniteRepeatable(tween(1600, easing = LinearEasing)), label = "t")
    val shown by animateFloatAsState(level, tween(90), label = "lvl")
    Canvas(modifier) {
        val gap = size.width / (bars * 2f)
        val barW = gap
        for (i in 0 until bars) {
            val wobble = 0.55f + 0.45f * sin(t * 2 + i * 0.7f)
            val idle = 0.12f + 0.06f * sin(t + i * 0.5f)
            val h = size.height * maxOf(idle, shown * wobble).coerceIn(0.08f, 1f)
            val x = i * (barW + gap) + gap / 2
            drawRoundRect(
                color.copy(alpha = 0.35f + 0.65f * (h / size.height)),
                topLeft = Offset(x, (size.height - h) / 2),
                size = Size(barW, h),
                cornerRadius = CornerRadius(barW / 2),
            )
        }
    }
}

/** A small rounded label: "Ready", "Off"… */
@Composable
fun StatusPill(text: String, color: Color, modifier: Modifier = Modifier) {
    Surface(color = color.copy(alpha = 0.14f), shape = RoundedCornerShape(50), modifier = modifier) {
        Row(Modifier.padding(horizontal = 10.dp, vertical = 5.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(7.dp).clip(CircleShape).background(color))
            Spacer(Modifier.width(6.dp))
            Text(text, style = MaterialTheme.typography.labelMedium, color = color, fontWeight = FontWeight.SemiBold)
        }
    }
}

@Composable
fun StepBadge(number: Int, modifier: Modifier = Modifier) {
    Box(
        modifier.size(28.dp).clip(CircleShape).background(Brand.gradient),
        contentAlignment = Alignment.Center,
    ) { Text(number.toString(), color = Color.White, style = MaterialTheme.typography.labelLarge) }
}

@Composable
fun VSpace(height: Dp) = Spacer(Modifier.height(height))
