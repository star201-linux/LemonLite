import 'package:flutter/foundation.dart';

import '../../core/miniapp_web_origin.dart';

/// 分享进来的一个文件。
@immutable
class SharedFile {
  const SharedFile({
    required this.name,
    required this.path,
    required this.size,
    this.mimeType = 'application/octet-stream',
  });

  final String name;

  /// 本机绝对路径。
  final String path;
  final int size;
  final String mimeType;

  Map<String, dynamic> toJs({required String url}) => <String, dynamic>{
    'name': name,
    'size': size,
    'mimeType': mimeType,
    'url': url,
  };

  static SharedFile? parse(Object? raw) {
    if (raw is! Map) return null;
    final String path = (raw['path'] ?? '').toString();
    if (path.isEmpty) return null;
    final String name = (raw['name'] ?? '').toString().trim();
    return SharedFile(
      name: name.isEmpty ? 'file' : name,
      path: path,
      size: int.tryParse('${raw['size'] ?? 0}') ?? 0,
      mimeType: (raw['mimeType'] ?? 'application/octet-stream').toString(),
    );
  }
}

/// 一次系统分享的内容：文本、标题、若干文件。
@immutable
class SharePayload {
  const SharePayload({
    required this.mimeType,
    this.text = '',
    this.subject = '',
    this.files = const <SharedFile>[],
    this.token = '',
  });

  final String mimeType;
  final String text;
  final String subject;
  final List<SharedFile> files;

  /// 落地到小程序目录时生成的批次标识；空 = 还在收件箱里
  final String token;

  bool get isEmpty => text.trim().isEmpty && files.isEmpty;

  int get fileCount => files.length;

  SharePayload copyWith({
    List<SharedFile>? files,
    String? token,
  }) => SharePayload(
    mimeType: mimeType,
    text: text,
    subject: subject,
    files: files ?? this.files,
    token: token ?? this.token,
  );

  /// 交给小程序的 JSON；文件带虚拟源地址。
  Map<String, dynamic> toJs({required String appId}) => <String, dynamic>{
    'mimeType': mimeType,
    if (text.isNotEmpty) 'text': text,
    if (subject.isNotEmpty) 'subject': subject,
    'files': <Map<String, dynamic>>[
      for (final SharedFile file in files)
        file.toJs(
          url: token.isEmpty
              ? ''
              : MiniappWebOrigin.shareUrl(
                  appId: appId,
                  token: token,
                  name: file.name,
                ).toString(),
        ),
    ],
  };

  /// 平台通道传来的 JSON → 模型。没有任何内容时返回 null。
  static SharePayload? parse(Map<String, dynamic> json) {
    final List<SharedFile> files = <SharedFile>[];
    final Object? rawFiles = json['files'];
    if (rawFiles is List) {
      for (final Object? raw in rawFiles) {
        final SharedFile? file = SharedFile.parse(raw);
        if (file != null) files.add(file);
      }
    }

    final String text = (json['text'] ?? '').toString();
    if (text.trim().isEmpty && files.isEmpty) return null;

    String mime = (json['mimeType'] ?? '').toString().trim();
    if (mime.isEmpty || mime == '*/*') {
      final String first = files.isNotEmpty ? files.first.mimeType : '';
      if (first.isNotEmpty && first != '*/*') {
        mime = first;
      } else if (mime.isEmpty) {
        mime = files.isNotEmpty ? files.first.mimeType : 'text/plain';
      }
    }

    return SharePayload(
      mimeType: mime,
      text: text,
      subject: (json['subject'] ?? '').toString(),
      files: files,
    );
  }
}
