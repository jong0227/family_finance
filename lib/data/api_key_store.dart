import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Claude API 키 보관소. 키는 이 폰의 보안 저장소에만 둔다(Firestore·SharedPreferences·로그 금지).
abstract interface class ApiKeyStore {
  Future<String?> read();
  Future<void> write(String key);
  Future<void> delete();
}

/// 저장·삭제가 실패했을 때. 글에 키가 들어가지 않는다.
class ApiKeyStoreException implements Exception {
  const ApiKeyStoreException(this.message);
  final String message;
  @override
  String toString() => 'ApiKeyStoreException($message)';
}

class SecureApiKeyStore implements ApiKeyStore {
  SecureApiKeyStore([FlutterSecureStorage? storage]) : _s = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _s;
  static const _name = 'claude_api_key_v1';

  @override
  Future<String?> read() async {
    try {
      final v = await _s.read(key: _name);
      return v == null || v.isEmpty ? null : v;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String key) async {
    try {
      await _s.write(key: _name, value: key);
    } catch (_) {
      throw const ApiKeyStoreException('키를 저장하지 못했어요');
    }
  }

  @override
  Future<void> delete() async {
    try {
      await _s.delete(key: _name);
    } catch (_) {
      throw const ApiKeyStoreException('키를 지우지 못했어요');
    }
  }
}
