import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../../core/globals.dart';
import '../../core/native_bridge.dart';
import '../../pages/share/share_target_sheet.dart';
import '../models/miniapp_permission.dart';
import '../models/share_payload.dart';
import 'miniapp_package_service.dart';
import 'share_target_service.dart';
import '../../pages/miniapp/miniapp_host.dart';

/// 接管「系统分享 → 用小程序打开」的整条链路。
class ShareIntake with WidgetsBindingObserver {
  ShareIntake._();

  static final ShareIntake instance = ShareIntake._();

  bool _handling = false;
  bool _started = false;

  /// 在 App 首帧后调用一次：拉取冷启动时暂存的内容，并挂上热启动信号。
  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    NativeBridge.setShareSignalHandler(() {
      unawaited(handlePending());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(handlePending());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 原生信号有可能早于 Dart 侧挂好 handler，回到前台时再补一次
    if (state == AppLifecycleState.resumed) unawaited(handlePending());
  }

  /// 取一次待处理的分享；没有就什么也不做。
  Future<void> handlePending() async {
    if (_handling) return;
    _handling = true;
    try {
      final Map<String, dynamic>? raw = await NativeBridge.takeShareIntent();
      if (raw == null) return;
      final SharePayload? payload = SharePayload.parse(raw);
      if (payload == null || payload.isEmpty) return;
      await _dispatch(payload);
    } catch (e, s) {
      lemonLogError('ShareIntake', '处理分享失败：$e\n$s');
    } finally {
      _handling = false;
    }
  }

  Future<void> _dispatch(SharePayload payload) async {
    final List<ShareTarget> targets =
        await ShareTargetService.instance.candidates(payload);

    final ShareTarget? target = await _pickTarget(payload, targets);
    if (target == null) {
      await _dropInbox(payload);
      return;
    }

    final InstalledPackage? pkg =
        await MiniappPackageService.instance.installed(target.appId);
    if (pkg == null) {
      await _dropInbox(payload);
      return;
    }

    final SharePayload staged =
        await ShareTargetService.instance.stage(target.appId, payload);
    if (staged.files.isEmpty && payload.files.isNotEmpty) {
      // 一个文件都没复制成功：不打开，免得小程序拿到空内容
      await _dropInbox(payload);
      return;
    }

    // 和从详情页打开一样，走独立任务：这样关掉主界面之后小程序照样在跑，
    // 切换器里也是它自己的一张卡。token 指向刚落地的 .share/<token>/。
    final bool asWindow = await NativeBridge.openMiniappWindow(
      appId: target.appId,
      title: target.name,
      iconPath: target.iconPath,
      shareToken: staged.token,
    );
    if (asWindow) return;

    await MiniappHost.instance.open(
      appId: target.appId,
      title: target.name,
      installedPackage: pkg,
      declaredPermissions:
          pkg.metadata?.declaredPermissions ?? const <MiniappPermission>[],
      share: staged,
    );
  }

  /// 取 context 与弹窗放在同一段同步代码里，避免跨 await 持有 context。
  Future<ShareTarget?> _pickTarget(
    SharePayload payload,
    List<ShareTarget> targets,
  ) {
    final BuildContext? context = lemonNavigatorKey.currentContext;
    if (context == null || !context.mounted) {
      return Future<ShareTarget?>.value();
    }
    return showShareTargetSheet(context, payload: payload, targets: targets);
  }

  Future<void> _dropInbox(SharePayload payload) async {
    for (final SharedFile file in payload.files) {
      try {
        final File f = File(file.path);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {
        // 清理失败只会多占一点空间
      }
    }
  }
}
