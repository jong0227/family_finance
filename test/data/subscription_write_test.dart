import 'package:family_finance/data/shared/subscription_writer.dart';
import 'package:family_finance/domain/subscription_edit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ninedogs_core/ninedogs_core.dart';

class _MemDocs implements SubscriptionDocs {
  final docs = <String, Map<String, Object?>>{};
  Map<String, Object?>? contract;
  final log = <String>[];
  @override
  Future<List<Map<String, Object?>>> readAll() async => docs.values.toList();
  @override
  Future<Map<String, Object?>?> readContract() async => contract;
  @override
  Future<void> merge(String id, Map<String, Object?> data) async {
    log.add('merge:$id');
    docs[id] = {...?docs[id], ...data};
  }

  @override
  Future<void> remove(String id) async {
    log.add('remove:$id');
    docs.remove(id);
  }
}

Subscription _sub({String id = 's1', String? owner}) => newSubscription(
  id: id,
  name: 'OTT-A',
  wonAmount: 13500,
  cycle: BillingCycle.monthly,
  startedAt: DateTime(2026, 1, 10),
  owner: owner,
);

void main() {
  final codecKeys = _sub().toJson().keys.toSet();

  test('쓰기 payload 키는 core 코덱 키의 부분집합이고 cv 가 있다', () {
    final edited = editSubscription(
      _sub(),
      price: const Money(15000),
      owner: 'a',
      memo: '메모',
      paymentMethod: '가나다카드',
      nextBilling: DateTime(2027, 1, 5),
      today: DateTime(2026, 11, 22),
    );
    final payload = subscriptionWritePayload(edited);
    expect(codecKeys.containsAll(payload.keys), isTrue);
    expect(payload['cv'], kContractVersion);
    expect(payload['owner'], 'a');
    expect(Subscription.fromJson(payload).currentPrice, const Money(15000));
  });

  test('owner 는 a/b/null 만', () {
    for (final o in [null, 'a', 'b']) {
      expect(subscriptionWritePayload(_sub(owner: o))['owner'], o);
    }
    expect(
      () => newSubscription(
        id: 'x',
        name: 'n',
        wonAmount: 1,
        cycle: BillingCycle.monthly,
        startedAt: DateTime(2026),
        owner: 'c',
      ),
      throwsArgumentError,
    );
    expect(() => editSubscription(_sub(), owner: 'c'), throwsArgumentError);
  });

  test('가격 인상은 이력을 늘리고 정정은 마지막 칸을 바꾼다', () {
    final up = editSubscription(_sub(), price: const Money(20000), today: DateTime(2026, 6, 1));
    expect(up.priceHistory.length, 2);
    expect(up.priceAt(DateTime(2026, 3, 1)), const Money(13500));
    expect(up.priceAt(DateTime(2026, 7, 1)), const Money(20000));
    final fix = editSubscription(_sub(), price: const Money(12000), priceCorrection: true);
    expect(fix.priceHistory.length, 1);
    expect(fix.currentPrice, const Money(12000));
  });

  test('주기를 바꿔도 과거 칸은 옛 주기를 유지한다', () {
    final s = editSubscription(_sub(), cycle: BillingCycle.yearly, today: DateTime(2026, 6, 1));
    expect(s.cycleAt(DateTime(2026, 3, 1)), BillingCycle.monthly);
    expect(s.cycle, BillingCycle.yearly);
  });

  test('다음 결제일 지정 → nextBillingDate 가 그 날', () {
    final s = editSubscription(_sub(), nextBilling: DateTime(2999, 5, 20));
    expect(s.nextBillingDate(DateTime(2999, 5, 1)), DateTime(2999, 5, 20));
  });

  test('저장: 그 문서 하나만 merge 로 쓴다 (다른 구독·모르는 필드 유지)', () async {
    final docs = _MemDocs();
    docs.docs['other'] = {'cv': 1, 'id': 'other', 'x': 1};
    docs.docs['s1'] = {..._sub().toJson(), 'foreignField': 'keep'};
    final w = SubscriptionWriter(docs);
    await w.save(editSubscription(_sub(), memo: '고침'));
    expect(docs.log, ['merge:s1']);
    expect(docs.docs['s1']!['foreignField'], 'keep');
    expect(docs.docs['s1']!['memo'], '고침');
    expect(docs.docs['other'], {'cv': 1, 'id': 'other', 'x': 1});
  });

  test('삭제: 지정한 문서만', () async {
    final docs = _MemDocs()
      ..docs['s1'] = _sub().toJson()
      ..docs['s2'] = _sub(id: 's2').toJson();
    await SubscriptionWriter(docs).delete('s1');
    expect(docs.docs.keys, ['s2']);
    expect(docs.log, ['remove:s1']);
  });

  test('서버 문서 cv 나 meta/contract 가 더 높으면 쓰기·삭제 거부', () async {
    final docs = _MemDocs()..docs['s9'] = {..._sub(id: 's9').toJson(), 'cv': kContractVersion + 1};
    final w = SubscriptionWriter(docs);
    await expectLater(w.save(_sub()), throwsA(isA<ContractTooNewException>()));
    await expectLater(w.delete('s9'), throwsA(isA<ContractTooNewException>()));
    expect(docs.log, isEmpty);

    final docs2 = _MemDocs()..contract = {'version': kContractVersion + 1};
    await expectLater(SubscriptionWriter(docs2).save(_sub()), throwsA(isA<ContractTooNewException>()));
    expect(docs2.log, isEmpty);
  });

  test('maxContractVersion: cv 없는 옛 문서는 1', () {
    expect(maxContractVersion(subscriptionDocs: [{}], contractDoc: null), 1);
    expect(maxContractVersion(subscriptionDocs: const [], contractDoc: {'version': 3}), 3);
  });

  test('새 구독 id 는 UUID v4 모양이고 겹치지 않는다', () {
    final ids = {for (var i = 0; i < 30; i++) newSubscriptionId()};
    expect(ids.length, 30);
    expect(ids.first, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
  });
}
