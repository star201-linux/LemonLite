import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

import '../models/miniapp_metadata.dart';
import '../models/share_declaration.dart';
import '../models/share_payload.dart';
import 'installed_app_info.dart';
import 'miniapp_package_service.dart';

/// 一个能接收当前分享的小程序。
class ShareTarget {
  const ShareTarget({
    required this.appId,
    required this.name,
    this.label = '',
    this.iconPath,
  });

  final String appId;
  final String name;

  /// 小程序自定义的动作说明（`share.label`）
  final String label;

  /// 包内图标绝对路径
  final String? iconPath;
}

/// 分享目标的筛选与文件落地。
class ShareTargetService {
  ShareTargetService._();

  static final ShareTargetService instance = ShareTargetService._();

  /// 落盘时的批次描述文件。窗口是另一个引擎，「这次分享了什么」只能靠它接回来。
  static const String manifestName = 'payload.json';

  final Random _random = Random.secure();

  /// 列出所有声明过、且能接收 [payload] 的小程序，按名字排序。
  Future<List<ShareTarget>> candidates(SharePayload payload) async {
    final List<InstalledPackage> packages =
        await MiniappPackageService.instance.installedAll();

    final List<ShareTarget> targets = <ShareTarget>[];
    for (final InstalledPackage pkg in packages) {
      final MiniappMetadata? meta = pkg.metadata;
      final ShareDeclaration? share = meta?.share;
      if (share == null || !share.enabled) continue;
      if (!share.accepts(payload.mimeType, fileCount: payload.fileCount)) {
        continue;
      }
      targets.add(
        ShareTarget(
          appId: pkg.appId,
          name: meta!.name,
          label: share.label,
        ),
      );
    }
    if (targets.isEmpty) return targets;

    final Map<String, InstalledAppInfo> infos = await loadInstalledAppInfos(
      targets.map((ShareTarget t) => t.appId),
    );
    final List<ShareTarget> result = <ShareTarget>[
      for (final ShareTarget t in targets)
        ShareTarget(
          appId: t.appId,
          name: infos[t.appId]?.name ?? t.name,
          label: t.label,
          iconPath: infos[t.appId]?.iconPath,
        ),
    ];
    result.sort((ShareTarget a, ShareTarget b) => a.name.compareTo(b.name));
    return result;
  }

  /// 把收件箱里的文件复制到该小程序的 `.share/<token>/`，返回带 token 的 payload。
  Future<SharePayload> stage(String appId, SharePayload payload) async {
    final Directory appDir = await MiniappPackageService.instance.appDir(appId);
    final String token = _newToken();
    final Directory dir = Directory(p.join(appDir.path, '.share', token));
    dir.createSync(recursive: true);

    final List<SharedFile> staged = <SharedFile>[];
    final Set<String> used = <String>{};
    for (final SharedFile file in payload.files) {
      final File source = File(file.path);
      if (!source.existsSync()) continue;
      final String name = _unique(_safeName(file.name), used);
      final File target = File(p.join(dir.path, name));
      source.copySync(target.path);
      staged.add(
        SharedFile(
          name: name,
          path: target.path,
          size: target.lengthSync(),
          mimeType: file.mimeType,
        ),
      );
      // 收件箱里的副本用完就删；用户原始文件在系统里另有一份
      if (p.split(file.path).contains('share-inbox')) {
        try {
          source.deleteSync();
        } catch (_) {
          // 删不掉只是占点空间，不影响这次分享
        }
      }
    }

    final SharePayload result = payload.copyWith(files: staged, token: token);
    _writeManifest(dir, result);
    return result;
  }

  /// 读回某一次已经落地的分享（窗口冷启动 / 被提到前台时用）。
  ///
  /// 批次目录里的 [manifestName] 是唯一凭据：没有它、或者里面的文件路径
  /// 不在这批目录里，都不认 —— 这个文件在应用私有目录里，但也没理由放宽。
  Future<SharePayload?> staged(String appId, String token) async {
    final String trimmed = token.trim();
    if (!RegExp(r'^[a-z0-9]+$').hasMatch(trimmed)) return null;

    final Directory appDir = await MiniappPackageService.instance.appDir(appId);
    final Directory dir = Directory(p.join(appDir.path, '.share', trimmed));
    final File manifest = File(p.join(dir.path, manifestName));
    if (!manifest.existsSync()) return null;

    try {
      final Object? decoded = jsonDecode(manifest.readAsStringSync());
      if (decoded is! Map) return null;
      final SharePayload? payload = SharePayload.parse(
        Map<String, dynamic>.from(decoded),
      );
      if (payload == null) return null;

      final List<SharedFile> files = payload.files
          .where((SharedFile f) => p.isWithin(dir.path, f.path))
          .toList();
      if (files.length != payload.files.length) {
        // 有条目指到批次目录外面：整批不认，免得把别的文件递给小程序
        return null;
      }
      return SharePayload(
        mimeType: payload.mimeType,
        text: payload.text,
        subject: payload.subject,
        files: files,
        token: trimmed,
      );
    } catch (_) {
      return null;
    }
  }

  void _writeManifest(Directory dir, SharePayload payload) {
    try {
      File(p.join(dir.path, manifestName)).writeAsStringSync(
        jsonEncode(<String, Object?>{
          'mimeType': payload.mimeType,
          'text': payload.text,
          'subject': payload.subject,
          'token': payload.token,
          'files': <Map<String, Object?>>[
            for (final SharedFile file in payload.files)
              <String, Object?>{
                'name': file.name,
                'path': file.path,
                'size': file.size,
                'mimeType': file.mimeType,
              },
          ],
        }),
      );
    } catch (_) {
      // 写不进去只是丢一次「窗口里还能不能收到分享」，不影响本次打开
    }
  }

  /// 删掉某个小程序的一次分享批次。
  Future<void> discard(String appId, String token) async {
    if (token.isEmpty) return;
    final Directory appDir = await MiniappPackageService.instance.appDir(appId);
    final Directory dir = Directory(p.join(appDir.path, '.share', token));
    if (dir.existsSync()) {
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {
        // 下一轮写入会覆盖，不值得让关闭流程失败
      }
    }
  }

  String _newToken() {
    final String stamp =
        DateTime.now().millisecondsSinceEpoch.toRadixString(36);
    final String salt = _random.nextInt(1 << 20).toRadixString(36);
    return '$stamp$salt';
  }

  String _safeName(String raw) {
    final String base = p
        .basename(raw)
        .replaceAll(RegExp(r'[\\/:*?"<>|\u0000-\u001f]'), '_')
        .trim();
    if (base.isEmpty || base == '.' || base == '..') return 'file';
    return base.length <= 80 ? base : base.substring(base.length - 80);
  }

  String _unique(String name, Set<String> used) {
    if (used.add(name)) return name;
    final String ext = p.extension(name);
    final String stem = p.basenameWithoutExtension(name);
    for (int i = 2; ; i++) {
      final String candidate = '$stem-$i$ext';
      if (used.add(candidate)) return candidate;
    }
  }
}
