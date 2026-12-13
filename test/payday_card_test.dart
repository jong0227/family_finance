import 'package:family_finance/core/design/theme.dart';
import 'package:family_finance/domain/assets.dart';
import 'package:family_finance/domain/payday_forecast.dart';
import 'package:family_finance/features/checkup/assets_screen.dart';
import 'package:family_finance/features/checkup/payday_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

PaydayDoc _doc({Map<String, Object?> data = const {}}) => parsePaydayDoc('2026-12', {
  'asOf': '2026-12-13',
  'payDate': '2026-12-21',
  'lines': [
    {'id': 'bal', 'name': '생활비 통장', 'type': 'cash', 'low': 300000, 'high': 300000},
    {'id': 'pay', 'name': '월급', 'type': 'in', 'low': 2500000, 'high': 2500000},
    {'id': 'card', 'name': '가나다카드', 'type': 'out', 'low': 4000000, 'high': 4500000},
    {'id': 'loan', 'name': '대출 이자', 'type': 'out', 'low': 1000000, 'high': 1000000},
  ],
  'reasons': [
    {'name': '가나다카드 결제 예정이 계획보다 큰 달이라서 길게 적은 이유', 'amount': 2500000},
    {'name': '대출 이자', 'amount': 1000000},
    {'name': '세 번째 이유는 안 보임', 'amount': 1},
  ],
  ...data,
})!;

AssetSummary _assets() => summarizeAssets(
  parseAssetSnapshot('2026-12-13', {
    'items': [
      {'id': 'a', 'name': '예금A', 'group': '현금성', 'amount': 12000000},
      {'id': 'b', 'name': '펀드A', 'group': '투자', 'amount': 34000000},
      {'id': 'c', 'name': '대출A', 'group': '부채', 'amount': -20000000},
    ],
  }),
  previous: parseAssetSnapshot('2026-11-13', {
    'items': [
      {'id': 'a', 'name': '예금A', 'group': '현금성', 'amount': 11000000},
    ],
  }),
);

void main() {
  test('큰 숫자 두 줄: 모자라면 숫자·동사 모두 빨강 톤, 남으면 보통 글자색', () {
    final short = paydayHero(forecastPayday(_doc()));
    expect(short.amount, '220만~270만 원');
    expect(short.verb, '모자라요');
    expect(short.tone, PaydayTone.short);
    final left = paydayHero(
      forecastPayday(
        _doc(
          data: {
            'lines': [
              {'id': 'a', 'name': '월급', 'type': 'in', 'low': 800000, 'high': 800000},
            ],
          },
        ),
      ),
    );
    expect(left.amount, '약 80만 원');
    expect(left.verb, '남아요');
    expect(left.tone, PaydayTone.left);
  });

  test('결과 문구: 모자람·남음·섞임·단일', () {
    PaydayTone tone(PaydayDoc d) => paydayHeadline(forecastPayday(d)).tone;
    final short = paydayHeadline(forecastPayday(_doc()));
    expect(short.text, '약 220만~270만 모자라요');
    expect(short.tone, PaydayTone.short);
    final mixed = _doc(
      data: {
        'lines': [
          {'id': 'a', 'name': '월급', 'type': 'in', 'low': 1000000, 'high': 1500000},
          {'id': 'b', 'name': '카드', 'type': 'out', 'low': 1000000, 'high': 1500000},
        ],
      },
    );
    expect(paydayHeadline(forecastPayday(mixed)).text, '−50만~+50만');
    expect(tone(mixed), PaydayTone.mixed);
    final left = _doc(
      data: {
        'lines': [
          {'id': 'a', 'name': '월급', 'type': 'in', 'low': 800000, 'high': 800000},
        ],
      },
    );
    expect(paydayHeadline(forecastPayday(left)).text, '약 80만 남아요');
    final confirmedAll = _doc(
      data: {
        'confirmed': {'bal': 300000, 'pay': 2500000, 'card': 4000000, 'loan': 1000000},
      },
    );
    expect(paydayHeadline(forecastPayday(confirmedAll)).text, '220만 모자라요');
  });

  for (final b in Brightness.values) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('첫 화면 카드 — $b, 폭 360, 글자 $scale배', (tester) async {
        tester.view.physicalSize = const Size(360, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(b),
            builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: ListView(
                children: [
                  PaydayCard(doc: _doc(), today: DateTime(2026, 12, 13), onTap: () {}),
                  NetWorthRow(summary: _assets(), onTap: () {}),
                ],
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('21일 결제일까지 8일'), findsOneWidget);
        expect(find.text('12/13 기준'), findsOneWidget);
        expect(find.text('220만~270만 원'), findsOneWidget);
        expect(find.text('모자라요'), findsOneWidget);
        expect(find.text('들어올 돈'), findsOneWidget);
        expect(find.text('나갈 돈'), findsOneWidget);
        expect(find.text('순자산'), findsOneWidget);
      });
    }
  }
}
