/// 통장·카드·대출·할부 장부(읽기 모델 + 계산). Flutter·Firebase 를 모른다.
/// 문서 모양은 `households/{hid}/accounts·cards·loans·installments` (ARCHITECTURE 5.3). PC 스크립트가 쓰므로
/// 어느 필드든 null·누락·엉뚱한 타입일 수 있다 — 못 읽으면 null 로 두고 화면이 "모름"으로 보여 준다.
/// 앱이 쓰는 필드는 통장·카드의 `inUse` 하나뿐이다.
library;

import 'cash_check.dart' show isCardItem;
import 'finance_models.dart';

int? _int(Object? v) {
  if (v is num) return v.isFinite ? v.toInt() : null;
  if (v is String) return int.tryParse(v.trim());
  return null;
}

double? _double(Object? v) {
  if (v is num) return v.isFinite ? v.toDouble() : null;
  if (v is String) return double.tryParse(v.trim());
  return null;
}

String? _str(Object? v) {
  if (v is! String) return null;
  final t = v.trim();
  return t.isEmpty ? null : t;
}

bool? _bool(Object? v) => v is bool ? v : null;

/// `YYYY-MM` (또는 `YYYY-MM-DD` 앞부분) → 월 번호(연×12+월−1). 못 읽으면 null.
int? monthIndexOf(String? ym) {
  if (ym == null) return null;
  final m = RegExp(r'^(\d{4})-(\d{1,2})').firstMatch(ym);
  if (m == null) return null;
  final y = int.parse(m.group(1)!), mo = int.parse(m.group(2)!);
  if (mo < 1 || mo > 12) return null;
  return y * 12 + mo - 1;
}

String ymOfIndex(int index) => '${index ~/ 12}-${(index % 12 + 1).toString().padLeft(2, '0')}';

/// `2026-12-13` → `12/13`. 못 읽으면 null.
String? mdLabel(String? ymd) {
  final m = RegExp(r'^\d{4}-(\d{1,2})-(\d{1,2})').firstMatch(ymd ?? '');
  return m == null ? null : '${int.parse(m.group(1)!)}/${int.parse(m.group(2)!)}';
}

/// 통장 `accounts/{id}`.
class LedgerAccount {
  const LedgerAccount({
    required this.id,
    required this.nickname,
    this.bank,
    this.product,
    this.last4,
    this.owner,
    this.kind,
    this.purpose,
    this.balance,
    this.balanceAsOf,
    this.lastTx,
    this.order,
    this.excluded = false,
    this.deleted = false,
    this.inUse,
  });

  final String id, nickname;
  final String? bank, product, last4, owner, kind, purpose;

  /// 음수일 수 있다(마이너스 통장). null = 잔액 모름.
  final int? balance;
  final String? balanceAsOf, lastTx;
  final int? order;

  /// 내 돈이 아니라 합계에서 빼는 통장.
  final bool excluded, deleted;

  /// true = 써요, false = 안 써요, null = 아직 확인 안 함.
  final bool? inUse;
}

LedgerAccount parseLedgerAccount(String id, Map<String, Object?> d) {
  final last4 = _str(d['last4']) ?? (d['last4'] is num ? (d['last4'] as num).toInt().toString() : null);
  return LedgerAccount(
    id: id,
    nickname: _str(d['nickname']) ?? _str(d['product']) ?? _str(d['bank']) ?? '이름 없는 통장',
    bank: _str(d['bank']),
    product: _str(d['product']),
    last4: last4,
    owner: _str(d['owner']),
    kind: _str(d['kind']),
    purpose: _str(d['purpose']),
    balance: _int(d['balance']),
    balanceAsOf: _str(d['balanceAsOf']),
    lastTx: _str(d['lastTx']),
    order: _int(d['order']),
    excluded: d['excluded'] == true,
    deleted: d['deleted'] == true,
    inUse: _bool(d['inUse']),
  );
}

/// 카드 `cards/{id}`. [hidden] 은 내부 묶음용이라 장부 화면에는 안 보인다.
class LedgerCard {
  const LedgerCard({
    required this.id,
    required this.nickname,
    this.issuer,
    this.owner,
    this.payDay,
    this.withdrawalAccountId,
    this.usedSoFar,
    this.usedAsOf,
    this.note,
    this.order,
    this.hidden = false,
    this.deleted = false,
    this.inUse,
  });

  final String id, nickname;
  final String? issuer, owner, withdrawalAccountId, usedAsOf, note;
  final int? payDay, usedSoFar, order;
  final bool hidden, deleted;
  final bool? inUse;
}

LedgerCard parseLedgerCard(String id, Map<String, Object?> d) => LedgerCard(
  id: id,
  nickname: _str(d['nickname']) ?? _str(d['issuer']) ?? '이름 없는 카드',
  issuer: _str(d['issuer']),
  owner: _str(d['owner']),
  payDay: _int(d['payDay']),
  withdrawalAccountId: _str(d['withdrawalAccountId']),
  usedSoFar: _int(d['usedSoFar']),
  usedAsOf: _str(d['usedAsOf']),
  note: _str(d['note']),
  order: _int(d['order']),
  hidden: d['hidden'] == true,
  deleted: d['deleted'] == true,
  inUse: _bool(d['inUse']),
);

/// 대출 `loans/{id}`. [balance] 는 남은 빚(양수).
class LedgerLoan {
  const LedgerLoan({
    required this.id,
    required this.name,
    this.lender,
    this.original,
    this.balance = 0,
    this.rate,
    this.monthly,
    this.payDay,
    this.method,
    this.accountId,
    this.startDate,
    this.endMonth,
    this.balanceAsOf,
    this.note,
    this.closed = false,
    this.closedDate,
    this.order,
    this.deleted = false,
  });

  final String id, name;
  final String? lender, method, accountId, startDate, endMonth, balanceAsOf, note, closedDate;
  final int? original, monthly, payDay, order;
  final int balance;

  /// 연 금리(%).
  final double? rate;
  final bool closed, deleted;

  bool get active => !closed;
}

LedgerLoan parseLedgerLoan(String id, Map<String, Object?> d) => LedgerLoan(
  id: id,
  name: _str(d['name']) ?? '이름 없는 대출',
  lender: _str(d['lender']),
  original: _int(d['original']),
  balance: _int(d['balance']) ?? 0,
  rate: _double(d['rate']),
  monthly: _int(d['monthly']),
  payDay: _int(d['payDay']),
  method: _str(d['method']),
  accountId: _str(d['accountId']),
  startDate: _str(d['startDate']),
  endMonth: _str(d['endMonth']),
  balanceAsOf: _str(d['balanceAsOf']),
  note: _str(d['note']),
  closed: d['status'] == 'closed',
  closedDate: _str(d['closedDate']),
  order: _int(d['order']),
  deleted: d['deleted'] == true,
);

/// 할부 `installments/{id}`. [firstMonth] 는 첫 청구 달(`YYYY-MM`).
class Installment {
  const Installment({
    required this.id,
    required this.name,
    this.cardId,
    this.monthly = 0,
    this.months = 0,
    this.firstMonth,
    this.note,
    this.deleted = false,
  });

  final String id, name;
  final String? cardId, firstMonth, note;
  final int monthly, months;
  final bool deleted;
}

Installment parseInstallment(String id, Map<String, Object?> d) => Installment(
  id: id,
  name: _str(d['name']) ?? '이름 없는 할부',
  cardId: _str(d['cardId']),
  monthly: _int(d['monthly']) ?? 0,
  months: _int(d['months']) ?? 0,
  firstMonth: _str(d['firstMonth']),
  note: _str(d['note']),
  deleted: d['deleted'] == true,
);

/// 오늘까지 청구가 끝난 달(`YYYY-MM`): 결제일 전이면 지난달, 결제일부터는 이번 달. 결제일을 모르면 이번 달.
String billedMonth(DateTime today, int? payDay) {
  final index = today.year * 12 + today.month - 1;
  return ymOfIndex(payDay != null && today.day < payDay ? index - 1 : index);
}

/// 할부 진행 상황. 기준 달의 청구분까지 낸 것으로 센다(첫 청구 달에 1회).
class InstallmentProgress {
  const InstallmentProgress({
    required this.paid,
    required this.remaining,
    required this.remainingAmount,
    required this.lastMonth,
    required this.months,
  });

  /// 낸 횟수(0..months), 남은 횟수, 남은 금액(원), 마지막 청구 달 `YYYY-MM`, 전체 횟수.
  final int paid, remaining, remainingAmount, months;
  final String lastMonth;

  bool get finished => remaining == 0;
}

/// [month](`YYYY-MM`) 기준 진행. 첫 청구 달·횟수를 못 읽으면 null.
InstallmentProgress? installmentProgress(Installment i, String month) {
  final first = monthIndexOf(i.firstMonth), now = monthIndexOf(month);
  if (first == null || now == null || i.months <= 0) return null;
  final paid = (now - first + 1).clamp(0, i.months);
  final remaining = i.months - paid;
  return InstallmentProgress(
    paid: paid,
    remaining: remaining,
    remainingAmount: remaining * i.monthly,
    lastMonth: ymOfIndex(first + i.months - 1),
    months: i.months,
  );
}

/// 갚은 비율 0..1 = (원금 − 남은 빚) / 원금. 원금을 모르거나 0 이하, 남은 빚이 원금보다 크면 null.
double? loanPaidRatio({required int? original, required int balance}) {
  if (original == null || original <= 0 || balance > original) return null;
  return ((original - balance) / original).clamp(0.0, 1.0);
}

int activeLoanTotal(Iterable<LedgerLoan> loans) => loans.where((l) => l.active).fold(0, (a, l) => a + l.balance);

int _inUseRank(bool? v) => v == true ? 0 : (v == null ? 1 : 2);

int _byOrder(int? a, int? b, String an, String bn) {
  if (a != null && b != null && a != b) return a.compareTo(b);
  if (a != null && b == null) return -1;
  if (a == null && b != null) return 1;
  return an.compareTo(bn);
}

/// 통장 순서: 써요 → 아직 확인 안 함 → 안 써요, 같으면 `order`(없으면 뒤), 그다음 이름.
List<LedgerAccount> sortAccounts(Iterable<LedgerAccount> list) => list.toList()
  ..sort((a, b) {
    final r = _inUseRank(a.inUse).compareTo(_inUseRank(b.inUse));
    return r != 0 ? r : _byOrder(a.order, b.order, a.nickname, b.nickname);
  });

/// 카드 순서(통장과 같은 규칙).
List<LedgerCard> sortCards(Iterable<LedgerCard> list) => list.toList()
  ..sort((a, b) {
    final r = _inUseRank(a.inUse).compareTo(_inUseRank(b.inUse));
    return r != 0 ? r : _byOrder(a.order, b.order, a.nickname, b.nickname);
  });

List<LedgerLoan> sortLoans(Iterable<LedgerLoan> list) =>
    list.toList()..sort((a, b) => _byOrder(a.order, b.order, a.name, b.name));

/// 통장 주인 이름들(처음 나온 순서, 빈 값 제외).
List<String> ownersOf(Iterable<LedgerAccount> accounts) {
  final out = <String>[];
  for (final a in accounts) {
    final o = a.owner;
    if (o != null && !out.contains(o)) out.add(o);
  }
  return out;
}

typedef CardInstallment = ({Installment installment, LedgerCard card});

/// 한 통장에서 빠지는 돈 묶음.
class AccountOutflows {
  const AccountOutflows({
    this.cards = const [],
    this.planItems = const [],
    this.loans = const [],
    this.installments = const [],
  });

  /// 이 통장에서 결제되는 카드, 계획의 자동이체·이체 항목(카드 아님), 이 통장에서 갚는 진행 중 대출,
  /// 그 카드들에 걸린 할부.
  final List<LedgerCard> cards;
  final List<PlanItem> planItems;
  final List<LedgerLoan> loans;
  final List<CardInstallment> installments;

  bool get isEmpty => cards.isEmpty && planItems.isEmpty && loans.isEmpty && installments.isEmpty;
}

/// [accountId] 통장에서 빠지는 돈. [cards] 는 장부에 보이는 카드(숨김·지움 제외)를 넘긴다.
AccountOutflows outflowsOfAccount(
  String accountId, {
  required Iterable<LedgerCard> cards,
  Iterable<PlanItem> planItems = const [],
  Iterable<LedgerLoan> loans = const [],
  Iterable<Installment> installments = const [],
}) {
  final mine = sortCards(cards.where((c) => c.withdrawalAccountId == accountId && !c.deleted && !c.hidden));
  final byId = {for (final c in mine) c.id: c};
  return AccountOutflows(
    cards: mine,
    planItems: [
      for (final i in planItems)
        if (i.accountId == accountId && !isCardItem(i) && i.monthlyAmount > 0) i,
    ],
    loans: sortLoans(loans.where((l) => l.accountId == accountId && l.active && !l.deleted)),
    installments: [
      for (final i in installments)
        if (!i.deleted && byId[i.cardId] != null) (installment: i, card: byId[i.cardId]!),
    ],
  );
}

/// 카드 한 장에 걸린 할부.
List<Installment> installmentsOfCard(String cardId, Iterable<Installment> all) => [
  for (final i in all)
    if (!i.deleted && i.cardId == cardId) i,
];

/// 날짜 → `YYYY-MM`.
String ymOfDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';
