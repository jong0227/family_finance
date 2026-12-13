import 'package:ninedogs_core/ninedogs_core.dart';

import '../../domain/subscription_edit.dart';

/// 서버에서 본 가장 높은 계약 버전: 구독 문서 `cv`(없으면 1)와 `meta/contract.version`.
int maxContractVersion({required Iterable<Map<String, Object?>> subscriptionDocs, Map<String, Object?>? contractDoc}) {
  var max = 1;
  for (final d in subscriptionDocs) {
    final cv = (d['cv'] as num?)?.toInt() ?? 1;
    if (cv > max) max = cv;
  }
  for (final k in const ['version', 'minReaderVersion']) {
    final v = (contractDoc?[k] as num?)?.toInt();
    if (v != null && v > max) max = v;
  }
  return max;
}

/// 구독 문서에 쓸 Map — **core 코덱 출력 그대로**(`cv` 포함). 이 앱의 필드를 섞지 않는다.
Map<String, Object?> subscriptionWritePayload(Subscription s) {
  if (!isValidOwner(s.owner)) throw ArgumentError.value(s.owner, 'owner', 'a/b/null 만 가능');
  final json = s.toJson();
  assert(json['cv'] == kContractVersion);
  return json;
}

/// 구독 문서 입출력 (Firestore 구현은 [SharedHouseholdStore], 테스트는 메모리).
abstract class SubscriptionDocs {
  Future<List<Map<String, Object?>>> readAll();
  Future<Map<String, Object?>?> readContract();
  Future<void> merge(String id, Map<String, Object?> data);
  Future<void> remove(String id);
}

/// 구독 쓰기의 유일한 길: 계약 버전 확인 → `set(merge)`(계약 필드만) / 그 문서 하나만 삭제.
class SubscriptionWriter {
  SubscriptionWriter(this._docs);
  final SubscriptionDocs _docs;

  Future<void> _guard() async {
    final seen = maxContractVersion(subscriptionDocs: await _docs.readAll(), contractDoc: await _docs.readContract());
    if (seen > kContractVersion) throw ContractTooNewException(seen);
  }

  Future<void> save(Subscription s) async {
    final payload = subscriptionWritePayload(s);
    await _guard();
    await _docs.merge(s.id, payload);
  }

  Future<void> delete(String id) async {
    await _guard();
    await _docs.remove(id);
  }
}
