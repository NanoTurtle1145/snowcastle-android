package com.nanoturtle.aboutmd3e

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.PhoneIphone
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonGroup
import androidx.compose.material3.ButtonGroupDefaults
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.FloatingActionButtonDefaults
import androidx.compose.material3.HorizontalFloatingToolbar
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearWavyProgressIndicator
import androidx.compose.material3.LoadingIndicator
import androidx.compose.material3.MaterialExpressiveTheme
import androidx.compose.material3.MaterialShapes
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.MotionScheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Shapes
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.material3.toPath
import androidx.compose.material3.toShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.center
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Matrix
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowCompat
import androidx.graphics.shapes.Morph

/**
 * 「关于本机」Material 3 Expressive 版：
 *  1) ButtonGroup 动作组    2) 形状 morph 动画
 *  3) 设备图标              4) 底部 FloatingToolbar
 */
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent { AboutTheme(isSystemInDarkTheme()) { AboutScreen() } }
    }
}

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
fun AboutTheme(dark: Boolean, content: @Composable () -> Unit) {
    val context = LocalContext.current
    val scheme: ColorScheme = remember(dark) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (dark) dynamicDarkColorScheme(context) else dynamicLightColorScheme(context)
        } else {
            if (dark) darkColorScheme() else lightColorScheme()
        }
    }
    val view = LocalView.current
    SideEffect {
        val window = (view.context as? Activity)?.window ?: return@SideEffect
        WindowCompat.getInsetsController(window, view).apply {
            isAppearanceLightStatusBars = !dark
            isAppearanceLightNavigationBars = !dark
        }
    }
    MaterialExpressiveTheme(
        colorScheme = scheme,
        shapes = AboutShapes,
        motionScheme = MotionScheme.expressive(),
        content = content,
    )
}

private val AboutShapes = Shapes(
    extraSmall = RoundedCornerShape(8.dp),
    small = RoundedCornerShape(14.dp),
    medium = RoundedCornerShape(22.dp),
    large = RoundedCornerShape(30.dp),
    largeIncreased = RoundedCornerShape(26.dp),
    extraLarge = RoundedCornerShape(34.dp),
    extraLargeIncreased = RoundedCornerShape(38.dp),
    extraExtraLarge = RoundedCornerShape(52.dp),
)

private fun prop(key: String): String = try {
    val c = Class.forName("android.os.SystemProperties")
    c.getMethod("get", String::class.java).invoke(null, key) as? String ?: "?"
} catch (t: Throwable) { "?" }

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
fun AboutScreen() {
    val context = LocalContext.current
    // 工具栏常驻展开，闪电位显示 GitHub 头像动作，不浪费空间
    val toolbarExpanded = true
    var cardShapeIndex by remember { mutableIntStateOf(0) }
    val cardRadii = remember { listOf(30.dp, 44.dp, 22.dp) }
    val cardRadius by animateDpAsState(
        targetValue = cardRadii[cardShapeIndex],
        animationSpec = MaterialTheme.motionScheme.slowSpatialSpec(),
        label = "cardRadius",
    )

    fun openGitHub() {
        try {
            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(GITHUB_URL)))
        } catch (_: Throwable) {}
    }
    fun copyLink() {
        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        cm.setPrimaryClip(ClipData.newPlainText("GitHub", GITHUB_URL))
    }
    fun share() {
        val i = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, GITHUB_URL)
        }
        try { context.startActivity(Intent.createChooser(i, "分享 GitHub 链接")) } catch (_: Throwable) {}
    }

    Scaffold(containerColor = MaterialTheme.colorScheme.background, bottomBar = {
        Box(
            Modifier.fillMaxWidth().navigationBarsPadding()
                .padding(bottom = 10.dp),
            contentAlignment = Alignment.Center,
        ) {
            HorizontalFloatingToolbar(
                expanded = toolbarExpanded,
                floatingActionButton = {
                    FilledIconButton(onClick = ::openGitHub) {
                        Icon(Icons.Rounded.PhoneIphone, contentDescription = "GitHub")
                    }
                },
            ) {
                TextButton(onClick = ::openGitHub) { Text("GitHub") }
                TextButton(onClick = ::copyLink) { Text("复制") }
                TextButton(onClick = ::share) { Text("分享") }
            }
        }
    }) { pad ->
        Column(
            modifier = Modifier.fillMaxSize().padding(pad).navigationBarsPadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 18.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            // ---------- Hero：设备图标 + Morph 装饰 + 大标题 ----------
            val heroBrush = Brush.linearGradient(
                listOf(
                    MaterialTheme.colorScheme.primaryContainer,
                    MaterialTheme.colorScheme.secondaryContainer,
                    MaterialTheme.colorScheme.tertiaryContainer,
                )
            )
            Box(
                modifier = Modifier.fillMaxWidth()
                    .clip(RoundedCornerShape(cardRadius))
                    .background(heroBrush)
                    .clickable { cardShapeIndex = (cardShapeIndex + 1) % cardRadii.size }
                    .padding(22.dp),
            ) {
                Column {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(
                            Modifier.size(52.dp).clip(CircleShape)
                                .background(MaterialTheme.colorScheme.onPrimaryContainer.copy(alpha = 0.12f)),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(
                                Icons.Rounded.PhoneIphone,
                                contentDescription = "iPhone",
                                tint = MaterialTheme.colorScheme.onPrimaryContainer,
                                modifier = Modifier.size(30.dp),
                            )
                        }
                        Spacer(Modifier.weight(1f))
                        MorphBadge()
                    }
                    Spacer(Modifier.height(16.dp))
                    Text(
                        "iPhone 6s Plus",
                        style = MaterialTheme.typography.displaySmall,
                        fontWeight = FontWeight.SemiBold,
                        color = MaterialTheme.colorScheme.onPrimaryContainer,
                    )
                    Text(
                        "LineageOS 24",
                        style = MaterialTheme.typography.titleMedium,
                        color = MaterialTheme.colorScheme.onPrimaryContainer.copy(alpha = 0.85f),
                    )
                }
            }

            // ---------- 系统信息 ----------
            Surface(
                color = MaterialTheme.colorScheme.surfaceContainerHigh,
                shape = MaterialTheme.shapes.large,
                modifier = Modifier.fillMaxWidth(),
            ) {
                Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    Text("系统信息", style = MaterialTheme.typography.titleSmall,
                        color = MaterialTheme.colorScheme.primary)
                    InfoRow("Android", "${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})")
                    InfoRow("LineageOS", prop("ro.lineage.version").ifEmpty { "24.0" })
                    InfoRow("内核", "${System.getProperty("os.version")} (${Build.SUPPORTED_ABIS[0]})")
                    InfoRow("芯片", "Apple A9 (TSMC S8003)")
                    InfoRow("Apple 型号", "iPhone8,2 (N66m)")
                    InfoRow("LineageOS 代号", "snowcastle")
                }
            }

            // ---------- 移植者 ----------
            Surface(
                color = MaterialTheme.colorScheme.surfaceContainer,
                shape = MaterialTheme.shapes.large,
                modifier = Modifier.fillMaxWidth(),
            ) {
                Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text("移植者", style = MaterialTheme.typography.labelMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text("NanoTurtle1145", style = MaterialTheme.typography.headlineSmall,
                        fontWeight = FontWeight.Bold)
                }
            }

            // ---------- 1) ButtonGroup ----------
            Surface(
                color = MaterialTheme.colorScheme.surfaceContainerLow,
                shape = MaterialTheme.shapes.large,
                modifier = Modifier.fillMaxWidth(),
            ) {
                Column(Modifier.padding(16.dp)) {
                    Text("快捷操作", style = MaterialTheme.typography.titleSmall,
                        color = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.padding(start = 4.dp, bottom = 10.dp))
                    ButtonGroup(
                        overflowIndicator = { state ->
                            ButtonGroupDefaults.OverflowIndicator(menuState = state)
                        },
                        expandedRatio = 0.8f,
                    ) {
                        customItem(
                            buttonGroupContent = {
                                FilledIconButton(onClick = ::openGitHub) {
                                    Icon(Icons.Rounded.PhoneIphone, contentDescription = "GitHub")
                                }
                            },
                            menuContent = { Text("打开 GitHub") },
                        )
                        customItem(
                            buttonGroupContent = {
                                FilledIconButton(onClick = ::copyLink) {
                                    Icon(Icons.Rounded.ContentCopy, contentDescription = "复制")
                                }
                            },
                            menuContent = { Text("复制链接") },
                        )
                        customItem(
                            buttonGroupContent = {
                                FilledIconButton(onClick = ::share) {
                                    Icon(Icons.Rounded.Share, contentDescription = "分享")
                                }
                            },
                            menuContent = { Text("分享") },
                        )
                    }
                }
            }

            LinearWavyProgressIndicator(
                modifier = Modifier.fillMaxWidth().padding(horizontal = 4.dp),
                color = MaterialTheme.colorScheme.primary,
            )
            Spacer(Modifier.height(72.dp))
        }
    }
}

/** 2) 形状 morph：Circle → Clover → Burst 循环。 */
@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
private fun MorphBadge() {
    val colors = MaterialTheme.colorScheme
    val shapes = remember { listOf(MaterialShapes.Circle, MaterialShapes.Clover4Leaf, MaterialShapes.Burst) }
    var idx by remember { mutableIntStateOf(0) }
    LaunchedEffect(Unit) {
        while (true) {
            kotlinx.coroutines.delay(1400)
            idx = (idx + 1) % shapes.size
        }
    }
    val progress = remember { Animatable(1f) }
    val morph = remember(idx) { Morph(shapes[(idx + shapes.lastIndex) % shapes.size], shapes[idx]) }
    val spec = MaterialTheme.motionScheme.slowSpatialSpec<Float>()
    LaunchedEffect(idx) {
        progress.snapTo(0f)
        progress.animateTo(1f, spec)
    }
    val shape = remember(morph) { MorphOutlineShape(morph) { progress.value } }
    Box(
        Modifier.size(64.dp).clip(shape)
            .background(Brush.linearGradient(listOf(colors.onPrimaryContainer, colors.primary))),
    )
}

@Composable
private fun InfoRow(label: String, value: String) {
    Column {
        Text(label, style = MaterialTheme.typography.labelSmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
        Text(value, style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurface)
    }
}

private class MorphOutlineShape(
    private val morph: Morph,
    private val progress: () -> Float,
) : Shape {
    private val polygonPath = Path()
    private val workPath = Path()
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline {
        polygonPath.rewind()
        morph.toPath(progress().coerceIn(0f, 1f), polygonPath)
        workPath.rewind()
        workPath.addPath(polygonPath)
        workPath.transform(Matrix().apply { scale(size.width, size.height) })
        workPath.translate(size.center - workPath.getBounds().center)
        return Outline.Generic(workPath)
    }
}

private const val GITHUB_URL = "https://github.com/NanoTurtle1145"
