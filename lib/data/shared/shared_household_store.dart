import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:ninedogs_core/ninedogs_core.dart';

import 'subscription_writer.dart';

/// **Ninedogs 와 공유하는 문서**(가구·초대 코드·구독·사람 이름·기기 기록)의 유일한 입구.
/// 여기 말고 어디서도 이 경로들을 쓰지 않는다 (ARCHITECTURE 3장·15장).
class SharedHouseholdStore {
  SharedHouseholdStore({FirebaseFirestore? firestore}) : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _household(String id) => _db.collection('households').doc(id);

  /// Ninedogs 초대 코드로 가구에 들어간다. 규칙상 "자기 uid 하나를 추가하는 변경"만 허용된다.
  /// 반환: householdId. 코드가 없으면 [InviteCodeNotFound].
  Future<String> joinByInviteCode(String rawCode, String uid) async {
    final code = Household.normalizeCode(rawCode);
    final invite = await _db.collection('inviteCodes').doc(code).get();
    final householdId = invite.data()?['householdId'] as String?;
    if (householdId == null) throw InviteCodeNotFound(code);
    final ref = _household(householdId);
    await ref.update({
      'memberUids': FieldValue.arrayUnion([uid]),
    });
    return householdId;
  }

  /// 초대 코드 없이 시작(건너뛰기): 새 가구를 Ninedogs 와 같은 모양으로 만든다.
  /// 나중에 Ninedogs 에서 이 코드로 연결하면 Ninedogs 가 기기 구독을 합쳐 올린다.
  Future<String> createHousehold(String uid) async {
    final ref = _db.collection('households').doc();
    final household = Household(
      id: ref.id,
      inviteCode: Household.generateCode(),
      memberUids: [uid],
      createdAt: DateTime.now(),
    );
    await ref.set(household.toJson());
    await _db.collection('inviteCodes').doc(household.inviteCode).set({'householdId': ref.id});
    return ref.id;
  }

  Future<String?> inviteCodeOf(String householdId) async =>
      (await _household(householdId).get()).data()?['inviteCode'] as String?;

  /// 구독 목록(실시간). Ninedogs 에서 고치면 바로 바뀐다. 이 단계(M0)는 읽기 전용.
  Stream<List<Subscription>> watchSubscriptions(String householdId) => _household(
    householdId,
  ).collection('subscriptions').snapshots().map((s) => s.docs.map((d) => Subscription.fromJson(d.data())).toList());

  /// 사람 이름(구독 주인 이름표).
  Stream<People> watchPeople(String householdId) =>
      _household(householdId).collection('meta').doc('people').snapshots().map((d) => People.fromJson(d.data()));

  /// 이 기기가 어떤 앱·버전으로 붙어 있는지 남긴다 (Ninedogs 와 같은 문서·모양).
  Future<void> reportClient(String householdId, String uid, String appVersion) =>
      _household(householdId).collection('meta').doc('clients').set({
        uid: {
          'app': 'family_finance',
          'version': appVersion,
          'cv': kContractVersion,
          'at': FieldValue.serverTimestamp(),
        },
      }, SetOptions(merge: true));

  // ── 구독 쓰기 (M3). 계약 필드만, merge, cv 확인 — 전부 SubscriptionWriter 를 거친다 ──

  SubscriptionWriter _writer(String hid) => SubscriptionWriter(_FirestoreSubscriptionDocs(_household(hid)));

  /// 새 구독·고친 구독 하나를 저장한다. 서버에 더 높은 계약 버전이 있으면 [ContractTooNewException].
  Future<void> saveSubscription(String householdId, Subscription s) => _writer(householdId).save(s);

  /// 그 구독 문서 하나만 지운다.
  Future<void> deleteSubscription(String householdId, String id) => _writer(householdId).delete(id);

  /// 서버에서 본 가장 높은 계약 버전(구독 문서 `cv` · `meta/contract`). [kContractVersion] 보다 크면 읽기 전용.
  Stream<int> watchContractVersion(String householdId) {
    final h = _household(householdId);
    late StreamController<int> c;
    List<Map<String, Object?>> subs = const [];
    Map<String, Object?>? contract;
    final subsAll = <StreamSubscription<Object?>>[];
    void emit() => c.add(maxContractVersion(subscriptionDocs: subs, contractDoc: contract));
    c = StreamController<int>(
      onListen: () {
        subsAll.add(
          h.collection('subscriptions').snapshots().listen((s) {
            subs = [for (final d in s.docs) d.data()];
            emit();
          }, onError: c.addError),
        );
        subsAll.add(
          h.collection('meta').doc('contract').snapshots().listen((d) {
            contract = d.data();
            emit();
          }, onError: c.addError),
        );
      },
      onCancel: () async {
        for (final s in subsAll) {
          await s.cancel();
        }
      },
    );
    return c.stream;
  }
}

class _FirestoreSubscriptionDocs implements SubscriptionDocs {
  _FirestoreSubscriptionDocs(this._household);
  final DocumentReference<Map<String, dynamic>> _household;

  CollectionReference<Map<String, dynamic>> get _subs => _household.collection('subscriptions');

  @override
  Future<List<Map<String, Object?>>> readAll() async => [for (final d in (await _subs.get()).docs) d.data()];

  @override
  Future<Map<String, Object?>?> readContract() async =>
      (await _household.collection('meta').doc('contract').get()).data();

  @override
  Future<void> merge(String id, Map<String, Object?> data) => _subs.doc(id).set(data, SetOptions(merge: true));

  @override
  Future<void> remove(String id) => _subs.doc(id).delete();
}

class InviteCodeNotFound implements Exception {
  const InviteCodeNotFound(this.code);
  final String code;
}
