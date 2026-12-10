
import 'package:flutter/material.dart';

import '../../core/native_bridge.dart';
import '../../data/services/application_registry.dart';
import '../../data/services/icon_cache_service.dart';
import '../../data/services/installed_app_info.dart';
import '../../data/services/miniapp_package_service.dart';
import '../../data/services/miniapp_storage_service.dart';
import '../../data/services/update_service.dart';
import '../../theme/app_theme.dart';
import '../home/widgets/app_icon.dart';
import '../miniapp/miniapp_host.dart';
import '../permissions/permission_controller_page.dart';
import '../storage/storage_page.dart';

class AppManageDetailPage extends StatefulWidget {
  const AppManageDetailPage({
    super.key,
    required this.appId,
    required this.appName,
  });

  final String appId;
  final String appName;

  static Route<void> route({required String appId, required String appName}) =>
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            AppManageDetailPage(appId: appId, appName: appName),
      );

  @override
  State<AppManageDetailPage> createState() => _AppManageDetailPageState();
}

class _AppManageDetailPageState extends State<AppManageDetailPage> {
  late Future<MiniappStorageUsage> _usageFuture;

  /// 本地缓存的图标（有就优先显示，断网也有图）
  String? _localIcon;

  /// 包内 metadata.json 的展示信息：这一页显示的就是「装在本机的这一个包」
  InstalledAppInfo? _info;

  /// 桌面快捷方式的当前状态；null = 还在查
  MiniappShortcutState? _shortcut;

  @override
  void initState() {
    super.initState();
    _usageFuture = MiniappStorageService.instance.usageOf(
      widget.appId,
      name: widget.appName,
    );
    _loadInfo();
    _loadShortcut();
  }

  Future<void> _loadShortcut() async {
    final MiniappShortcutState state =
        await NativeBridge.miniappShortcutState(widget.appId);
    if (!mounted) return;
    setState(() => _shortcut = state);
  }

  /// 请求把这一条固定到桌面。已经在桌面上的话，原生侧会原地刷新名字与图标。
  Future<void> _createShortcut(String name) async {
    final MiniappShortcutResult result =
        await NativeBridge.createMiniappShortcut(
          appId: widget.appId,
          title: name,
          iconPath: _info?.iconPath ?? _localIcon,
        );
    switch (result) {
      case MiniappShortcutResult.requested:
        AppTheme.showToast('已请求添加到桌面，请在系统弹窗里确认');
      case MiniappShortcutResult.updated:
        AppTheme.showToast('桌面快捷方式已更新');
      case MiniappShortcutResult.pinned:
        AppTheme.showToast('「$name」已经在桌面上了');
      case MiniappShortcutResult.unsupported:
        AppTheme.showToast('当前桌面不支持固定快捷方式', isError: true);
      case MiniappShortcutResult.failed:
        AppTheme.showToast('创建快捷方式失败，请稍后再试', isError: true);
    }
    await _loadShortcut();
  }

  /// 名称 / 图标 / 版本一律读包自己的 JSON（见 installed_app_info.dart）
  Future<void> _loadInfo() async {
    final InstalledAppInfo info = await loadInstalledAppInfo(widget.appId);
    String? icon = info.iconPath;
    icon ??= await IconCacheService.instance.ensure(
      appId: widget.appId,
      url: info.iconUrl,
    );
    if (!mounted) return;
    setState(() {
      _info = info;
      _localIcon = icon;
    });
  }

  @override
  Widget build(BuildContext context) {
    final RegisteredApp? app = ApplicationRegistry.instance.byId(widget.appId);
    final String name = _info?.name ?? app?.displayName ?? widget.appName;

    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: <Widget>[
          _header(context, app, name),
          _section(context, '快捷方式', <Widget>[
            _shortcutTile(context, name),
          ]),
          _section(context, '权限', <Widget>[
            ListTile(
              leading: const Icon(Icons.verified_user_outlined),
              title: const Text('权限管理'),
              subtitle: const Text('摄像头、麦克风、手机存储'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                PermissionControllerPage.route(
                  appId: widget.appId,
                  appName: name,
                ),
              ),
            ),
          ]),
          _section(context, '数据', <Widget>[
            ListTile(
              leading: const Icon(Icons.sd_storage_outlined),
              title: const Text('数据与存储'),
              subtitle: const Text('键值、共享目录与私有目录'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await Navigator.of(context).push(
                  MiniappDataPage.route(appId: widget.appId, appName: name),
                );
                if (!mounted) return;
                setState(() {
                  _usageFuture = MiniappStorageService.instance.usageOf(
                    widget.appId,
                    name: widget.appName,
                  );
                });
              },
            ),
          ]),
          _section(context, '移除', <Widget>[
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                '移除应用',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              subtitle: const Text('从应用清单与权限管理里移除；数据可选一并清除'),
              onTap: _confirmRemove,
            ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text(
              '移除会删掉本机这一个包（含 app.zip）以及应用清单与权限记录。'
              '下次从主页再次打开同一个小程序时会重新下载安装。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _shortcutTile(BuildContext context, String name) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final MiniappShortcutState? state = _shortcut;
    final bool unsupported = state == MiniappShortcutState.unsupported;
    final bool pinned = state == MiniappShortcutState.pinned;
    final String subtitle = switch (state) {
      null => '正在检查桌面是否支持…',
      MiniappShortcutState.unsupported => '当前桌面不支持固定快捷方式',
      MiniappShortcutState.pinned => '已在桌面：点按可更新名称与图标',
      MiniappShortcutState.available => '像普通应用一样，从桌面直接打开它',
    };

    return ListTile(
      leading: Icon(
        Icons.add_to_home_screen_outlined,
        color: unsupported ? Theme.of(context).disabledColor : null,
      ),
      title: const Text('在桌面创建快捷方式'),
      subtitle: Text(subtitle),
      trailing: pinned
          ? Icon(Icons.check_circle, color: scheme.primary)
          : unsupported
          ? null
          : const Icon(Icons.chevron_right),
      enabled: !unsupported,
      onTap: unsupported ? null : () => _createShortcut(name),
    );
  }

  Widget _header(BuildContext context, RegisteredApp? app, String name) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final InstalledAppInfo? info = _info;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Row(
        children: <Widget>[
          AppIcon(
            name: name,
            iconUrl: info?.iconUrl ?? app?.icon,
            localPath: _localIcon,
            size: 64,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(name, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                SelectableText(
                  '${widget.appId}'
                  '${(info?.version ?? '').isEmpty ? '' : ' · ${info!.versionLabel}'}'
                  '${info != null && !info.installed ? ' · 安装包已丢失' : ''}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                FutureBuilder<MiniappStorageUsage>(
                  future: _usageFuture,
                  builder:
                      (
                        BuildContext context,
                        AsyncSnapshot<MiniappStorageUsage> snapshot,
                      ) {
                        final MiniappStorageUsage? usage = snapshot.data;
                        return Text(
                          usage == null
                              ? '统计中…'
                              : '占用 ${usage.totalLabel} · ${usage.summaryLabel}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        );
                      },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmRemove() async {
    bool clearData = false;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setInner) => AlertDialog(
          title: const Text('移除这个应用？'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '它会从应用清单与权限管理器里消失，权限记录一并清掉，'
                '**下载到本机的小程序文件也会被删除**（下次点「打开」会重新下载）。',
                style: Theme.of(ctx).textTheme.bodyMedium,
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: clearData,
                onChanged: (bool? value) =>
                    setInner(() => clearData = value ?? false),
                title: const Text('同时清除它的数据'),
                subtitle: const Text('键值存储与两个文件目录都会被删掉，不可恢复'),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
                foregroundColor: Theme.of(ctx).colorScheme.onError,
              ),
              child: const Text('移除'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;

    // 顺序很重要：
    //   1. 先把这个小程序的后台会话关掉 —— 它的 WebView 已经加载了
    //      本地页面的文件被删掉后再继续跑只会得到一堆「资源丢失」。
    //   2. 再删包目录（这才是「移除」应有的含义：不占空间了）。
    //   3. 数据是可选项（用户可能只是不想留文件，但想保留记录）。
    await MiniappHost.instance.close(widget.appId);
    await MiniappPackageService.instance.remove(widget.appId);
    if (clearData) {
      await MiniappStorageService.instance.clearAllData(widget.appId);
    }
    await ApplicationRegistry.instance.remove(widget.appId);
    // 本机缓存的图标与待更新状态也一起清掉（否则列表里会留一个孤儿图标）
    await IconCacheService.instance.remove(widget.appId);
    UpdateService.instance.forget(widget.appId);
    if (!mounted) return;
    AppTheme.showToast('已移除「${widget.appName}」，本机文件已删除');
    Navigator.of(context).pop();
  }

  Widget _section(BuildContext context, String title, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
          Card.outlined(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(children: children),
          ),
        ],
      ),
    );
  }
}
