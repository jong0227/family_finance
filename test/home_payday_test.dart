import 'package:family_finance/app/session.dart';
import 'package:family_finance/core/design/theme.dart';
import 'package:family_finance/domain/assets.dart';
import 'package:family_finance/domain/finance_models.dart';
import 'package:family_finance/domain/payday_forecast.dart';
import 'package:family_finance/features/checkup/payday_screen.dart';
import 'package:family_finance/features/home/home_screen.dart';
import 'package:family_finance/features/trends/living_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

String _ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

PaydayDoc _doc({Map<String, int> confirmed = const {}}) {
  final now = DateTime.now();
  return parsePaydayDoc('2026-12', {
    'asOf': _ymd(now),
    'payDate': _ymd(now.add(const Duration(days: 8))),
    'lines': [
      {'id': 'bal', 'name': '생활비 통장', 'type': 'cash', 'low': 300000, 'high': 300000},
      {'id': 'pay', 'name': '월급', 'type': 'in', 'low': 2500000, 'high': 2500000},
      {'id': 'card', 'name': '가나다카드', 'type': 'out', 'low': 4000000, 'high': 4500000, 'note': '결제 예정'},
      {'id': 'card2', 'name': '라마바카드', 'type': 'out', 'low': 500000, 'high': 500000},
      {'id': 'loan', 'name': '대출 이자', 'type': 'out', 'low': 1000000, 'high': 1000000},
    ],
    'reasons': [
      {'name': '가나다카드 결제 예정이 계획보다 큰 달이라서 길게 적은 이유가 한 줄을 넘어갈 만큼 길다', 'amount': 2500000},
      {'name': '대출 이자', 'amount': 1000000},
    ],
    'confirmed': confirmed,
  })!;
}

PlanItem _living(String id, String group, int amount) => PlanItem(
  id: id,
  group: '생활비',
  category: '식비',
  name: '항목$id',
  monthlyAmount: amount,
  previousPlan: amount,
  recentActual: null,
  payment: '카드',
  accountName: null,
  payDayText: null,
  living: group,
  note: null,
);

final _month = MonthAgg(
  month: '2026-12',
  consumption: 1840000,
  regular: 1840000,
  oneOff: 1200000,
  byCategoryRegular: const {
    '식비': 520000,
    '교통': 310000,
    '문화': 250000,
    '의료': 200000,
    '쇼핑': 150000,
    '통신': 90000,
    '기타': 40000,
  },
  living: const {'잡화': 110000, '식료품·반찬': 400000, '외식·카페': 170000, '배달': 90000, '간식': 30000},
  partial: true,
  coveredUntil: '2026-12-13',
);

List<Override> _overrides() => [
  monthsProvider.overrideWith((ref) => Stream.value([_month])),
  planProvider.overrideWith(
    (ref) => Stream.value(
      Plan([
        _living('1', '잡화', 200000),
        _living('2', '식료품·반찬', 350000),
        _living('3', '외식·카페', 200000),
        _living('4', '배달', 100000),
      ]),
    ),
  ),
  paydayProvider.overrideWith((ref) => Stream.value(_doc())),
  assetsProvider.overrideWith(
    (ref) => Stream.value([
      parseAssetSnapshot('2026-11-13', {
        'items': [
          {'id': 'a', 'name': '예금A', 'group': '현금성', 'amount': 11000000},
        ],
      }),
      parseAssetSnapshot('2026-12-13', {
        'items': [
          {'id': 'a', 'name': '예금A', 'group': '현금성', 'amount': 12000000},
          {'id': 'c', 'name': '대출A', 'group': '부채', 'amount': -2000000},
        ],
      }),
    ]),
  ),
  transactionsProvider.overrideWith((ref, month) => Stream.value(const <Tx>[])),
  livingTxProvider.overrideWith((ref, g) => Stream.value(const <Tx>[])),
];

Future<void> _pump(WidgetTester tester, Widget home, {Brightness b = Brightness.light, double scale = 1.0}) async {
  tester.view.physicalSize = const Size(360, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(),
      child: MaterialApp(
        theme: buildTheme(b),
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
        testWidgets('첫 화면: 결제일 · 생활비 링 5개 · 많이 쓴 곳 · 순자산', (tester) async {
          await _pump(tester, const HomeScreen(), b: b, scale: scale);
          expect(tester.takeException(), isNull);
          expect(find.textContaining('결제일까지 8일'), findsOneWidget);
          expect(find.text('270만~320만 원'), findsOneWidget);
          expect(find.text('모자라요'), findsOneWidget);
          expect(find.text('생활비'), findsOneWidget);
          expect(find.textContaining('이 속도면 월말'), findsOneWidget);
          for (final g in livingGroups) {
            expect(find.text(g), findsOneWidget, reason: '링 이름 $g');
          }
          expect(find.text('계획 없음'), findsOneWidget, reason: '계획 없는 간식은 회색 링');
          expect(find.text('5만 초과'), findsOneWidget, reason: '식료품·반찬은 계획 초과');
          expect(find.text('9만 남음'), findsOneWidget);
          expect(find.text('많이 쓴 곳'), findsOneWidget);
          expect(find.text('식비'), findsOneWidget);
          expect(find.text('쇼핑'), findsOneWidget, reason: '위 5개');
          expect(find.text('통신'), findsNothing);
          expect(find.textContaining('일회성'), findsOneWidget);
          expect(find.text('순자산'), findsOneWidget);
        });
      });
    }
  }

  testWidgets('많이 쓴 곳: 더 보기로 전체, 눌러서 포커스', (tester) async {
    await _pump(tester, const HomeScreen());
    await tester.tap(find.textContaining('더 보기'));
    await tester.pump();
    expect(find.text('통신'), findsOneWidget);
    expect(find.text('기타'), findsOneWidget);
    await tester.tap(find.text('식비'));
    await tester.pump();
    expect(find.text('가게별 · 식비'), findsOneWidget);
    expect(find.textContaining('다시 누르면 전체'), findsOneWidget);
  });

  testWidgets('링을 누르면 기존 생활비 세부 화면', (tester) async {
    await _pump(tester, const HomeScreen());
    await tester.tap(find.text('배달'));
    await tester.pumpAndSettle();
    expect(find.byType(LivingDetailScreen), findsOneWidget);
  });

  testWidgets('결제일 카드를 누르면 상세', (tester) async {
    await _pump(tester, const HomeScreen());
    await tester.tap(find.text('들어올 돈'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PaydayScreen), findsOneWidget);
  });

  for (final b in Brightness.values) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('결제일 상세 — $b, 폭 360, 글자 $scale배', (tester) async {
        await _pump(
          tester,
          PaydayBody(
            doc: _doc(confirmed: {'card2': 500000}),
            today: DateTime.now(),
          ),
          b: b,
          scale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('270만~320만 원'), findsOneWidget);
        expect(find.text('모자라요'), findsOneWidget);
        expect(find.textContaining('대출 이자 100만'), findsOneWidget, reason: '이유 칩');
        expect(find.text('들어올 돈'), findsOneWidget);
        expect(find.text('나갈 돈'), findsOneWidget);
        expect(find.text('금액 입력'), findsNWidgets(2), reason: '확정 안 된 나갈 돈 줄(카드 · 대출)');
        expect(find.text('확정'), findsOneWidget);
        expect(find.text('지금 잔액'), findsOneWidget);
      });
    }
  }

  testWidgets('결제일 상세: 줄을 누르면 입력 시트', (tester) async {
    await _pump(tester, PaydayBody(doc: _doc(), today: DateTime.now()));
    await tester.tap(find.text('가나다카드'));
    await tester.pumpAndSettle();
    expect(find.text('실제 금액(원)'), findsOneWidget);
  });
}
