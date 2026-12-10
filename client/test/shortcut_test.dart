import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemonlite/core/native_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final List<MethodCall> calls = <MethodCall>[];
  Object? reply;

  setUp(() {
    calls.clear();
    reply = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(NativeBridge.channel, (MethodCall call) async {
          calls.add(call);
          return reply;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(NativeBridge.channel, null);
  });

  group('快捷方式状态', () {
    test('原生回什么就映射成什么，认不出来按不支持处理', () {
      expect(
        MiniappShortcutState.parse('pinned'),
        MiniappShortcutState.pinned,
      );
      expect(
        MiniappShortcutState.parse('available'),
        MiniappShortcutState.available,
      );
      expect(
        MiniappShortcutState.parse('unsupported'),
        MiniappShortcutState.unsupported,
      );
      // 通道没实现（返回 bool 之类）时不能当成「可以创建」
      expect(MiniappShortcutState.parse(true), MiniappShortcutState.unsupported);
      expect(MiniappShortcutState.parse(null), MiniappShortcutState.unsupported);
    });

    test('创建结果逐项映射', () {
      expect(
        MiniappShortcutResult.parse('requested'),
        MiniappShortcutResult.requested,
      );
      expect(MiniappShortcutResult.parse('updated'), MiniappShortcutResult.updated);
      expect(MiniappShortcutResult.parse('pinned'), MiniappShortcutResult.pinned);
      expect(
        MiniappShortcutResult.parse('unsupported'),
        MiniappShortcutResult.unsupported,
      );
      expect(MiniappShortcutResult.parse('boom'), MiniappShortcutResult.failed);
    });

    test('查询状态时把 appId 带过去', () async {
      reply = 'available';
      final MiniappShortcutState state =
          await NativeBridge.miniappShortcutState('com.a.ledger');
      expect(state, MiniappShortcutState.available);
      expect(calls.single.method, 'miniappShortcutState');
      expect(calls.single.arguments, <String, Object?>{'appId': 'com.a.ledger'});
    });

    test('空 appId 不必往原生跑一趟', () async {
      expect(
        await NativeBridge.miniappShortcutState('  '),
        MiniappShortcutState.unsupported,
      );
      expect(calls, isEmpty);
    });

    test('创建时带上名字与图标路径', () async {
      reply = 'requested';
      final MiniappShortcutResult result = await NativeBridge.createMiniappShortcut(
        appId: 'com.a.ledger',
        title: '记账本',
        iconPath: '/data/app/com.a.ledger/icon.png',
      );
      expect(result, MiniappShortcutResult.requested);
      expect(calls.single.method, 'createMiniappShortcut');
      expect(calls.single.arguments, <String, Object?>{
        'appId': 'com.a.ledger',
        'title': '记账本',
        'iconPath': '/data/app/com.a.ledger/icon.png',
      });
    });
  });

  group('窗口与分享批次', () {
    test('打开窗口时把分享批次 id 一起带过去', () async {
      reply = true;
      final bool ok = await NativeBridge.openMiniappWindow(
        appId: 'com.a.ledger',
        title: '记账本',
        shareToken: 'abc123',
      );
      expect(ok, isTrue);
      expect(calls.single.arguments, <String, Object?>{
        'appId': 'com.a.ledger',
        'title': '记账本',
        'iconPath': null,
        'shareToken': 'abc123',
      });
    });

    test('取批次 id：空白当没有', () async {
      reply = '  ';
      expect(await NativeBridge.takeShareToken(), isNull);
      reply = ' abc123 ';
      expect(await NativeBridge.takeShareToken(), 'abc123');
    });
  });
}
