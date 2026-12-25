// lib/theme/theme_controller.dart
//
// 主题状态中心：主题模式 / 种子色 / 动态取色 / 当前生效的 ColorScheme。
//
// 与 SettingsService 的分工：
// * SettingsService —— 只负责「持久化」（读写 SharedPreferences）
// * ThemeController —— 负责「主题语义」：把三项偏好合成为最终 ColorScheme，
//   并提供给 WebView 注入用的一致快照（保证宿主与小程序的配色永远同源）

import 'package:flutter/material.dart';

import '../core/globals.dart';
import '../data/services/settings_service.dart';
import 'app_theme.dart';
import 'theme_injector.dart';

class ThemeController extends ChangeNotifier with WidgetsBindingObserver {
  ThemeController(this._settings) {
    // 设置一变（种子色/模式/动态取色开关），主题跟着变
    _settings.addListener(notifyListeners);
    // 系统亮暗切换也要通知：即使宿主固定了亮/暗，getSystemTheme 的
    // systemMode 也必须跟着变，不能停在启动那一刻。
    _systemBrightness =
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    WidgetsBinding.instance.addObserver(this);
  }

  final SettingsService _settings;

  ColorScheme? _dynamicLight;
  ColorScheme? _dynamicDark;
  bool _dynamicAvailable = false;
  late Brightness _systemBrightness;

  /// 当前是否真的拿到了系统壁纸色（Android 12+ 才有）
  bool get dynamicColorAvailable => _dynamicAvailable;

  bool get useDynamicColor => _settings.useDynamicColor;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _settings.removeListener(notifyListeners);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    final Brightness next =
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    if (next == _systemBrightness) return;
    _systemBrightness = next;
    notifyListeners();
  }

  // ------------------------------------------------------- 对外只读属性

  ThemeMode get themeMode => _settings.themeMode;

  Color get seedColor => _settings.seedColor;

  /// 传给小程序的 `themeMode` 字段：system / light / dark
  String get themeModeLabel => switch (themeMode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };

  /// 系统当前亮度（与宿主的 themeMode 无关）
  Brightness get systemBrightness => _systemBrightness;

  /// 传给小程序的 `systemMode` 字段：dark / light
  String get systemModeLabel =>
      _systemBrightness == Brightness.dark ? 'dark' : 'light';

  /// 用户是否让宿主主题跟随系统
  bool get followSystem => themeMode == ThemeMode.system;

  /// 配色来源：dynamic（系统壁纸色）/ seed（手动种子色）
  String get sourceLabel =>
      (useDynamicColor && _dynamicAvailable) ? 'dynamic' : 'seed';

  // ------------------------------------------------------- 动态取色接入

  /// 由 App 根部的 `DynamicColorBuilder` 回调写入。
  ///
  /// 这里刻意**不**调用 notifyListeners：调用点位于 build 期间，
  /// 而 DynamicColorBuilder 自身重建时 MaterialApp 已经会用新配色重新构建，
  /// 再通知一次反而会触发「build 期间 setState」。
  void updateDynamicSchemes(ColorScheme? light, ColorScheme? dark) {
    _dynamicLight = light;
    _dynamicDark = dark;
    _dynamicAvailable = light != null || dark != null;
  }

  // ------------------------------------------------------- 生成主题

  /// 指定亮度下的最终配色
  ColorScheme schemeFor(Brightness brightness) => AppTheme.buildScheme(
        brightness: brightness,
        seed: seedColor,
        dynamicScheme: useDynamicColor
            ? (brightness == Brightness.dark ? _dynamicDark : _dynamicLight)
            : null,
      );

  ThemeData themeFor(Brightness brightness) => AppTheme.buildTheme(schemeFor(brightness));

  /// 当前真实生效的配色。
  /// 优先从 Widget 树里取（那里已经包含了动态取色的结果、以及系统亮暗的最终裁决），
  /// 拿不到 context 时再按设置自行推导。
  ColorScheme effectiveScheme() {
    final ColorScheme? fromTree = currentColorScheme;
    if (fromTree != null) return fromTree;
    return schemeFor(_fallbackBrightness());
  }

  /// 给定配色生成完整主题快照（getTheme / getSystemTheme / 注入载荷共用）
  Map<String, dynamic> payloadFor(ColorScheme scheme) =>
      ThemeInjector.toThemePayload(
        scheme,
        themeModeLabel: themeModeLabel,
        source: sourceLabel,
        systemBrightness: systemBrightness,
      );

  /// 当前主题快照（getTheme 的返回值 / WebView 注入载荷）
  Map<String, dynamic> themeSnapshot() => payloadFor(effectiveScheme());

  Brightness _fallbackBrightness() {
    switch (themeMode) {
      case ThemeMode.light:
        return Brightness.light;
      case ThemeMode.dark:
        return Brightness.dark;
      case ThemeMode.system:
        return WidgetsBinding.instance.platformDispatcher.platformBrightness;
    }
  }

  // ------------------------------------------------------- 写入偏好

  Future<void> setThemeMode(ThemeMode mode) => _settings.setThemeMode(mode);

  Future<void> setSeedColor(Color color) async {
    if (useDynamicColor && _dynamicAvailable) {
      await _settings.setUseDynamicColor(false);
    }
    await _settings.setSeedColor(color);
  }

  Future<void> setUseDynamicColor(bool value) => _settings.setUseDynamicColor(value);
}
