
import 'dart:convert';

import 'package:flutter/material.dart';

class ThemeInjector {
  const ThemeInjector._();

  /// ColorScheme → 颜色角色表（camelCase key）。
  ///
  /// 兼容性别名：
  /// * M3 里 `background/onBackground` 已并入 `surface/onSurface`，
  ///   这里保留别名，让老小程序写 `var(--md-background)` 依然可用；
  /// * `surfaceVariant` 语义上等价于 `surfaceContainerHighest`，
  ///   用别名可以避免触发 Flutter 的弃用告警。
  static Map<String, Color> colorRoles(ColorScheme s) => <String, Color>{
        'primary': s.primary,
        'onPrimary': s.onPrimary,
        'primaryContainer': s.primaryContainer,
        'onPrimaryContainer': s.onPrimaryContainer,
        'secondary': s.secondary,
        'onSecondary': s.onSecondary,
        'secondaryContainer': s.secondaryContainer,
        'onSecondaryContainer': s.onSecondaryContainer,
        'tertiary': s.tertiary,
        'onTertiary': s.onTertiary,
        'tertiaryContainer': s.tertiaryContainer,
        'onTertiaryContainer': s.onTertiaryContainer,
        'error': s.error,
        'onError': s.onError,
        'errorContainer': s.errorContainer,
        'onErrorContainer': s.onErrorContainer,
        'surface': s.surface,
        'onSurface': s.onSurface,
        'surfaceDim': s.surfaceDim,
        'surfaceBright': s.surfaceBright,
        'surfaceContainerLowest': s.surfaceContainerLowest,
        'surfaceContainerLow': s.surfaceContainerLow,
        'surfaceContainer': s.surfaceContainer,
        'surfaceContainerHigh': s.surfaceContainerHigh,
        'surfaceContainerHighest': s.surfaceContainerHighest,
        'onSurfaceVariant': s.onSurfaceVariant,
        'surfaceVariant': s.surfaceContainerHighest,
        'background': s.surface,
        'onBackground': s.onSurface,
        'outline': s.outline,
        'outlineVariant': s.outlineVariant,
        'shadow': s.shadow,
        'scrim': s.scrim,
        'inverseSurface': s.inverseSurface,
        // 注意：Flutter 3.47 里这个 getter 叫 onInverseSurface（早期版本是 inverseOnSurface）
        'onInverseSurface': s.onInverseSurface,
        'inversePrimary': s.inversePrimary,
      };

  /// camelCase → kebab-case：`primaryContainer` → `primary-container`
  static String kebab(String camelCase) => camelCase.replaceAllMapped(
        RegExp('[A-Z]'),
        (Match m) => '-${m.group(0)!.toLowerCase()}',
      );

  /// Color → `#rrggbb`（丢掉 alpha）。给需要「纯色值」的地方用
  /// （`primaryColor` / `seedColor` / 原生任务卡图标）。
  static String toHex(Color color) {
    final int argb = color.toARGB32();
    return '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
  }

  static String toCss(Color color) {
    final int argb = color.toARGB32();
    final int a = (argb >> 24) & 0xFF;
    if (a == 0xFF) return toHex(color);
    final int r = (argb >> 16) & 0xFF;
    final int g = (argb >> 8) & 0xFF;
    final int b = argb & 0xFF;
    return 'rgba($r, $g, $b, ${(a / 255).toStringAsFixed(3)})';
  }

  /// 遮罩层的不透明度。
  ///
  /// M3 里 scrim 色值本身是纯黑，「多黑」由使用方决定；网页生态里
  /// 普遍写成 `rgba(0,0,0,.32)`（Material Web 的 barrier 就是这个值）。
  /// 这里直接把 `--md-scrim` 变成**带 alpha 的遮罩色**，让
  /// `background: var(--md-scrim)` 这种最自然的写法得到正确结果；
  /// 想要纯色的用 `--md-scrim-solid`。
  static const double scrimOpacity = 0.32;

  /// `{ '--md-primary': '#6750a4', ... }`
  static Map<String, String> toCssVariableMap(ColorScheme s) {
    final Map<String, String> result = <String, String>{};
    colorRoles(s).forEach((String role, Color color) {
      result['--md-${kebab(role)}'] = toCss(color);
    });
    final Color scrim = s.scrim.withValues(alpha: scrimOpacity);
    result['--md-scrim'] = toCss(scrim);
    result['--md-scrim-solid'] = toCss(s.scrim);
    return result;
  }

  /// 高度（阴影）令牌。
  ///
  /// 交给宿主提供的原因：暗色下**纯黑阴影就是一圈黑边**。小程序作者通常
  /// 在 `:root` 里写死 `0 2px 6px rgba(0,0,0,.25)`，切到暗色时那张卡片
  /// 周围会出现一圈比背景更黑的描边 —— 看起来像「只有部分卡片变黑了」。
  ///
  /// M3 的做法是：暗色下不用阴影表达高度，改用更亮的 surface 容器。
  /// 所以这里暗色直接给 `none`，让卡片靠 `--md-surface-container-*` 分层。
  static Map<String, String> elevationVariables(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return const <String, String>{
        '--md-elevation-0': 'none',
        '--md-elevation-1': 'none',
        '--md-elevation-2': 'none',
        '--md-elevation-3': 'none',
      };
    }
    return const <String, String>{
      '--md-elevation-0': 'none',
      '--md-elevation-1': '0 1px 2px rgba(0, 0, 0, 0.10), 0 1px 3px 1px rgba(0, 0, 0, 0.06)',
      '--md-elevation-2': '0 2px 6px rgba(0, 0, 0, 0.10), 0 1px 2px rgba(0, 0, 0, 0.08)',
      '--md-elevation-3': '0 4px 10px rgba(0, 0, 0, 0.10), 0 2px 4px rgba(0, 0, 0, 0.08)',
    };
  }

  /// 完整的 `:root { ... }` 文本。
  /// 用法：小程序作者可以把它贴进自己的样式表，作为「跟随主题」的静态兜底。
  static String buildCssText(ColorScheme s) {
    final StringBuffer buffer = StringBuffer('/* 由 LemonLite 由当前 MD3 主题生成 */\n:root {\n');
    toCssVariableMap(s).forEach((String name, String value) {
      buffer.writeln('  $name: $value;');
    });
    buffer.writeln('}');
    return buffer.toString();
  }

  /// 主题快照：既是 `lemonlite.getTheme()` 的返回值，也是注入脚本的载荷。
  ///
  /// 结构：
  /// ```json
  /// {
  ///   "mode": "dark",              // 宿主当前生效的亮度
  ///   "systemMode": "dark",        // 系统当前亮度（不受宿主手动覆盖影响）
  ///   "isDark": true,              // mode === "dark"
  ///   "isSystemDark": true,        // systemMode === "dark"
  ///   "followSystem": true,        // themeMode === "system"
  ///   "themeMode": "system",       // 用户设置：system / light / dark
  ///   "source": "dynamic",         // dynamic（系统壁纸色） / seed（手动种子色）
  ///   "seedColor": "#6750a4",
  ///   "colors": { "primary": "#d0bcff", ... },          // 不带前缀，方便 JS 直接取
  ///   "cssVariables": { "--md-primary": "#d0bcff", ... } // 可直接 setProperty
  /// }
  /// ```
  ///
  /// `mode` 是「小程序现在该用哪套配色」；`systemMode` 是「手机现在是亮还是暗」。
  /// 宿主设成固定亮/暗时两者可以不同，小程序要判断自己是否处在跟随系统模式，
  /// 看 `followSystem` 即可。
  static Map<String, dynamic> toThemePayload(
    ColorScheme s, {
    required String themeModeLabel,
    required String source,
    required Brightness systemBrightness,
  }) {
    final Map<String, String> colors = toCssVariableMap(s);
    final Map<String, String> vars = <String, String>{
      ...colors,
      // 非颜色令牌（阴影）也走同一份 cssVariables，页面侧只认一个来源
      ...elevationVariables(s.brightness),
    };
    final Map<String, String> colorOnly = <String, String>{};
    colors.forEach((String name, String value) {
      colorOnly[name.replaceFirst('--md-', '')] = value;
    });
    final bool isDark = s.brightness == Brightness.dark;
    final bool isSystemDark = systemBrightness == Brightness.dark;
    return <String, dynamic>{
      'mode': isDark ? 'dark' : 'light',
      'systemMode': isSystemDark ? 'dark' : 'light',
      'isDark': isDark,
      'isSystemDark': isSystemDark,
      'followSystem': themeModeLabel == 'system',
      'themeMode': themeModeLabel,
      'source': source,
      'seedColor': toHex(s.primary),
      'colors': colorOnly,
      'cssVariables': vars,
    };
  }

  /// document-start 注入的第一段脚本：**只放数据**，逻辑在 JS SDK 里。
  /// 先注入数据、再注入 SDK，SDK 初始化末尾会读取并应用这份数据。
  static String buildPayloadScript(Map<String, dynamic> payload) =>
      'window.__LEMONLITE_THEME__ = ${jsonEncode(payload)};';

  /// 主题热更新脚本：页面已经在运行时用户切了主题，用 evaluateJavascript 调用。
  static String buildLiveUpdateScript(Map<String, dynamic> payload) =>
      '(window.lemonlite && window.lemonlite.__applyTheme)'
      ' ? window.lemonlite.__applyTheme(${jsonEncode(payload)})'
      ' : void 0;';
}
