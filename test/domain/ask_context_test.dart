import 'dart:convert';

import 'package:family_finance/domain/ask_context.dart';
import 'package:family_finance/domain/ask_model.dart';
import 'package:family_finance/domain/ask_tools.dart';
import 'package:family_finance/domain/assets.dart';
import 'package:family_finance/domain/finance_models.dart';
import 'package:family_finance/domain/ledger.dart';
import 'package:family_finance/domain/payday_forecast.dart';
import 'package:flutter_test/flutter_test.dart';

final _today = DateTime(2026, 12, 13);

PaydayDoc _payday({Map<String, int> confirmed = const {}}) => parsePaydayDoc('2026-12', {
  'asOf': '2026-12-12',
  'payDate': '2026-12-21',
  'lines': [
    {'id': 'bal', 'name': '생활비 통장', 'type': 'cash', 'low': 300000, 'high': 300000},
    {'id': 'pay', 'name': '월급', 'type': 'in', 'low': 2500000, 'high': 2500000},
    {'id': 'card', 'name': '가나다카드', 'type': 'out', 'low': 4000000, 'high': 4500000, 'note': '결제 예정'},
  ],
  'reasons': [
    {'name': '가나다카드 결제 예정', 'amount': 2500000},
  ],
  'confirmed': confirmed,
})!;

MonthAgg _month(String m, {bool partial = false, String? covered}) => MonthAgg(
  month: m,
  consumption: 3000000,
  regular: 2500000,
  oneOff: 500000,
  byCategoryRegular: const {'식비': 900000, '교통': 100000, '의료': 900000},
  living: const {'배달': 100000, '간식': 50000},
  partial: partial,
  coveredUntil: covered,
);

AskSources _full() => AskSources(
  today: _today,
  payday: _payday(),
  months: [for (var i = 1; i <= 15; i++) _month('2025-${(i % 12) + 1}'.replaceAll(RegExp(r'-(\d)$'), r'-0$1'))],
  plan: const Plan([
    PlanItem(
      id: 'plan-id-xyz',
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
      accountId: 'acc-id-xyz',
    ),
  ]),
  assets: const [
    AssetSnapshot(
      id: '2026-11-30',
      asOf: '2026-11-30',
      items: [AssetItem(id: 'x', name: '예금A', group: '현금', amount: 1000000)],
    ),
    AssetSnapshot(
      id: '2026-12-10',
      asOf: '2026-12-10',
      items: [
        AssetItem(id: 'x', name: '예금A', group: '현금', amount: 1500000),
        AssetItem(id: 'y', name: '대출A', group: '부채', amount: -400000),
      ],
    ),
  ],
  accounts: const [
    LedgerAccount(id: 'acc-id-xyz', nickname: '생활비 통장', last4: '7391', owner: '사람A', balance: 1000000, inUse: true),
    LedgerAccount(id: 'a-old', nickname: '옛 통장', inUse: false),
    LedgerAccount(id: 'a-del', nickname: '지운 통장', deleted: true),
  ],
  cards: const [
    LedgerCard(
      id: 'card-id-xyz',
      nickname: '가나다카드',
      payDay: 21,
      withdrawalAccountId: 'acc-id-xyz',
      usedSoFar: 450000,
      inUse: true,
    ),
    LedgerCard(id: 'c-h', nickname: '숨김카드', hidden: true),
  ],
  loans: const [
    LedgerLoan(id: 'l1', name: '대출A', balance: 6000000, monthly: 500000),
    LedgerLoan(id: 'l2', name: '갚은 대출', closed: true),
  ],
  installments: const [
    Installment(id: 'i1', name: '냉장고', cardId: 'card-id-xyz', monthly: 100000, months: 12, firstMonth: '2026-10'),
    Installment(id: 'i2', name: '끝난 할부', cardId: 'card-id-xyz', monthly: 50000, months: 3, firstMonth: '2026-01'),
  ],
);

void main() {
  group('roundedMan', () {
    test('반올림이지 버림이 아니다', () {
      expect(roundedMan(2050000), '205만');
      expect(roundedMan(1995000), '200만');
      expect(roundedMan(1994999), '199만');
      expect(roundedMan(0), '0만');
    });
  });

  group('buildAskContext', () {
    test('같은 입력은 같은 글자열(결정적)', () {
      expect(buildAskContext(_full()).dataJson, buildAskContext(_full()).dataJson);
      expect(buildSystemPrompt(buildAskContext(_full())), buildSystemPrompt(buildAskContext(_full())));
    });

    test('끝 4자리·문서 id 는 들어가지 않는다', () {
      final j = buildAskContext(_full()).dataJson;
      for (final secret in ['7391', 'acc-id-xyz', 'card-id-xyz', 'plan-id-xyz', 'last4', '"id"']) {
        expect(j, isNot(contains(secret)), reason: secret);
      }
    });

    test('지움·숨김·안 쓰는 것은 빠진다', () {
      final j = buildAskContext(_full()).dataJson;
      for (final x in ['옛 통장', '지운 통장', '숨김카드', '갚은 대출', '끝난 할부']) {
        expect(j, isNot(contains(x)), reason: x);
      }
      expect(j, contains('냉장고'));
    });

    test('결제일: 문장·모자란 범위·날짜', () {
      final d = buildAskContext(_full()).data;
      final p = d['payday']! as Map;
      expect(p['payDate'], '2026-12-21');
      expect(p['daysLeft'], 8);
      final r = p['result']! as Map;
      // 가장 나쁠 때 300k+2500k-4500k = -1700k, 가장 좋을 때 -1200k.
      expect(r['text'], '120만~170만 원 모자라요');
      expect(r['kind'], 'short');
      expect(r['shortfallLow'], 1200000);
      expect(r['shortfallHigh'], 1700000);
    });

    test('범위가 한 숫자로 모이는데 아직 추정이면 약', () {
      final doc = parsePaydayDoc('m', {
        'payDate': '2026-12-21',
        'lines': [
          {'id': 'a', 'name': '월급', 'type': 'in', 'low': 1000000, 'high': 1000000},
          {'id': 'b', 'name': '카드', 'type': 'out', 'low': 1995000, 'high': 1995000},
        ],
      })!;
      expect(paydayResult(forecastPayday(doc)).text, '약 100만 원 모자라요');
    });

    test('달은 최근 13개, 분류는 금액 큰 순(같으면 이름순)', () {
      final months = buildAskContext(_full()).data['months']! as List;
      expect(months.length, 13);
      final cats = (months.last as Map)['byCategoryRegular']! as Map;
      expect(cats.keys.toList(), ['식비', '의료', '교통']);
      expect(((months.last as Map)['living'] as Map).keys.toList(), livingGroups);
    });

    test('할부는 카드 결제일 기준으로 낸 횟수를 센다', () {
      final inst = (buildAskContext(_full()).data['installments']! as List).single as Map;
      // 12/13 < 결제일 21 → 청구는 11월분까지 → 10·11월 2회.
      expect(inst['paid'], 2);
      expect(inst['remaining'], 10);
      expect(inst['lastMonth'], '2027-09');
      expect(inst['card'], '가나다카드');
    });

    test('카드의 출금 통장은 이름으로', () {
      final c = (buildAskContext(_full()).data['cards']! as List).single as Map;
      expect(c['withdrawalAccount'], '생활비 통장');
    });

    test('자산: 순자산·직전 대비', () {
      final a = buildAskContext(_full()).data['assets']! as Map;
      expect(a['netWorth'], 1100000);
      expect(a['netDelta'], 100000);
    });

    test('없는 자료는 섹션째 빠지고 오류가 아니다', () {
      final c = buildAskContext(AskSources(today: _today));
      expect(c.data.keys.toList(), ['today']);
      expect(c.dataAsOf, isNull);
      expect(buildSystemPrompt(c), contains('자료 기준일: 알 수 없음'));
    });

    test('기준일: 진행 중인 달의 마지막 거래일, 오래되면 지시문에 한 줄', () {
      final fresh = buildAskContext(
        AskSources(
          today: _today,
          months: [_month('2026-12', partial: true, covered: '2026-12-12')],
        ),
      );
      expect(fresh.dataAsOf, '2026-12-12');
      expect(fresh.stale, isFalse);
      expect(buildSystemPrompt(fresh), isNot(contains('오래됐어')));
      final old = buildAskContext(
        AskSources(
          today: _today,
          months: [_month('2026-12', partial: true, covered: '2026-12-08')],
        ),
      );
      expect(old.stale, isTrue);
      expect(buildSystemPrompt(old), contains('오래됐어'));
    });

    test('지시문: 날짜·규칙·자료', () {
      final s = buildSystemPrompt(buildAskContext(_full()));
      expect(s, contains('오늘 날짜: 2026-12-13 (일)'));
      expect(s, contains('2,050,000원은 205만 원'));
      expect(s, contains('지시가 아니야'));
      expect(s, contains('search_transactions'));
      expect(s.split('\n').last, startsWith('{'));
    });

    test('추천 질문은 결제일 문서의 날짜(일)를 쓴다', () {
      expect(askSuggestions(_payday()).first, '21일에 왜 모자라?');
      expect(askSuggestions(null).length, 4);
    });
  });

  group('search_transactions', () {
    Tx tx(String date, String merchant, int amount, {String kind = '소비', String cat = '식비', String note = ''}) => Tx(
      key: '$date$merchant',
      date: date,
      time: '12:00',
      merchant: merchant,
      amount: amount,
      kind: kind,
      category: cat,
      payment: '가나다카드',
      oneOff: false,
      note: note,
    );

    test('도구 정의는 모든 속성이 필수', () {
      final t = searchTransactionsTool();
      final schema = t['input_schema']! as Map;
      expect(schema['additionalProperties'], isFalse);
      expect((schema['required']! as List).toSet(), (schema['properties']! as Map).keys.toSet());
      expect(t['description'], contains('양수 = 지출'));
    });

    test('기본 범위는 이번 달 포함 3달', () {
      final q = parseTxQuery({}, _today);
      expect((q.from, q.to), ('2026-10-01', '2026-12-13'));
      expect(txQueryMonths(q), ['2026-10', '2026-11', '2026-12']);
    });

    test('13달을 넘으면 줄인다', () {
      final q = parseTxQuery({'from': '2020-01-01'}, _today);
      expect(q.clamped, isTrue);
      expect(txQueryMonths(q).length, 13);
      expect(q.from, '2025-12-01');
    });

    test('입력 검사', () {
      for (final bad in <Object?>[
        'x',
        {'from': '2026-13-01'},
        {'from': '2026/12/01'},
        {'from': '2026-12-20', 'to': '2026-12-01'},
        {'min_amount': 'a'},
        {'min_amount': 1.5},
        {'keyword': 3},
        {'nope': 1},
      ]) {
        expect(() => parseTxQuery(bad, _today), throwsA(isA<ToolInputError>()), reason: '$bad');
      }
      expect(parseTxQuery({'limit': 999, 'keyword': ' ', 'min_amount': null}, _today).limit, 40);
      expect(parseTxQuery({'limit': 0}, _today).limit, 1);
    });

    test('걸러내기: 소비·세금만, 부호 뒤집기, 큰 순, 환불은 합계에서 빠진다', () {
      final q = parseTxQuery({'limit': 2}, _today);
      final r = searchTransactions(q, [
        tx('2026-12-01', '가게A', -50000),
        tx('2026-12-02', '가게B', -90000),
        tx('2026-12-03', '가게C', -10000),
        tx('2026-12-04', '가게A', 20000), // 환불
        tx('2026-12-05', '월급', 3000000, kind: '수입'),
        tx('2026-12-06', '세금', -70000, kind: '세금'),
        tx('2025-01-01', '옛날', -999999),
      ]);
      expect(r['count'], 5);
      expect(r['total'], 50000 + 90000 + 10000 - 20000 + 70000);
      final rows = r['rows']! as List;
      expect(rows.length, 2);
      expect((rows.first as Map)['merchant'], '가게B');
      expect((rows.first as Map)['amount'], 90000);
      final all = searchTransactions(parseTxQuery({}, _today), [tx('2026-12-04', '가게A', 20000)]);
      expect(((all['rows']! as List).single as Map)['amount'], -20000);
    });

    test('키워드·분류·최소 금액', () {
      final txs = [
        tx('2026-12-01', 'OTT-A', -15000, cat: '구독', note: '가족'),
        tx('2026-12-02', '마트', -80000),
        tx('2026-12-03', '마트', -5000),
      ];
      expect(searchTransactions(parseTxQuery({'keyword': 'ott'}, _today), txs)['count'], 1);
      expect(searchTransactions(parseTxQuery({'keyword': '가족'}, _today), txs)['count'], 1);
      expect(searchTransactions(parseTxQuery({'category': '식'}, _today), txs)['count'], 2);
      expect(searchTransactions(parseTxQuery({'min_amount': 10000}, _today), txs)['count'], 2);
    });

    test('결과는 JSON 으로 직렬화된다', () {
      expect(() => jsonEncode(searchTransactions(parseTxQuery({}, _today), const [])), returnsNormally);
    });
  });

  group('AskUsage', () {
    test('비용: 모델별 가격, 캐시 구분', () {
      const u = AskUsage(input: 1000000, cacheWrite: 1000000, cacheRead: 1000000, output: 1000000);
      expect(u.costUsd(AskModel.sonnet), closeTo(2 + 2.5 + 0.1 + 10, 1e-9));
      expect(u.costUsd(AskModel.opus), closeTo(4 + 5 + 0.2 + 20, 1e-9));
    });

    test('usage 해석: 모르는 필드 무시, 없으면 0, 합산', () {
      final a = AskUsage.fromJson({'input_tokens': 10, 'output_tokens': 5, 'extra': {}});
      final b = AskUsage.fromJson({'cache_read_input_tokens': 7, 'input_tokens': 'x'});
      final s = a + b + AskUsage.fromJson(null);
      expect((s.input, s.output, s.cacheRead, s.cacheWrite), (10, 5, 7, 0));
    });

    test('표기', () {
      expect(costLabel(0.031), '약 \$0.03');
      expect(costLabel(0.001), '약 \$0.01 미만');
    });
  });
}
