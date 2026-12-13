import 'package:family_finance/app/session.dart';
import 'package:family_finance/core/design/theme.dart';
import 'package:family_finance/domain/finance_models.dart';
import 'package:family_finance/features/spending/spending_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 지출 탭(추이 │ 거래): 제목 줄은 하나, 두 화면이 그대로 들어간다.
void main() {
  for (final b in Brightness.values) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('지출 탭 — $b, 폭 360, 글자 $scale배', (tester) async {
        tester.view.physicalSize = const Size(360, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final month = MonthAgg(
          month: '2026-12',
          consumption: 1000000,
          regular: 1000000,
          oneOff: 0,
          byCategoryRegular: const {'식비': 500000},
          living: const {'잡화': 100000},
          partial: false,
          coveredUntil: null,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              monthsProvider.overrideWith((ref) => Stream.value([month])),
              planProvider.overrideWith((ref) => Stream.value(const Plan([]))),
              transactionsProvider.overrideWith((ref, m) => Stream.value(const <Tx>[])),
              livingTxProvider.overrideWith((ref, g) => Stream.value(const <Tx>[])),
            ],
            child: MaterialApp(
              theme: buildTheme(b),
              builder: (c, child) => MediaQuery(
                data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: const Scaffold(body: SpendingScreen()),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('지출'), findsOneWidget);
        expect(find.text('월별 지출'), findsOneWidget);
        expect(find.text('추이'), findsNWidgets(2), reason: '바깥 고르개 + 안쪽 고르개(제목 줄은 없음)');
        await tester.tap(find.text('거래').first);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('소비만'), findsOneWidget);
      });
    }
  }
}
