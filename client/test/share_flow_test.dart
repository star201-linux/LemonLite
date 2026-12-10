import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lemonlite/core/miniapp_web_origin.dart';
import 'package:lemonlite/data/services/application_registry.dart';
import 'package:lemonlite/data/models/share_payload.dart';
import 'package:lemonlite/data/services/miniapp_package_service.dart';
import 'package:lemonlite/data/services/settings_service.dart';
import 'package:lemonlite/data/services/share_target_service.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SharePayload.parse', () {
    test('纯文本', () {
      final SharePayload? payload = SharePayload.parse(<String, dynamic>{
        'mimeType': 'text/plain',
        'text': 'hello',
      });
      expect(payload!.text, 'hello');
      expect(payload.mimeType, 'text/plain');
      expect(payload.files, isEmpty);
    });

    test('文件缺失 path 的条目被丢掉', () {
      final SharePayload? payload = SharePayload.parse(<String, dynamic>{
        'mimeType': 'image/png',
        'files': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'a.png', 'path': '/tmp/a.png', 'size': 3},
          <String, dynamic>{'name': 'bad.png'},
        ],
      });
      expect(payload!.fileCount, 1);
      expect(payload.files.first.name, 'a.png');
    });

    test('没有文本也没有文件 → null', () {
      expect(SharePayload.parse(<String, dynamic>{}), isNull);
      expect(SharePayload.parse(<String, dynamic>{'text': '   '}), isNull);
    });

    test('type 是 */* 时退回文件自己的类型', () {
      final SharePayload? payload = SharePayload.parse(<String, dynamic>{
        'mimeType': '*/*',
        'files': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'a.png',
            'path': '/tmp/a.png',
            'mimeType': 'image/png',
          },
        ],
      });
      expect(payload!.mimeType, 'image/png');
    });

    test('mimeType 缺省时按第一个文件推断', () {
      final SharePayload? payload = SharePayload.parse(<String, dynamic>{
        'files': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'a.pdf', 'path': '/tmp/a.pdf', 'mimeType': 'application/pdf'},
        ],
      });
      expect(payload!.mimeType, 'application/pdf');
    });
  });

  group('SharePayload.toJs', () {
    test('带 token 时文件给出虚拟源地址', () {
      const SharePayload payload = SharePayload(
        mimeType: 'image/png',
        token: 'abc',
        files: <SharedFile>[
          SharedFile(name: '猫 照片.png', path: '/x/a.png', size: 10, mimeType: 'image/png'),
        ],
      );
      final Map<String, dynamic> js = payload.toJs(appId: 'com.demo.ledger');
      expect(js['mimeType'], 'image/png');
      final Map<String, dynamic> file =
          (js['files'] as List<dynamic>).first as Map<String, dynamic>;
      expect(file['url'], contains('/com.demo.ledger/~share/abc/'));
      expect(file['url'], contains('%E7%8C%AB'));
    });

    test('没有 token 时地址为空串', () {
      const SharePayload payload = SharePayload(
        mimeType: 'image/png',
        files: <SharedFile>[SharedFile(name: 'a.png', path: '/x/a.png', size: 1)],
      );
      final Map<String, dynamic> js = payload.toJs(appId: 'a');
      final Map<String, dynamic> file =
          (js['files'] as List<dynamic>).first as Map<String, dynamic>;
      expect(file['url'], '');
    });
  });

  group('虚拟源 ~share', () {
    late Directory root;

    setUp(() {
      root = Directory.systemTemp.createTempSync('ll-share-origin-');
    });
    tearDown(() => root.deleteSync(recursive: true));

    test('shareUrl 与 resolve 对上同一个文件', () {
      final File file = File(p.join(root.path, 'com.a', '.share', 't1', 'a.txt'))
        ..createSync(recursive: true)
        ..writeAsStringSync('x');

      final Uri url = MiniappWebOrigin.shareUrl(
        appId: 'com.a',
        token: 't1',
        name: 'a.txt',
      );
      expect(url.toString(), contains('/com.a/~share/t1/a.txt'));

      expect(MiniappWebOrigin.resolve(url, root)!.path, file.path);
    });

    test('点段被规范化后仍不会跑出包目录', () {
      final Uri url = Uri.parse(
        'https://miniapp.lemonlite.local/com.a/~share/t1/../../secret.txt',
      );
      final File? resolved = MiniappWebOrigin.resolve(url, root);
      expect(
        resolved == null ||
            p.isWithin(p.normalize(p.join(root.path, 'com.a')), resolved.path),
        isTrue,
      );
    });

    test('包内普通路径不受影响', () {
      final File file = File(p.join(root.path, 'com.a', 'index.html'))
        ..createSync(recursive: true)
        ..writeAsStringSync('x');
      final Uri url = MiniappWebOrigin.entryUrl(
        appId: 'com.a',
        version: '1',
        entry: 'index.html',
      );
      expect(MiniappWebOrigin.resolve(url, root)!.path, file.path);
    });
  });

  group('ShareTargetService.candidates', () {
    late Directory root;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await SettingsService.init();
      ApplicationRegistry.init();
      root = Directory.systemTemp.createTempSync('ll-share-targets-');
      MiniappPackageService.instance.debugRootOverride = root;
    });
    tearDown(() {
      MiniappPackageService.instance.debugRootOverride = null;
      root.deleteSync(recursive: true);
    });

    void install(String appId, String name, Map<String, dynamic>? share) {
      final Directory dir = Directory(p.join(root.path, appId))
        ..createSync(recursive: true);
      File(p.join(dir.path, 'metadata.json')).writeAsStringSync(
        jsonEncode(<String, dynamic>{
          'id': appId,
          'name': name,
          'version': '1.0.0',
          'entry': 'index.html',
          if (share != null) 'share': share,
        }),
      );
      File(p.join(dir.path, '.install.json')).writeAsStringSync(
        jsonEncode(<String, dynamic>{'version': '1.0.0', 'entry': 'index.html'}),
      );
      File(p.join(dir.path, 'index.html')).writeAsStringSync('<h1>x</h1>');
    }

    test('只列出声明过且类型匹配的小程序', () async {
      install('com.a.ledger', '记账本', <String, dynamic>{
        'mimeTypes': <String>['text/plain'],
      });
      install('com.b.photo', '相册', <String, dynamic>{
        'mimeTypes': <String>['image/*'],
      });
      install('com.c.none', '没声明', null);

      const SharePayload text = SharePayload(mimeType: 'text/plain', text: 'hi');
      final List<ShareTarget> targets =
          await ShareTargetService.instance.candidates(text);

      expect(targets.map((ShareTarget t) => t.appId), <String>['com.a.ledger']);
      expect(targets.first.label, isEmpty);
    });

    test('多文件只命中声明 multiple 的', () async {
      install('com.a.one', '单文件', <String, dynamic>{
        'mimeTypes': <String>['image/*'],
      });
      install('com.b.many', '多文件', <String, dynamic>{
        'mimeTypes': <String>['image/*'],
        'multiple': true,
        'label': '批量导入',
      });

      const SharePayload many = SharePayload(
        mimeType: 'image/png',
        files: <SharedFile>[
          SharedFile(name: 'a.png', path: '/x/a.png', size: 1),
          SharedFile(name: 'b.png', path: '/x/b.png', size: 1),
        ],
      );
      final List<ShareTarget> targets =
          await ShareTargetService.instance.candidates(many);

      expect(targets.map((ShareTarget t) => t.appId), <String>['com.b.many']);
      expect(targets.first.label, '批量导入');
    });

    test('按名字排序', () async {
      install('com.z', 'Zebra', <String, dynamic>{'mimeTypes': <String>['*/*']});
      install('com.a', 'Apple', <String, dynamic>{'mimeTypes': <String>['*/*']});
      const SharePayload any = SharePayload(mimeType: 'application/zip', text: 'x');
      final List<ShareTarget> targets =
          await ShareTargetService.instance.candidates(any);
      expect(targets.map((ShareTarget t) => t.name), <String>['Apple', 'Zebra']);
    });
  });

  group('分享批次落盘与读回', () {
    late Directory root;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await SettingsService.init();
      ApplicationRegistry.init();
      root = Directory.systemTemp.createTempSync('ll-share-stage-');
      MiniappPackageService.instance.debugRootOverride = root;
    });
    tearDown(() {
      MiniappPackageService.instance.debugRootOverride = null;
      root.deleteSync(recursive: true);
    });

    Future<SharePayload> stageText(String appId, String text) async {
      final File source = File(p.join(root.path, 'inbox.txt'))
        ..writeAsStringSync('附件内容');
      return ShareTargetService.instance.stage(
        appId,
        SharePayload(
          mimeType: 'text/plain',
          text: text,
          files: <SharedFile>[
            SharedFile(
              name: 'inbox.txt',
              path: source.path,
              size: source.lengthSync(),
              mimeType: 'text/plain',
            ),
          ],
        ),
      );
    }

    test('stage 写下的批次能被窗口读回来（另一个引擎靠它接住这次分享）', () async {
      final SharePayload staged = await stageText('com.a.ledger', '记一笔');

      final SharePayload? back =
          await ShareTargetService.instance.staged('com.a.ledger', staged.token);

      expect(back, isNotNull);
      expect(back!.text, '记一笔');
      expect(back.mimeType, 'text/plain');
      expect(back.token, staged.token);
      expect(back.fileCount, 1);
      expect(back.files.first.name, 'inbox.txt');
      expect(File(back.files.first.path).readAsStringSync(), '附件内容');
    });

    test('token 只认纯字母数字，带路径的一律不读', () async {
      final SharePayload staged = await stageText('com.a.ledger', 'x');
      expect(
        await ShareTargetService.instance.staged('com.a.ledger', '../${staged.token}'),
        isNull,
      );
      expect(
        await ShareTargetService.instance.staged('com.a.ledger', 'no-such'),
        isNull,
      );
    });

    test('描述文件里的路径指到批次目录外 → 整批不认', () async {
      final SharePayload staged = await stageText('com.a.ledger', 'x');
      final Directory dir = await MiniappPackageService.instance.appDir('com.a.ledger');
      final File manifest = File(p.join(dir.path, '.share', staged.token, ShareTargetService.manifestName));
      manifest.writeAsStringSync(
        jsonEncode(<String, Object?>{
          'mimeType': 'text/plain',
          'text': 'x',
          'files': <Map<String, Object?>>[
            <String, Object?>{'name': 'a.txt', 'path': '/etc/passwd', 'size': 1},
          ],
        }),
      );

      expect(
        await ShareTargetService.instance.staged('com.a.ledger', staged.token),
        isNull,
      );
    });
  });
}
