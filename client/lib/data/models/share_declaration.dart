import 'package:flutter/foundation.dart';

/// 小程序在 `metadata.json` 里声明的「能接收哪些系统分享」。
///
/// 写法（推荐）：
/// ```json
/// "share": {
///   "mimeTypes": ["text/plain", "image/*"],
///   "multiple": false,
///   "label": "导入到账本"
/// }
/// ```
/// 也接受简写：`"share": ["text/plain", "image/*"]`。
@immutable
class ShareDeclaration {
  const ShareDeclaration({
    required this.mimeTypes,
    this.multiple = false,
    this.label = '',
  });

  /// 能接收的 MIME 类型，支持 `image/*` 与 `*/*`。
  final List<String> mimeTypes;

  /// 是否接受一次分享多个文件。
  final bool multiple;

  /// 选择器里显示的动作说明；空 = 用「用 <小程序名> 打开」。
  final String label;

  bool get enabled => mimeTypes.isNotEmpty;

  /// 是否接收 [mimeType]；[fileCount] > 1 时还要求声明了 multiple。
  bool accepts(String mimeType, {int fileCount = 1}) {
    if (!enabled) return false;
    if (fileCount > 1 && !multiple) return false;
    return matchesMime(mimeTypes, mimeType);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'mimeTypes': mimeTypes,
    if (multiple) 'multiple': true,
    if (label.isNotEmpty) 'label': label,
  };

  /// 解析 `share` 字段；没有、格式不对、或规范化后为空都返回 null。
  static ShareDeclaration? parse(Object? raw) {
    if (raw is List) {
      final List<String> types = _normalize(raw);
      return types.isEmpty ? null : ShareDeclaration(mimeTypes: types);
    }
    if (raw is! Map) return null;

    final List<String> types = _normalize(raw['mimeTypes'] ?? raw['types']);
    if (types.isEmpty) return null;

    final Object? multiple = raw['multiple'];
    return ShareDeclaration(
      mimeTypes: types,
      multiple: multiple == true,
      label: (raw['label'] as Object?)?.toString().trim() ?? '',
    );
  }

  static List<String> _normalize(Object? raw) {
    final Iterable<Object?> values = raw is List
        ? raw
        : raw is String
        ? <Object?>[raw]
        : const <Object?>[];
    final List<String> result = <String>[];
    for (final Object? value in values) {
      final String type = value?.toString().trim().toLowerCase() ?? '';
      if (type.isEmpty || !type.contains('/')) continue;
      if (!result.contains(type)) result.add(type);
    }
    return result;
  }
}

/// 判断 [actual] 是否命中 [patterns] 里的任意一条。
///
/// 规则与 Intent Filter 一致：精确匹配忽略大小写，`type/*` 匹配同主类型，
/// `*/*` 匹配一切。
bool matchesMime(Iterable<String> patterns, String actual) {
  final String target = actual.trim().toLowerCase();
  if (target.isEmpty) return false;
  for (final String pattern in patterns) {
    if (pattern == '*/*') return true;
    if (pattern == target) return true;
    if (pattern.endsWith('/*') &&
        target.startsWith(pattern.substring(0, pattern.length - 1))) {
      return true;
    }
  }
  return false;
}
