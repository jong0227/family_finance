/// 물어보기: Claude 가 부를 수 있는 도구 `search_transactions` — 정의, 입력 검사, 거래 걸러내기.
/// Flutter·Firebase 를 모른다. 어느 달의 거래를 읽을지는 [txQueryMonths] 가 알려 주고, 읽는 건 앱 계층이 한다.
library;

import 'ask_context.dart' show Json, ymdOf;
import 'finance_models.dart';
import 'payday_forecast.dart' show parseYmd;

const searchTransactionsName = 'search_transactions';

/// 최대로 훑는 달 수와 기본 범위(최근 N달, 이번 달 포함).
const maxSearchMonths = 13;
const defaultSearchMonths = 3;
const maxSearchRows = 40;

/// API `tools` 항목. additionalProperties:false + 모든 속성 필수(없으면 null).
Json searchTransactionsTool() => {
  'name': searchTransactionsName,
  'description':
      '거래 내역에서 조건에 맞는 소비·세금 거래를 찾아 건수, 합계, 금액이 큰 순서의 거래 목록(최대 $maxSearchRows건)을 돌려준다. '
      '합계를 내거나 특정 가게·분류에서 쓴 돈을 찾을 때 쓴다. '
      '금액 부호: 양수 = 지출, 음수 = 환불. 쓰지 않을 조건은 null 로 둔다. '
      '날짜는 YYYY-MM-DD, 기본 범위는 최근 $defaultSearchMonths달(이번 달 포함), 최대 $maxSearchMonths달까지.',
  'input_schema': {
    'type': 'object',
    'properties': {
      'from': {
        'type': <String>['string', 'null'],
        'description': '시작 날짜 YYYY-MM-DD (포함). null 이면 기본 범위',
      },
      'to': {
        'type': <String>['string', 'null'],
        'description': '끝 날짜 YYYY-MM-DD (포함). null 이면 오늘',
      },
      'keyword': {
        'type': <String>['string', 'null'],
        'description': '가맹점 이름이나 메모에 들어 있는 글자',
      },
      'category': {
        'type': <String>['string', 'null'],
        'description': '지출 분류 이름(부분 일치)',
      },
      'min_amount': {
        'type': <String>['integer', 'null'],
        'description': '이 금액(원, 지출 기준) 이상인 거래만',
      },
      'limit': {
        'type': <String>['integer', 'null'],
        'description': '돌려줄 거래 수, 1~$maxSearchRows. null 이면 $maxSearchRows',
      },
    },
    'required': ['from', 'to', 'keyword', 'category', 'min_amount', 'limit'],
    'additionalProperties': false,
  },
};

/// 도구 입력이 틀렸을 때. [message] 는 Claude 에게 `is_error` 로 돌려주는 짧은 한국어.
class ToolInputError implements Exception {
  const ToolInputError(this.message);
  final String message;
  @override
  String toString() => 'ToolInputError($message)';
}

class TxQuery {
  const TxQuery({
    required this.from,
    required this.to,
    this.keyword,
    this.category,
    this.minAmount,
    this.limit = maxSearchRows,
    this.clamped = false,
  });

  /// `YYYY-MM-DD`, 둘 다 포함.
  final String from, to;
  final String? keyword, category;
  final int? minAmount;
  final int limit;

  /// 13달을 넘는 범위를 줄였는지.
  final bool clamped;
}

String? _strOrNull(Object? v, String name) {
  if (v == null) return null;
  if (v is! String) throw ToolInputError('$name 는 글자여야 해요');
  final t = v.trim();
  if (t.isEmpty) return null;
  return t.length > 60 ? t.substring(0, 60) : t;
}

int? _intOrNull(Object? v, String name) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num && v.isFinite && v == v.truncateToDouble()) return v.toInt();
  throw ToolInputError('$name 는 정수여야 해요');
}

String? _dateOrNull(Object? v, String name) {
  final s = _strOrNull(v, name);
  if (s == null) return null;
  final d = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s) ? parseYmd(s) : null;
  if (d == null || ymdOf(d) != s) throw ToolInputError('$name 는 YYYY-MM-DD 형식의 날짜여야 해요');
  return s;
}

DateTime _addMonths(DateTime d, int n) => DateTime(d.year, d.month + n, 1);

/// 도구 입력을 검사해 질의로. 틀리면 [ToolInputError]. [today] 는 대화를 시작한 날.
TxQuery parseTxQuery(Object? input, DateTime today) {
  if (input is! Map) throw const ToolInputError('입력이 객체가 아니에요');
  const known = {'from', 'to', 'keyword', 'category', 'min_amount', 'limit'};
  for (final k in input.keys) {
    if (!known.contains(k)) throw ToolInputError('모르는 입력이에요: $k');
  }
  final from = _dateOrNull(input['from'], 'from');
  final to = _dateOrNull(input['to'], 'to') ?? ymdOf(today);
  final toMonth = parseYmd(to)!;
  var start = from ?? ymdOf(_addMonths(DateTime(toMonth.year, toMonth.month), -(defaultSearchMonths - 1)));
  if (start.compareTo(to) > 0) throw const ToolInputError('from 이 to 보다 늦어요');
  final earliest = ymdOf(_addMonths(DateTime(toMonth.year, toMonth.month), -(maxSearchMonths - 1)));
  var clamped = false;
  if (start.compareTo(earliest) < 0) {
    start = earliest;
    clamped = true;
  }
  final min = _intOrNull(input['min_amount'], 'min_amount');
  final limit = _intOrNull(input['limit'], 'limit');
  return TxQuery(
    from: start,
    to: to,
    keyword: _strOrNull(input['keyword'], 'keyword'),
    category: _strOrNull(input['category'], 'category'),
    minAmount: min,
    limit: limit == null ? maxSearchRows : limit.clamp(1, maxSearchRows),
    clamped: clamped,
  );
}

/// 질의 범위에 걸치는 달들(`YYYY-MM`, 오래된 것부터).
List<String> txQueryMonths(TxQuery q) {
  final a = q.from.substring(0, 7), b = q.to.substring(0, 7);
  final out = <String>[];
  var d = DateTime(int.parse(a.substring(0, 4)), int.parse(a.substring(5, 7)));
  while (true) {
    final ym = '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';
    if (ym.compareTo(b) > 0 || out.length >= maxSearchMonths) break;
    out.add(ym);
    d = _addMonths(d, 1);
  }
  return out;
}

String _cut(String s, int n) => s.length > n ? '${s.substring(0, n)}…' : s;

/// 거래를 걸러 요약. 거래의 금액은 지출이 음수라서 부호를 뒤집어 돌려준다(지출 +, 환불 −).
/// 기본으로 종류가 `소비`·`세금`인 것만 본다.
Json searchTransactions(TxQuery q, Iterable<Tx> txs) {
  final kw = q.keyword?.toLowerCase();
  final cat = q.category?.toLowerCase();
  final hits = <({Tx tx, int spend})>[];
  for (final t in txs) {
    if (t.kind != '소비' && t.kind != '세금') continue;
    if (t.date.compareTo(q.from) < 0 || t.date.compareTo(q.to) > 0) continue;
    if (cat != null && !t.category.toLowerCase().contains(cat)) continue;
    if (kw != null && !t.merchant.toLowerCase().contains(kw) && !t.note.toLowerCase().contains(kw)) continue;
    final spend = -t.amount;
    if (q.minAmount != null && spend < q.minAmount!) continue;
    hits.add((tx: t, spend: spend));
  }
  hits.sort((a, b) {
    final r = b.spend.compareTo(a.spend);
    if (r != 0) return r;
    final d = b.tx.sortKey.compareTo(a.tx.sortKey);
    return d != 0 ? d : a.tx.merchant.compareTo(b.tx.merchant);
  });
  final shown = hits.take(q.limit).toList();
  return {
    'from': q.from,
    'to': q.to,
    'count': hits.length,
    'total': hits.fold<int>(0, (a, h) => a + h.spend),
    'shown': shown.length,
    'rows': [
      for (final h in shown)
        {
          'date': h.tx.date,
          'merchant': _cut(h.tx.merchant, 40),
          'amount': h.spend,
          'category': h.tx.category,
          'payment': h.tx.payment,
          'memo': _cut(h.tx.note, 60),
        },
    ],
    if (q.clamped) 'note': '$maxSearchMonths달까지만 찾을 수 있어서 범위를 줄였어요',
  };
}
