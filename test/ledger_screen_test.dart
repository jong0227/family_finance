import 'package:family_finance/app/session.dart';
import 'package:family_finance/core/design/theme.dart';
import 'package:family_finance/domain/finance_models.dart';
import 'package:family_finance/domain/ledger.dart';
import 'package:family_finance/features/ledger/ledger_accounts.dart';
import 'package:family_finance/features/ledger/ledger_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

/// inUse 쓰기 호출만 기록하는 가짜 동작.
class FakeLedgerActions implements LedgerActions {
  final calls = <(String kind, String id, bool? value)>[];
  bool fail = false;

  @override
  Future<void> setAccountInUse(String accountId, bool? inUse) async {
    calls.add(('account', accountId, inUse));
    if (fail) throw StateError('x');
  }

  @override
  Future<void> setCardInUse(String cardId, bool? inUse) async {
    calls.add(('card', cardId, inUse));
    if (fail) throw StateError('x');
  }
}

const _accounts = [
  LedgerAccount(
    id: 'a1',
    nickname: '생활비 통장',
    bank: '가나다은행',
    last4: '1234',
    owner: '사람A',
    kind: 'checking',
    purpose: '생활비',
    balance: 1234567,
    balanceAsOf: '2026-12-10',
    lastTx: '2026-12-09',
    order: 1,
    inUse: true,
  ),
  LedgerAccount(
    id: 'a2',
    nickname: '비상금 통장',
    bank: '라마바은행',
    last4: '5678',
    owner: '사람B',
    lastTx: '2026-11-02',
    order: 2,
  ),
  LedgerAccount(id: 'a3', nickname: '옛 통장', owner: '사람A', balance: -5000, inUse: false, order: 3),
  LedgerAccount(id: 'a4', nickname: '내 돈 아닌 통장', owner: '사람B', balance: 100, excluded: true, order: 4),
];

const _cards = [
  LedgerCard(
    id: 'c1',
    nickname: '가나다카드',
    issuer: '가나다카드사',
    owner: '사람A',
    payDay: 21,
    withdrawalAccountId: 'a1',
    usedSoFar: 450000,
    usedAsOf: '2026-12-12',
    note: '메모 한 줄',
    order: 1,
    inUse: true,
  ),
  LedgerCard(id: 'c2', nickname: '라마바카드', payDay: 10, withdrawalAccountId: 'a2', order: 2),
  LedgerCard(id: 'c3', nickname: '숨김카드', withdrawalAccountId: 'a1', hidden: true, inUse: true),
  LedgerCard(id: 'c4', nickname: '안 쓰는 카드', inUse: false),
];

const _loans = [
  LedgerLoan(
    id: 'l1',
    name: '대출A',
    lender: '가나다은행',
    original: 100000000,
    balance: 60000000,
    rate: 4.25,
    monthly: 500000,
    payDay: 25,
    endMonth: '2031-05',
    balanceAsOf: '2026-12-01',
    note: '변동금리',
    accountId: 'a1',
    order: 1,
  ),
  LedgerLoan(id: 'l2', name: '대출B', balance: 3000000, order: 2),
  LedgerLoan(id: 'l3', name: '갚은 대출', original: 5000000, closed: true, closedDate: '2026-05-01'),
];

const _installments = [
  Installment(id: 'i1', name: '냉장고', cardId: 'c1', monthly: 100000, months: 12, firstMonth: '2026-10'),
  Installment(id: 'i2', name: '끝난 할부', cardId: 'c1', monthly: 50000, months: 3, firstMonth: '2026-01'),
];

PlanItem _planItem() => const PlanItem(
  id: 'p1',
  group: '고정',
  category: '보험',
  name: '보험료',
  monthlyAmount: 300000,
  previousPlan: 300000,
  recentActual: null,
  payment: '자동이체',
  accountName: '생활비 통장',
  payDayText: '매월 5일',
  living: null,
  note: null,
  accountId: 'a1',
);

List<Override> _overrides(FakeLedgerActions fake) => [
  ledgerAccountsProvider.overrideWith((ref) => Stream.value(_accounts)),
  ledgerAllCardsProvider.overrideWith((ref) => Stream.value(_cards)),
  ledgerLoansProvider.overrideWith((ref) => Stream.value(_loans)),
  installmentsProvider.overrideWith((ref) => Stream.value(_installments)),
  planProvider.overrideWith((ref) => Stream.value(Plan([_planItem()]))),
  ledgerTodayProvider.overrideWithValue(DateTime(2026, 12, 13)),
  ledgerActionsProvider.overrideWithValue(fake),
];

Future<void> _pump(
  WidgetTester tester,
  Widget home,
  FakeLedgerActions fake, {
  Brightness brightness = Brightness.light,
  double scale = 1.0,
}) async {
  tester.view.physicalSize = const Size(360, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(fake),
      child: MaterialApp(
        theme: buildTheme(brightness),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(body: home),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  for (final b in Brightness.values) {
    for (final scale in [1.0, 1.3]) {
      group('폭 360 · $b · 글자 $scale배', () {
        testWidgets('통장 탭', (tester) async {
          await _pump(tester, const LedgerScreen(), FakeLedgerActions(), brightness: b, scale: scale);
          expect(tester.takeException(), isNull);
          expect(find.text('쓰는 통장을 체크해 주세요 · 2개 남음'), findsOneWidget);
          expect(find.text('생활비 통장'), findsOneWidget);
          expect(find.textContaining('사람A · 가나다은행 · ····1234 · 생활비'), findsOneWidget);
          expect(find.text('마지막 거래 12/9'), findsOneWidget);
          expect(find.text('잔액 모름'), findsOneWidget, reason: '잔액 없는 통장');
          expect(find.text('안 쓰는 통장 1개'), findsOneWidget);
          expect(find.text('옛 통장'), findsNothing, reason: '안 쓰는 통장은 접혀 있다');
          await tester.tap(find.text('안 쓰는 통장 1개'));
          await tester.pump();
          expect(find.text('옛 통장'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('카드 탭', (tester) async {
          await _pump(tester, const LedgerScreen(), FakeLedgerActions(), brightness: b, scale: scale);
          await tester.tap(find.text('카드'));
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.text('가나다카드'), findsOneWidget);
          expect(find.textContaining('→ 생활비 통장'), findsOneWidget);
          expect(find.textContaining('냉장고 2/12회'), findsOneWidget);
          expect(find.textContaining('끝난 할부'), findsNothing);
          expect(find.text('숨김카드'), findsNothing, reason: '숨김 카드는 장부에 안 보인다');
          expect(find.text('쓰는 카드를 체크해 주세요 · 1개 남음'), findsOneWidget);
        });

        testWidgets('대출 탭', (tester) async {
          await _pump(tester, const LedgerScreen(), FakeLedgerActions(), brightness: b, scale: scale);
          await tester.tap(find.text('대출'));
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.text('갚고 있는 대출 2건'), findsOneWidget);
          expect(find.text('대출A'), findsOneWidget);
          expect(find.textContaining('40% 갚았어요'), findsOneWidget);
          expect(find.textContaining('금리 4.25%'), findsOneWidget);
          expect(find.text('갚은 대출 1건'), findsOneWidget);
          expect(find.textContaining('2/12회 · 2027-09 끝'), findsOneWidget);
          expect(find.text('냉장고'), findsOneWidget);
          expect(find.text('끝난 할부'), findsNothing);
        });

        testWidgets('통장 상세', (tester) async {
          await _pump(
            tester,
            const AccountDetailScreen(accountId: 'a1'),
            FakeLedgerActions(),
            brightness: b,
            scale: scale,
          );
          expect(tester.takeException(), isNull);
          expect(find.text('이 통장에서 빠지는 돈'), findsOneWidget);
          expect(find.text('가나다카드'), findsOneWidget);
          expect(find.text('보험료'), findsOneWidget);
          expect(find.text('대출A'), findsOneWidget);
          expect(find.text('냉장고'), findsOneWidget);
          expect(find.text('숨김카드'), findsNothing);
        });
      });
    }
  }

  group('inUse 쓰기', () {
    testWidgets('써요 / 안 써요 버튼이 맞는 통장 id 와 값으로 동작을 부른다', (tester) async {
      final fake = FakeLedgerActions();
      await _pump(tester, const LedgerScreen(), fake);
      // 확인 전 통장: 비상금(a2), 내 돈 아닌(a4) — 정렬상 a2 가 먼저.
      await tester.tap(find.widgetWithText(FilledButton, '써요').first);
      await tester.pump();
      expect(fake.calls, [('account', 'a2', true)]);
      await tester.tap(find.widgetWithText(FilledButton, '안 써요').last);
      await tester.pump();
      expect(fake.calls.last, ('account', 'a4', false));
      expect(fake.calls.length, 2);
    });

    testWidgets('카드 탭의 버튼은 카드 쓰기를 부른다', (tester) async {
      final fake = FakeLedgerActions();
      await _pump(tester, const LedgerScreen(), fake);
      await tester.tap(find.text('카드'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, '안 써요'));
      await tester.pump();
      expect(fake.calls, [('card', 'c2', false)]);
    });

    testWidgets('상세의 고르개: 다른 쪽을 고르면 값, 이미 고른 걸 누르면 null', (tester) async {
      final fake = FakeLedgerActions();
      await _pump(tester, const AccountDetailScreen(accountId: 'a1'), fake);
      await tester.tap(find.text('안 써요'));
      await tester.pump();
      expect(fake.calls, [('account', 'a1', false)]);
      await tester.tap(find.text('써요'));
      await tester.pump();
      await tester.tap(find.text('써요'));
      await tester.pump();
      // 데이터는 가짜라 그대로 inUse == true: 이미 고른 '써요'를 누르면 해제(null).
      expect(fake.calls.map((c) => c.$3).toList(), [false, null, null]);
    });

    testWidgets('쓰기가 실패하면 스낵바로 알린다', (tester) async {
      final fake = FakeLedgerActions()..fail = true;
      await _pump(tester, const LedgerScreen(), fake);
      await tester.tap(find.widgetWithText(FilledButton, '써요').first);
      await tester.pump();
      await tester.pump();
      expect(find.text('저장하지 못했어요. 잠시 뒤에 다시 해 주세요'), findsOneWidget);
    });
  });

  testWidgets('금액은 행 오른쪽 끝에 붙는다', (tester) async {
    await _pump(tester, const LedgerScreen(), FakeLedgerActions());
    final right = tester.getRect(find.text('잔액 모름')).right;
    final card = tester.getRect(find.textContaining('1,234,567')).right;
    expect(right, closeTo(card, 1));
    expect(right, greaterThan(300));
    expect(tester.getRect(find.text('3개')).right, greaterThan(300));
  });
}
