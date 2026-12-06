import 'dart:io';

import 'package:flutter/material.dart';

import '../../data/models/share_payload.dart';
import '../../data/services/share_target_service.dart';

/// 弹出「用小程序打开」的选择器；用户取消返回 null。
Future<ShareTarget?> showShareTargetSheet(
  BuildContext context, {
  required SharePayload payload,
  required List<ShareTarget> targets,
}) {
  return showModalBottomSheet<ShareTarget>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (BuildContext ctx) =>
        _ShareTargetSheet(payload: payload, targets: targets),
  );
}

class _ShareTargetSheet extends StatelessWidget {
  const _ShareTargetSheet({required this.payload, required this.targets});

  final SharePayload payload;
  final List<ShareTarget> targets;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final double maxHeight = MediaQuery.sizeOf(context).height * 0.66;

    // 同名小程序并列时补 appId，避免选择器里出现两个一模一样的条目
    final Map<String, int> nameCount = <String, int>{};
    for (final ShareTarget t in targets) {
      nameCount[t.name] = (nameCount[t.name] ?? 0) + 1;
    }

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('用小程序打开', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 6),
                  Text(
                    _summary(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (targets.isEmpty)
              _EmptyState(payload: payload)
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 8),
                  itemCount: targets.length,
                  itemBuilder: (BuildContext ctx, int index) {
                    final ShareTarget target = targets[index];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 4,
                      ),
                      leading: _TargetIcon(target: target),
                      title: Text(target.name),
                      subtitle: Text(
                        _subtitle(target, nameCount),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.of(ctx).pop(target),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _subtitle(ShareTarget target, Map<String, int> nameCount) {
    final String action =
        target.label.isEmpty ? '用 ${target.name} 打开' : target.label;
    return (nameCount[target.name] ?? 0) > 1
        ? '$action · ${target.appId}'
        : action;
  }

  String _summary() {
    final List<String> parts = <String>['类型 ${payload.mimeType}'];
    if (payload.fileCount > 0) {
      parts.add(payload.fileCount == 1
          ? '1 个文件'
          : '${payload.fileCount} 个文件');
    }
    final String text = payload.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (text.isNotEmpty) {
      parts.add(text.length <= 60 ? text : '${text.substring(0, 60)}…');
    }
    return parts.join(' · ');
  }
}

class _TargetIcon extends StatelessWidget {
  const _TargetIcon({required this.target});

  final ShareTarget target;

  @override
  Widget build(BuildContext context) {
    final String? path = target.iconPath;
    if (path != null && File(path).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.file(
          File(path),
          width: 44,
          height: 44,
          fit: BoxFit.cover,
          errorBuilder: (BuildContext _, Object __, StackTrace? ___) =>
              _fallback(context),
        ),
      );
    }
    return _fallback(context);
  }

  Widget _fallback(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(Icons.widgets_outlined, color: scheme.onSecondaryContainer),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.payload});

  final SharePayload payload;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
      child: Column(
        children: <Widget>[
          Icon(
            Icons.extension_off_outlined,
            size: 40,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            '没有小程序能接收 ${payload.mimeType}',
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            '小程序要在 metadata.json 里声明 share.mimeTypes 才会出现在这里。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
