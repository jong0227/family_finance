import 'package:family_finance/domain/finance_models.dart';
import 'package:family_finance/domain/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

PlanItem _plan(String id, {String? accountId, String? cardId, String payment = '자동이체', int amount = 100000}) =>
    PlanItem(
      id: id,
      group: '고정',
      category: '보험',
      name: '항목$id',
      monthlyAmount: amount,
      previousPlan: amount,
      recentActual: null,
      payment: payment,
      accountName: null,
      payDayText: '매월 5일',
      living: null,
      note: null,
      accountId: accountId,
      cardId: cardId,
    );

void main() {
  group('파서는 null·누락·엉뚱한 타입을 견딘다', () {
    test('통장', () {
      final a = parseLedgerAccount('a1', {
        'nickname': '생활비 통장',
        'bank': '가나다은행',
        'last4': 1234,
        'balance': -5000,
        'balanceAsOf': '2026-12-10',
        'order': '3',
        'inUse': 'yes',
        'excluded': true,
      });
      expect(a.nickname, '생활비 통장');
      expect(a.last4, '1234');
      expect(a.balance, -5000);
      expect(a.order, 3);
      expect(a.inUse, isNull, reason: 'bool 이 아니면 확인 전');
      expect(a.excluded, isTrue);
      final empty = parseLedgerAccount('a2', {});
      expect(empty.nickname, '이름 없는 통장');
      expect(empty.balance, isNull);
      expect(empty.deleted, isFalse);
      expect(parseLedgerAccount('a3', {'inUse': false}).inUse, isFalse);
      expect(parseLedgerAccount('a4', {'balance': double.nan}).balance, isNull);
    });

    test('카드·대출·할부', () {
      final c = parseLedgerCard('c1', {'nickname': '가나다카드', 'payDay': 21.0, 'hidden': true, 'usedSoFar': null});
      expect(c.payDay, 21);
      expect(c.hidden, isTrue);
      expect(c.usedSoFar, isNull);
      final l = parseLedgerLoan('l1', {'name': '대출A', 'balance': '70000', 'rate': 3, 'status': 'closed'});
      expect(l.balance, 70000);
      expect(l.rate, 3.0);
      expect(l.active, isFalse);
      expect(parseLedgerLoan('l2', {}).active, isTrue);
      expect(parseLedgerLoan('l2', {}).balance, 0);
      final i = parseInstallment('i1', {'name': '냉장고', 'monthly': 100000, 'months': '12', 'firstMonth': '2026-10'});
      expect(i.months, 12);
      expect(parseInstallment('i2', {}).months, 0);
    });
  });

  group('할부 진행', () {
    const i = Installment(id: 'i', name: '냉장고', cardId: 'c', monthly: 100000, months: 12, firstMonth: '2026-10');
    test('첫 청구 달에 1회, 0..months 로 자른다', () {
      final first = installmentProgress(i, '2026-10')!;
      expect((first.paid, first.remaining, first.remainingAmount), (1, 11, 1100000));
      expect(first.lastMonth, '2027-09');
      final mid = installmentProgress(i, '2026-12')!;
      expect((mid.paid, mid.remaining, mid.remainingAmount), (3, 9, 900000));
      final before = installmentProgress(i, '2026-09')!;
      expect((before.paid, before.remaining), (0, 12));
      final last = installmentProgress(i, '2027-09')!;
      expect((last.paid, last.remaining, last.finished), (12, 0, true));
      final after = installmentProgress(i, '2030-01')!;
      expect((after.paid, after.remaining, after.remainingAmount), (12, 0, 0));
    });

    test('결제일 전이면 이번 달 할부는 아직 안 낸 것', () {
      expect(billedMonth(DateTime(2026, 12, 13), 21), '2026-11');
      expect(billedMonth(DateTime(2026, 12, 21), 21), '2026-12');
      expect(billedMonth(DateTime(2027, 1, 5), 21), '2026-12');
      expect(billedMonth(DateTime(2026, 12, 13), null), '2026-12');
    });

    test('해를 넘어가는 마지막 달', () {
      const j = Installment(id: 'j', name: 'x', monthly: 10, months: 3, firstMonth: '2026-11');
      expect(installmentProgress(j, '2026-12')!.lastMonth, '2027-01');
      expect(installmentProgress(j, '2027-01')!.finished, isTrue);
    });

    test('첫 달·횟수를 못 읽으면 null', () {
      expect(installmentProgress(const Installment(id: 'x', name: 'x', months: 3), '2026-12'), isNull);
      expect(installmentProgress(const Installment(id: 'x', name: 'x', firstMonth: '2026-10'), '2026-12'), isNull);
      expect(
        installmentProgress(const Installment(id: 'x', name: 'x', months: 3, firstMonth: 'abc'), '2026-12'),
        isNull,
      );
    });
  });

  group('대출 갚은 비율', () {
    test('(원금 − 남은 빚) / 원금', () {
      expect(loanPaidRatio(original: 1000, balance: 250), 0.75);
      expect(loanPaidRatio(original: 1000, balance: 0), 1.0);
      expect(loanPaidRatio(original: 1000, balance: 1000), 0.0);
    });
    test('원금을 모르거나 남은 빚이 더 크면 null', () {
      expect(loanPaidRatio(original: null, balance: 10), isNull);
      expect(loanPaidRatio(original: 0, balance: 0), isNull);
      expect(loanPaidRatio(original: 1000, balance: 1200), isNull);
    });
    test('진행 중 대출 합계', () {
      final loans = [
        const LedgerLoan(id: 'a', name: 'a', balance: 300),
        const LedgerLoan(id: 'b', name: 'b', balance: 200, closed: true),
        const LedgerLoan(id: 'c', name: 'c', balance: 50),
      ];
      expect(activeLoanTotal(loans), 350);
    });
  });

  group('정렬', () {
    test('써요 → 확인 전 → 안 써요, 같으면 order(없으면 뒤), 그다음 이름', () {
      const list = [
        LedgerAccount(id: '1', nickname: '다', inUse: false, order: 0),
        LedgerAccount(id: '2', nickname: '나', order: 5),
        LedgerAccount(id: '3', nickname: '가', inUse: true, order: 9),
        LedgerAccount(id: '4', nickname: '라', inUse: true, order: 2),
        LedgerAccount(id: '5', nickname: '마', inUse: true),
        LedgerAccount(id: '6', nickname: '바'),
      ];
      expect(sortAccounts(list).map((a) => a.id), ['4', '3', '5', '2', '6', '1']);
    });
    test('주인 목록은 처음 나온 순서, 빈 값 제외', () {
      const list = [
        LedgerAccount(id: '1', nickname: 'a', owner: '사람B'),
        LedgerAccount(id: '2', nickname: 'b'),
        LedgerAccount(id: '3', nickname: 'c', owner: '사람A'),
        LedgerAccount(id: '4', nickname: 'd', owner: '사람B'),
      ];
      expect(ownersOf(list), ['사람B', '사람A']);
    });
  });

  group('통장별로 빠지는 돈', () {
    const cards = [
      LedgerCard(id: 'c1', nickname: '가나다카드', withdrawalAccountId: 'a1', order: 1),
      LedgerCard(id: 'c2', nickname: '라마바카드', withdrawalAccountId: 'a2'),
      LedgerCard(id: 'c3', nickname: '숨김카드', withdrawalAccountId: 'a1', hidden: true),
      LedgerCard(id: 'c4', nickname: '지운카드', withdrawalAccountId: 'a1', deleted: true),
    ];
    final plan = [
      _plan('1', accountId: 'a1'),
      _plan('2', accountId: 'a1', cardId: 'c1'),
      _plan('3', accountId: 'a1', payment: '카드'),
      _plan('4', accountId: 'a2'),
      _plan('5', accountId: 'a1', amount: 0),
    ];
    final loans = [
      const LedgerLoan(id: 'l1', name: '대출A', accountId: 'a1'),
      const LedgerLoan(id: 'l2', name: '갚은 대출', accountId: 'a1', closed: true),
      const LedgerLoan(id: 'l3', name: '대출B', accountId: 'a2'),
    ];
    const installments = [
      Installment(id: 'i1', name: '냉장고', cardId: 'c1', monthly: 1, months: 3),
      Installment(id: 'i2', name: '다른 카드 할부', cardId: 'c2', monthly: 1, months: 3),
      Installment(id: 'i3', name: '숨김 카드 할부', cardId: 'c3', monthly: 1, months: 3),
      Installment(id: 'i4', name: '지움', cardId: 'c1', monthly: 1, months: 3, deleted: true),
    ];

    test('카드·이체·대출·할부를 통장 id 로 묶는다', () {
      final o = outflowsOfAccount('a1', cards: cards, planItems: plan, loans: loans, installments: installments);
      expect(o.cards.map((c) => c.id), ['c1']);
      expect(o.planItems.map((i) => i.id), ['1'], reason: '카드 항목·금액 0 은 이체가 아니다');
      expect(o.loans.map((l) => l.id), ['l1']);
      expect(o.installments.map((e) => e.installment.id), ['i1']);
      expect(o.installments.single.card.nickname, '가나다카드');
      expect(o.isEmpty, isFalse);
    });

    test('아무것도 없으면 비어 있다', () {
      expect(
        outflowsOfAccount('zzz', cards: cards, planItems: plan, loans: loans, installments: installments).isEmpty,
        isTrue,
      );
    });
  });

  test('월 번호·날짜 도우미', () {
    expect(monthIndexOf('2026-12'), 2026 * 12 + 11);
    expect(monthIndexOf('2026-13'), isNull);
    expect(monthIndexOf(null), isNull);
    expect(mdLabel('2026-12-09'), '12/9');
    expect(mdLabel('x'), isNull);
    expect(ymOfDate(DateTime(2026, 3, 5)), '2026-03');
  });
}
