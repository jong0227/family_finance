import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// 공개 저장소의 GitHub 릴리스(테스트용 pre-release 포함) 중 가장 최근 것.
class AppRelease {
  const AppRelease({required this.version, required this.apkUrl, this.notes});
  final String version;
  final String? apkUrl;
  final String? notes;
}

/// 앱 안 업데이트: 새 버전 확인 → APK 내려받기 → 안드로이드 설치 화면 (Ninedogs 와 같은 방식).
class UpdateService {
  UpdateService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _releases = 'https://api.github.com/repos/jong0227/family_finance/releases?per_page=5';
  static const _channel = MethodChannel('finance/install');

  /// 지금 버전보다 새 릴리스가 있으면 돌려준다. 없거나 확인 실패면 null.
  Future<AppRelease?> newerThan(String current) async {
    try {
      final res = await _client
          .get(Uri.parse(_releases), headers: const {'Accept': 'application/vnd.github+json'})
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final list = (jsonDecode(utf8.decode(res.bodyBytes)) as List).cast<Map<String, Object?>>();
      final candidates = list.where((r) => r['draft'] != true).toList();
      if (candidates.isEmpty) return null;
      final latest = candidates.first;
      final version = normalize(latest['tag_name'] as String? ?? '');
      if (!isNewer(version, current)) return null;
      final apk = ((latest['assets'] as List?) ?? const []).cast<Map<String, Object?>>().where(
        (a) => (a['name'] as String? ?? '').endsWith('.apk'),
      );
      return AppRelease(
        version: version,
        apkUrl: apk.isEmpty ? null : apk.first['browser_download_url'] as String?,
        notes: latest['body'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  /// 내려받아 설치 화면을 띄운다. 사용자가 "설치"를 눌러야 진행된다.
  Future<void> downloadAndInstall(String url, {void Function(double)? onProgress}) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/family_finance-update.apk');
    final response = await _client.send(http.Request('GET', Uri.parse(url)));
    if (response.statusCode != 200) throw Exception('내려받지 못했어요 (${response.statusCode})');
    final total = response.contentLength ?? 0;
    var received = 0;
    final sink = file.openWrite();
    try {
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress?.call(received / total);
      }
    } finally {
      await sink.close();
    }
    await _channel.invokeMethod('installApk', {'path': file.path});
  }

  static String normalize(String raw) {
    var v = raw.trim();
    if (v.startsWith('v') || v.startsWith('V')) v = v.substring(1);
    return v.split('+').first;
  }

  static bool isNewer(String candidate, String current) {
    List<int> parts(String v) => normalize(v).split('.').map((p) => int.tryParse(p) ?? 0).toList();
    final a = parts(candidate), b = parts(current);
    for (var i = 0; i < (a.length > b.length ? a.length : b.length); i++) {
      final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }
}
