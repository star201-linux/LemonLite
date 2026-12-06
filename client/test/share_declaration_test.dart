import 'package:flutter_test/flutter_test.dart';
import 'package:lemonlite/data/models/miniapp_metadata.dart';
import 'package:lemonlite/data/models/share_declaration.dart';

void main() {
  group('ShareDeclaration.parse', () {
    test('对象写法读取 mimeTypes / multiple / label', () {
      final ShareDeclaration? share = ShareDeclaration.parse(<String, dynamic>{
        'mimeTypes': <String>['Text/Plain', 'image/*', 'image/*'],
        'multiple': true,
        'label': ' 导入到账本 ',
      });
      expect(share, isNotNull);
      expect(share!.mimeTypes, <String>['text/plain', 'image/*']);
      expect(share.multiple, isTrue);
      expect(share.label, '导入到账本');
    });

    test('数组写法等价于只声明 mimeTypes', () {
      final ShareDeclaration? share = ShareDeclaration.parse(<String>['text/plain']);
      expect(share!.mimeTypes, <String>['text/plain']);
      expect(share.multiple, isFalse);
      expect(share.label, isEmpty);
    });

    test('没有斜杠的条目被丢弃，全空则视为没声明', () {
      expect(ShareDeclaration.parse(<String>['text', '  ']), isNull);
      expect(ShareDeclaration.parse(null), isNull);
      expect(ShareDeclaration.parse(<String, dynamic>{}), isNull);
    });

    test('mimeTypes 写成单个字符串也接受', () {
      final ShareDeclaration? share =
          ShareDeclaration.parse(<String, dynamic>{'mimeTypes': 'application/pdf'});
      expect(share!.mimeTypes, <String>['application/pdf']);
    });
  });

  group('匹配规则', () {
    const ShareDeclaration share = ShareDeclaration(
      mimeTypes: <String>['text/plain', 'image/*'],
      multiple: false,
    );

    test('精确匹配忽略大小写', () {
      expect(share.accepts('TEXT/PLAIN'), isTrue);
      expect(matchesMime(<String>['text/plain'], 'text/html'), isFalse);
    });

    test('type/* 命中同主类型', () {
      expect(share.accepts('image/png'), isTrue);
      expect(share.accepts('image/jpeg'), isTrue);
      expect(share.accepts('video/mp4'), isFalse);
    });

    test('*/* 接收一切', () {
      expect(matchesMime(<String>['*/*'], 'application/zip'), isTrue);
      expect(matchesMime(<String>['*/*'], 'text/plain'), isTrue);
    });

    test('多文件要求 multiple', () {
      expect(share.accepts('image/png', fileCount: 2), isFalse);
      const ShareDeclaration multi = ShareDeclaration(
        mimeTypes: <String>['image/*'],
        multiple: true,
      );
      expect(multi.accepts('image/png', fileCount: 3), isTrue);
    });

    test('空 MIME 一律不接收', () {
      expect(share.accepts(''), isFalse);
      expect(matchesMime(<String>['*/*'], ''), isFalse);
    });
  });

  group('MiniappMetadata 集成', () {
    Map<String, dynamic> base() => <String, dynamic>{
      'id': 'com.demo.ledger',
      'name': '记账本',
      'version': '1.0.0',
      'entry': 'index.html',
    };

    test('没有 share 字段时为 null', () {
      expect(MiniappMetadata.parse(base())!.share, isNull);
    });

    test('带 share 时解析成声明', () {
      final MiniappMetadata meta = MiniappMetadata.parse(<String, dynamic>{
        ...base(),
        'share': <String, dynamic>{
          'mimeTypes': <String>['text/plain'],
          'label': '导入账单',
        },
      })!;
      expect(meta.share!.mimeTypes, <String>['text/plain']);
      expect(meta.share!.label, '导入账单');
    });

    test('toJson 往返保留 share', () {
      final MiniappMetadata meta = MiniappMetadata.parse(<String, dynamic>{
        ...base(),
        'share': <String>['image/*'],
      })!;
      final MiniappMetadata again =
          MiniappMetadata.parse(meta.toJson())!;
      expect(again.share!.mimeTypes, <String>['image/*']);
    });
  });
}
