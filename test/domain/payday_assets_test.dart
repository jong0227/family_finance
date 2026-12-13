import 'package:family_finance/domain/assets.dart';
import 'package:family_finance/domain/pace.dart';
import 'package:family_finance/domain/payday_forecast.dart';
import 'package:flutter_test/flutter_test.dart';

/// 가짜 데이터만 쓴다.
Map<String, Object?> fakePayday({Map<String, Object?>? confirmed}) => {
  'asOf': '2026-12-13',
  'payDate': '2026-12-21',
  'lines': [
    {'id': 'bal', 'name': '생활비 통장', 'type': 'cash', 'low': 500000, 'high': 500000},
    {'id': 'pay', 'name': '월급', 'type': 'in', 'low': 3000000, 'high': 3000000},
    {'id': 'card', 'name': '가나다카드', 'type': 'out', 'low': 2000000, 'high': 2500000, 'note': '결제예정금액 미확인'},
    {'id': 'loan', 'name': '대출 이자', 'type': 'out', 'low': 1000000, 'high': 1000000},
  ],
  'reasons': [
    {'name': '카드 대금', 'amount': 2500000},
  ],
  'confirmed': ?confirmed,
};

void main() {
  group('월급날 예상', () {
    test('최악·최선 범위', () {
      final f = forecastPayday(parsePaydayDoc('2026-12', fakePayday())!);
      expect(f.worst, 500000 + 3000000 - (2500000 + 1000000)); // 0
      expect(f.best, 500000 + 3000000 - (2000000 + 1000000)); // 500,000
      expect(f.allConfirmed, isFalse);
      expect((f.outLow, f.outHigh), (3000000, 3500000));
    });

    test('확정값은 low·high 를 모두 대신한다', () {
      final doc = parsePaydayDoc('2026-12', fakePayday(confirmed: {'card': 2300000}))!;
      final f = forecastPayday(doc);
      expect(f.worst, 500000 + 3000000 - 3300000);
      expect(f.best, f.worst);
      expect(f.lines.where((l) => l.confirmed).map((l) => l.line.id), ['card']);
    });

    test('전부 확정이면 allConfirmed', () {
      final doc = parsePaydayDoc('2026-12', fakePayday(confirmed: {'bal': 1, 'pay': 2, 'card': 3, 'loan': 4}))!;
      expect(forecastPayday(doc).allConfirmed, isTrue);
    });

    test('못 읽는 데이터는 건너뛴다', () {
      final doc = parsePaydayDoc('2026-12', {
        'payDate': '2026-12-21',
        'lines': [
          'x',
          {'id': 'a', 'name': '하나', 'type': 'in', 'low': 300, 'high': 100}, // 뒤집힘 → 바로잡음
          {'id': 'a', 'name': '중복', 'type': 'in', 'low': 1, 'high': 1},
          {'id': 'b', 'name': '모름', 'type': 'weird', 'low': 1, 'high': 1},
          {'id': 'c', 'name': '하나만', 'type': 'out', 'high': 50},
          {'id': 'd', 'name': '금액없음', 'type': 'out'},
        ],
        'reasons': 'oops',
        'confirmed': {'a': 'zz', 'c': 40.0},
      })!;
      expect(doc.lines.map((l) => (l.id, l.low, l.high)), [('a', 100, 300), ('c', 50, 50)]);
      expect(doc.reasons, isEmpty);
      expect(doc.confirmed, {'c': 40});
      expect(parsePaydayDoc('2026-12', {'lines': []}), isNull);
    });

    test('D-day 와 카드 표시 조건(결제일 3일 뒤까지)', () {
      final doc = parsePaydayDoc('2026-12', fakePayday())!;
      expect(daysLeft(doc.payDateTime!, DateTime(2026, 12, 13, 23, 50)), 8);
      expect(daysLeft(doc.payDateTime!, DateTime(2026, 12, 21)), 0);
      expect(showPaydayCard(doc, DateTime(2026, 12, 24)), isTrue);
      expect(showPaydayCard(doc, DateTime(2026, 12, 25)), isFalse);
    });
  });

  group('자산', () {
    AssetSnapshot snap(String id, List<List<Object>> rows) => parseAssetSnapshot(id, {
      'asOf': id,
      'items': [
        for (final r in rows) {'id': r[0], 'name': r[0], 'group': r[1], 'amount': r[2]},
      ],
    });

    test('그룹은 처음 나온 순서, 총자산·부채·순자산', () {
      final s = summarizeAssets(
        snap('2026-12-13', [
          ['예금A', '현금', 1000000],
          ['펀드A', '투자', 5000000],
          ['예금B', '현금', 500000],
          ['대출A', '부채', -3000000],
        ]),
      );
      expect(s.groups.map((g) => (g.name, g.amount)), [('현금', 1500000), ('투자', 5000000), ('부채', -3000000)]);
      expect((s.gross, s.debt, s.net), (6500000, 3000000, 3500000));
      expect(s.netDelta, isNull);
    });

    test('직전 스냅샷 대비 변화', () {
      final prev = snap('2026-11-13', [
        ['예금A', '현금', 1000000],
        ['대출A', '부채', -3500000],
      ]);
      final s = summarizeAssets(
        snap('2026-12-13', [
          ['예금A', '현금', 1200000],
          ['펀드A', '투자', 100000],
          ['대출A', '부채', -3000000],
        ]),
        previous: prev,
      );
      expect(s.netDelta, (1200000 + 100000 - 3000000) - (1000000 - 3500000));
      expect(s.groups.map((g) => g.delta), [200000, 100000, 500000]);
      expect(s.itemDelta, {'예금A': 200000, '대출A': 500000});
      expect(s.previousAsOf, '2026-11-13');
    });

    test('못 읽는 항목은 건너뛰고 그룹 없으면 기타', () {
      final s = parseAssetSnapshot('2026-12-13', {
        'items': [
          {'name': '이름만', 'amount': 5},
          {'name': '금액없음'},
          7,
        ],
      });
      expect(s.items.single.group, '기타');
      expect(s.asOf, '2026-12-13');
    });
  });

  group('월말 속도', () {
    test('지난 날이 7일 미만이면 보여주지 않는다', () {
      expect(monthEndPace(spent: 100000, coveredDay: 6, daysInMonth: 31), isNull);
    });
    test('쓴 돈 ÷ 지난 날 × 일수', () {
      expect(monthEndPace(spent: 1000000, coveredDay: 10, daysInMonth: 30), 3000000);
      expect(monthEndPace(spent: 1000000, coveredDay: 30, daysInMonth: 30), isNull);
    });
    test('날짜 도우미', () {
      expect(coveredDayOf('2026-12-13'), 13);
      expect(coveredDayOf(null), isNull);
      expect(daysInMonthOf('2026-02'), 28);
      expect(daysInMonthOf('2028-02'), 29);
    });
  });
}
