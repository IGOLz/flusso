package dev.igol.flusso.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** The icon's colors: pink-violet through indigo to sky blue. */
object Brand {
    val violet = Color(0xFF5B4CF0)
    val pink = Color(0xFFC77DEB)
    val indigo = Color(0xFF4F46E5)
    val sky = Color(0xFF22A6E8)
    val green = Color(0xFF1F9D6B)
    val gradient = Brush.linearGradient(listOf(Color(0xFFB57BEE), Color(0xFF6A55F2), Color(0xFF3F6FEA), Color(0xFF27A3E6)))
    val softGradient = Brush.linearGradient(listOf(Color(0x33B57BEE), Color(0x226A55F2), Color(0x2227A3E6)))
}

private val Light = lightColorScheme(
    primary = Brand.violet,
    onPrimary = Color.White,
    primaryContainer = Color(0xFFE7E3FF),
    onPrimaryContainer = Color(0xFF1B1259),
    secondary = Color(0xFF2B7FD8),
    onSecondary = Color.White,
    secondaryContainer = Color(0xFFDCEBFF),
    onSecondaryContainer = Color(0xFF0B2A4F),
    tertiary = Color(0xFFA24FCB),
    background = Color(0xFFF6F5FB),
    onBackground = Color(0xFF16151F),
    surface = Color(0xFFF6F5FB),
    onSurface = Color(0xFF16151F),
    surfaceVariant = Color(0xFFE9E7F2),
    onSurfaceVariant = Color(0xFF5E5C70),
    surfaceContainerLowest = Color.White,
    surfaceContainerLow = Color(0xFFFFFFFF),
    surfaceContainer = Color(0xFFF0EEF8),
    surfaceContainerHigh = Color(0xFFEAE8F4),
    surfaceContainerHighest = Color(0xFFE4E1EF),
    outline = Color(0xFFCBC8D9),
    outlineVariant = Color(0xFFE2E0EC),
    error = Color(0xFFC7372F),
)

private val Dark = darkColorScheme(
    primary = Color(0xFFA99CFF),
    onPrimary = Color(0xFF1E1466),
    primaryContainer = Color(0xFF3A2FA8),
    onPrimaryContainer = Color(0xFFE7E3FF),
    secondary = Color(0xFF8CC4FF),
    onSecondary = Color(0xFF07294A),
    secondaryContainer = Color(0xFF17406B),
    onSecondaryContainer = Color(0xFFDCEBFF),
    tertiary = Color(0xFFE2A6FF),
    background = Color(0xFF0F0E16),
    onBackground = Color(0xFFF2F1F8),
    surface = Color(0xFF0F0E16),
    onSurface = Color(0xFFF2F1F8),
    surfaceVariant = Color(0xFF2A2938),
    onSurfaceVariant = Color(0xFFA9A7BC),
    surfaceContainerLowest = Color(0xFF0B0A11),
    surfaceContainerLow = Color(0xFF1A1924),
    surfaceContainer = Color(0xFF1E1D29),
    surfaceContainerHigh = Color(0xFF262533),
    surfaceContainerHighest = Color(0xFF302F3E),
    outline = Color(0xFF4A4860),
    outlineVariant = Color(0xFF2E2D3C),
    error = Color(0xFFFF8A80),
)

private val AppTypography = Typography().let { t ->
    t.copy(
        displaySmall = t.displaySmall.copy(fontWeight = FontWeight.Bold, letterSpacing = (-0.5).sp),
        headlineLarge = t.headlineLarge.copy(fontWeight = FontWeight.Bold, letterSpacing = (-0.5).sp),
        headlineMedium = t.headlineMedium.copy(fontWeight = FontWeight.Bold, letterSpacing = (-0.25).sp),
        headlineSmall = t.headlineSmall.copy(fontWeight = FontWeight.SemiBold),
        titleLarge = t.titleLarge.copy(fontWeight = FontWeight.SemiBold),
        titleMedium = t.titleMedium.copy(fontWeight = FontWeight.SemiBold),
        labelLarge = t.labelLarge.copy(fontWeight = FontWeight.SemiBold, fontSize = 15.sp),
        bodyLarge = TextStyle(fontSize = 16.sp, lineHeight = 23.sp),
        bodyMedium = TextStyle(fontSize = 14.sp, lineHeight = 20.sp),
    )
}

private val AppShapes = Shapes(
    extraSmall = RoundedCornerShape(8.dp),
    small = RoundedCornerShape(12.dp),
    medium = RoundedCornerShape(18.dp),
    large = RoundedCornerShape(24.dp),
    extraLarge = RoundedCornerShape(32.dp),
)

@Composable
fun FlussoTheme(dark: Boolean = isSystemInDarkTheme(), content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = if (dark) Dark else Light,
        typography = AppTypography,
        shapes = AppShapes,
        content = content,
    )
}
