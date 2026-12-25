import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemonlite/bridge/bridge_api.dart';
import 'package:lemonlite/bridge/injected_js.dart';
import 'package:lemonlite/data/models/bundle_manifest.dart';
import 'package:lemonlite/data/services/settings_service.dart';
import 'package:lemonlite/theme/theme_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final TestWidgetsFlutterBinding binding =
      TestWidgetsFlutterBinding.ensureInitialized();

  late SettingsService settings;
  late ThemeController controller;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    settings = await SettingsService.init();
    binding.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    controller = ThemeController(settings);
  });

  tearDown(() {
    controller.dispose();
    binding.platformDispatcher.clearPlatformBrightnessTestValue();
  });

  test('启动时读取系统亮暗', () {
    binding.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    final ThemeController fresh = ThemeController(settings);
    addTearDown(fresh.dispose);

    expect(fresh.systemBrightness, Brightness.dark);
    expect(fresh.systemModeLabel, 'dark');
  });

  test('系统亮暗切换会通知并更新 systemMode，哪怕宿主固定亮色', () async {
    await settings.setThemeMode(ThemeMode.light);
    int notifications = 0;
    controller.addListener(() => notifications++);

    binding.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await Future<void>.delayed(Duration.zero);

    expect(controller.systemBrightness, Brightness.dark);
    expect(controller.systemModeLabel, 'dark');
    expect(notifications, greaterThan(0));

    final Map<String, dynamic> snapshot = controller.themeSnapshot();
    expect(snapshot['mode'], 'light');
    expect(snapshot['systemMode'], 'dark');
    expect(snapshot['isDark'], isFalse);
    expect(snapshot['isSystemDark'], isTrue);
    expect(snapshot['followSystem'], isFalse);
    expect(snapshot['themeMode'], 'light');
  });

  test('跟随系统时 mode 与 systemMode 一致', () async {
    await settings.setThemeMode(ThemeMode.system);
    binding.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await Future<void>.delayed(Duration.zero);

    final Map<String, dynamic> snapshot = controller.themeSnapshot();
    expect(snapshot['mode'], 'dark');
    expect(snapshot['systemMode'], 'dark');
    expect(snapshot['isDark'], isTrue);
    expect(snapshot['isSystemDark'], isTrue);
    expect(snapshot['followSystem'], isTrue);
    expect(snapshot['themeMode'], 'system');
  });

  test('桥接层 getSystemTheme 返回完整状态，且方法名不被模块占用', () async {
    await settings.setThemeMode(ThemeMode.dark);
    binding.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await Future<void>.delayed(Duration.zero);

    final BridgeApi api = BridgeApi(
      appId: 'a',
      themeController: controller,
      onSetTitle: (String title) {},
      onNavigateBack: (int delta) async => true,
    );
    final Object? result = await api.dispatch(
      'getSystemTheme',
      <String, dynamic>{},
    );
    final Map<String, dynamic> theme = result! as Map<String, dynamic>;

    expect(theme['mode'], 'dark');
    expect(theme['systemMode'], 'light');
    expect(theme['isDark'], isTrue);
    expect(theme['isSystemDark'], isFalse);
    expect(theme['followSystem'], isFalse);
    expect(theme['colors'], isA<Map<String, String>>());
    expect(theme['cssVariables'], isA<Map<String, String>>());
    expect(BundleBridgeMethod.reservedNames, contains('getSystemTheme'));
  });

  test('JS SDK 暴露 getSystemTheme', () {
    expect(LemonJsSdk.source, contains('getSystemTheme'));
    expect(LemonJsSdk.source, contains('systemMode'));
    expect(LemonJsSdk.source, contains('isSystemDark'));
  });
}
