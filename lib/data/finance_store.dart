import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/cash_check.dart';
import '../domain/assets.dart';
import '../domain/finance_models.dart';
import '../domain/ledger.dart';
import '../domain/payday_forecast.dart';
import '../domain/plan_edit.dart';

/// 가계 전용 문서(월 집계·계획·거래·통장)를 읽는다. 쓰기는 M1 가져오기에서.
class FinanceStore implements PlanWriter {
  FinanceStore({FirebaseFirestore? firestore}) : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _root(String hid) => _db.doc('households/$hid');

  Stream<List<MonthAgg>> watchMonths(String hid) => _root(hid)
      .collection('months')
      .snapshots()
      .map((s) => s.docs.map((d) => MonthAgg.fromJson(d.data())).toList()..sort((a, b) => a.month.compareTo(b.month)));

  /// 가장 최근 계획 버전(+ 통장 이름).
  Stream<Plan?> watchPlan(String hid) async* {
    final accounts = await _root(hid).collection('accounts').get();
    final names = {for (final d in accounts.docs) d.id: d.data()['nickname'] as String? ?? ''};
    yield* _root(hid).collection('planVersions').snapshots().map((s) {
      if (s.docs.isEmpty) return null;
      final latest = s.docs.reduce((a, b) => a.id.compareTo(b.id) >= 0 ? a : b);
      return Plan.fromJson(latest.data(), names);
    });
  }

  /// 생활비 묶음 하나의 거래 전부(1년치, 일회성 제외는 화면에서). 세부 화면용.
  Stream<List<Tx>> watchLiving(String hid, String group) => _root(hid)
      .collection('transactions')
      .where('cls.living', isEqualTo: group)
      .snapshots()
      .map(
        (s) => s.docs.map((d) => Tx.fromJson(d.id, d.data())).toList()..sort((a, b) => b.sortKey.compareTo(a.sortKey)),
      );

  Stream<List<Tx>> watchTransactions(String hid, String month) => _root(hid)
      .collection('transactions')
      .where('month', isEqualTo: month)
      .snapshots()
      .map(
        (s) => s.docs.map((d) => Tx.fromJson(d.id, d.data())).toList()..sort((a, b) => b.sortKey.compareTo(a.sortKey)),
      );

  /// 통장 목록(지움 표시 제외). 계획 항목의 출금 통장 선택지.
  Stream<List<AccountRef>> watchAccounts(String hid) => _root(hid)
      .collection('accounts')
      .snapshots()
      .map(
        (s) => [
          for (final d in s.docs)
            if (d.data()['deleted'] != true) AccountRef(d.id, d.data()['nickname'] as String? ?? d.id),
        ],
      );

  /// 가장 최근 계획 문서 `planVersions/{id}` 를 트랜잭션으로 고친다. `groups`(+`updatedAt`·`updatedBy`)만 쓴다.
  /// 읽은 뒤 배우자가 같은 문서를 바꾸면 트랜잭션이 다시 읽고 [transform] 을 다시 적용한다.
  @override
  Future<void> editPlan(String hid, PlanTransform transform, {String? by}) async {
    final col = _root(hid).collection('planVersions');
    final all = await col.get();
    if (all.docs.isEmpty) throw const PlanEditError('계획 문서가 아직 없어요');
    final ref = col.doc(all.docs.map((d) => d.id).reduce((a, b) => a.compareTo(b) >= 0 ? a : b));
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final next = transform(snap.data()!.cast<String, Object?>());
      tx.update(ref, {'groups': next['groups'], 'updatedAt': FieldValue.serverTimestamp(), 'updatedBy': ?by});
    });
  }
}

/// 결제일 현금 점검 입력(S1): `households/{hid}/cashCheck/{YYYY-MM}` —
/// `balances:{accountId:int}`(직접 입력한 잔액), `excluded:{accountId:true}`(쓸 수 없는 돈), `updatedAt`, `updatedBy`.
/// 통장 단위 필드만 병합해 쓴다(부부가 다른 통장을 동시에 고쳐도 서로 안 덮는다).
extension CashCheckStore on FinanceStore {
  Stream<CashCheckInput> watchCashCheck(String hid, String month) =>
      _db.doc('households/$hid/cashCheck/$month').snapshots().map((s) {
        final d = s.data() ?? const <String, dynamic>{};
        final b = d['balances'] as Map? ?? const {};
        final x = d['excluded'] as Map? ?? const {};
        return CashCheckInput(
          balances: {
            for (final e in b.entries)
              if (e.value is num) e.key as String: (e.value as num).toInt(),
          },
          excluded: {
            for (final e in x.entries)
              if (e.value == true) e.key as String,
          },
        );
      });

  /// [balance] null 이면 입력을 지운다.
  Future<void> setCashBalance(String hid, String month, String accountId, int? balance, {String? by}) =>
      _db.doc('households/$hid/cashCheck/$month').set({
        'balances': {accountId: balance ?? FieldValue.delete()},
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': ?by,
      }, SetOptions(merge: true));

  Future<void> setCashExcluded(String hid, String month, String accountId, bool excluded, {String? by}) =>
      _db.doc('households/$hid/cashCheck/$month').set({
        'excluded': {accountId: excluded ? true : FieldValue.delete()},
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': ?by,
      }, SetOptions(merge: true));
}

/// 거래 메모·태그(S9): `note`·`userTags`·`noteBy`·`noteAt` 만 `update()` — `src`·`cls` 는 건드리지 않는다.
extension TxNoteStore on FinanceStore {
  Future<void> setTxNote(String hid, String txKey, Map<String, Object?> payload) =>
      _db.doc('households/$hid/transactions/$txKey').update({...payload, 'noteAt': FieldValue.serverTimestamp()});
}

/// 카드 목록(지움 표시 제외) — 현금 점검에서 카드 결제일·출금 통장을 읽는다.
extension CardsStore on FinanceStore {
  Stream<List<CardRef>> watchCards(String hid) => _db
      .collection('households/$hid/cards')
      .snapshots()
      .map(
        (s) => [
          for (final d in s.docs)
            if (d.data()['deleted'] != true)
              CardRef(
                id: d.id,
                nickname: d.data()['nickname'] as String? ?? '',
                payDay: (d.data()['payDay'] as num?)?.toInt(),
                withdrawalAccountId: d.data()['withdrawalAccountId'] as String?,
              ),
        ],
      );
}

/// 월급날 예상·자산 스냅샷(PC 스크립트가 쓰고 앱은 읽기 + 확정 금액 한 가지만 쓴다).
/// `payday/{YYYY-MM}`·`assets/{YYYY-MM-DD}` — ARCHITECTURE 5.3.
extension PaydayAssetsStore on FinanceStore {
  /// id 가 가장 큰(가장 최근) 월급날 문서. 없거나 못 읽으면 null.
  Stream<PaydayDoc?> watchPayday(String hid) => _db
      .collection('households/$hid/payday')
      .orderBy(FieldPath.documentId, descending: true)
      .limit(1)
      .snapshots()
      .map((s) => s.docs.isEmpty ? null : parsePaydayDoc(s.docs.first.id, s.docs.first.data()));

  /// 최근 스냅샷 최대 13개, 오래된 것부터.
  Stream<List<AssetSnapshot>> watchAssets(String hid) => _db
      .collection('households/$hid/assets')
      .orderBy(FieldPath.documentId, descending: true)
      .limit(13)
      .snapshots()
      .map((s) => [for (final d in s.docs.reversed) parseAssetSnapshot(d.id, d.data())]);

  /// 한 줄의 실제 금액을 확정한다. `confirmed.<id>`·`confirmedBy.<id>`·`confirmedAt.<id>` 필드만 `update()` 한다.
  /// [amount] null 이면 세 필드를 지워 추정으로 되돌린다. 줄 id 에 점이 있어도 안전하게 FieldPath 를 쓴다.
  Future<void> confirmPaydayLine(String hid, String month, String lineId, int? amount, {String? by}) =>
      _db.doc('households/$hid/payday/$month').update({
        FieldPath(['confirmed', lineId]): amount ?? FieldValue.delete(),
        FieldPath(['confirmedBy', lineId]): amount == null || by == null ? FieldValue.delete() : by,
        FieldPath(['confirmedAt', lineId]): amount == null ? FieldValue.delete() : FieldValue.serverTimestamp(),
      });
}

/// 통장·카드·대출·할부 장부(PC 스크립트가 쓰고 앱은 읽기 + `inUse` 한 필드만 쓴다). 지움 표시(deleted)는 걸러 낸다.
/// 카드는 숨김(hidden)까지 모두 돌려주고 화면 쪽에서 가린다 — 현금 점검의 [watchCards] 와 별개 스트림.
extension LedgerStore on FinanceStore {
  Stream<List<LedgerAccount>> watchLedgerAccounts(String hid) => _db
      .collection('households/$hid/accounts')
      .snapshots()
      .map(
        (s) => [
          for (final d in s.docs)
            if (d.data()['deleted'] != true) parseLedgerAccount(d.id, d.data()),
        ],
      );

  Stream<List<LedgerCard>> watchLedgerCards(String hid) => _db
      .collection('households/$hid/cards')
      .snapshots()
      .map(
        (s) => [
          for (final d in s.docs)
            if (d.data()['deleted'] != true) parseLedgerCard(d.id, d.data()),
        ],
      );

  Stream<List<LedgerLoan>> watchLedgerLoans(String hid) => _db
      .collection('households/$hid/loans')
      .snapshots()
      .map(
        (s) => [
          for (final d in s.docs)
            if (d.data()['deleted'] != true) parseLedgerLoan(d.id, d.data()),
        ],
      );

  Stream<List<Installment>> watchInstallments(String hid) => _db
      .collection('households/$hid/installments')
      .snapshots()
      .map(
        (s) => [
          for (final d in s.docs)
            if (d.data()['deleted'] != true) parseInstallment(d.id, d.data()),
        ],
      );

  /// 통장·카드의 `inUse` 한 필드만 `update()` 한다(true / false / null = 확인 전으로 되돌리기).
  Future<void> setAccountInUse(String hid, String accountId, bool? inUse) =>
      _db.doc('households/$hid/accounts/$accountId').update({'inUse': inUse});

  Future<void> setCardInUse(String hid, String cardId, bool? inUse) =>
      _db.doc('households/$hid/cards/$cardId').update({'inUse': inUse});
}
