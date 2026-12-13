/// 월급날(결제일) 예상: 들어올 돈·나갈 돈·지금 있는 돈의 범위로 부족/여유를 계산한다. Flutter·Firebase 를 모른다.
/// 문서 모양은 `households/{hid}/payday/{YYYY-MM}` (ARCHITECTURE 5.3). 모든 금액은 양의 정수 원.
library;

enum PaydayLineType { cash, income, outflow }

class PaydayLine {
  const PaydayLine({
    required this.id,
    required this.name,
    required this.type,
    required this.low,
    required this.high,
    this.note,
  });
  final String id, name;
  final PaydayLineType type;
  final int low, high;
  final String? note;
}

class PaydayReason {
  const PaydayReason({required this.name, required this.amount, this.note});
  final String name;
  final int amount;
  final String? note;
}

class PaydayDoc {
  const PaydayDoc({
    required this.month,
    required this.asOf,
    required this.payDate,
    this.lines = const [],
    this.reasons = const [],
    this.confirmed = const {},
  });

  /// 문서 id (YYYY-MM).
  final String month;

  /// 기준일·결제일 `YYYY-MM-DD` (asOf 는 못 읽으면 빈 문자열).
  final String asOf, payDate;
  final List<PaydayLine> lines;
  final List<PaydayReason> reasons;

  /// 줄 id → 실제 확정 금액. 있으면 그 줄의 low·high 를 모두 대신한다.
  final Map<String, int> confirmed;

  DateTime? get payDateTime => parseYmd(payDate);
}

DateTime? parseYmd(String? s) {
  if (s == null) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
  if (m == null) return null;
  final y = int.parse(m.group(1)!), mo = int.parse(m.group(2)!), d = int.parse(m.group(3)!);
  if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
  return DateTime.utc(y, mo, d);
}

int? _int(Object? v) {
  if (v is num) return v.isFinite ? v.toInt().abs() : null;
  if (v is String) return int.tryParse(v)?.abs();
  return null;
}

String? _str(Object? v) {
  if (v is! String) return null;
  final t = v.trim();
  return t.isEmpty ? null : t;
}

PaydayLineType? _type(Object? v) => switch (v) {
  'cash' => PaydayLineType.cash,
  'in' => PaydayLineType.income,
  'out' => PaydayLineType.outflow,
  _ => null,
};

/// 못 읽는 줄·이유는 건너뛴다. 결제일을 못 읽으면 null.
PaydayDoc? parsePaydayDoc(String id, Map<String, Object?> data) {
  final pay = parseYmd(data['payDate'] as String?);
  if (pay == null) return null;
  final lines = <PaydayLine>[];
  final seen = <String>{};
  final rawLines = data['lines'];
  if (rawLines is List) {
    for (final e in rawLines) {
      if (e is! Map) continue;
      final lid = _str(e['id']), name = _str(e['name']), type = _type(e['type']);
      var low = _int(e['low']), high = _int(e['high']);
      if (lid == null || name == null || type == null || (low == null && high == null) || !seen.add(lid)) {
        continue;
      }
      low ??= high;
      high ??= low;
      if (low! > high!) (low, high) = (high, low);
      lines.add(PaydayLine(id: lid, name: name, type: type, low: low, high: high, note: _str(e['note'])));
    }
  }
  final reasons = <PaydayReason>[];
  final rawReasons = data['reasons'];
  if (rawReasons is List) {
    for (final e in rawReasons) {
      if (e is! Map) continue;
      final name = _str(e['name']), amount = _int(e['amount']);
      if (name == null || amount == null) continue;
      reasons.add(PaydayReason(name: name, amount: amount, note: _str(e['note'])));
    }
  }
  final confirmed = <String, int>{};
  final rawConfirmed = data['confirmed'];
  if (rawConfirmed is Map) {
    for (final e in rawConfirmed.entries) {
      final v = _int(e.value);
      if (e.key is String && v != null) confirmed[e.key as String] = v;
    }
  }
  return PaydayDoc(
    month: id,
    asOf: _str(data['asOf']) ?? '',
    payDate: _str(data['payDate'])!,
    lines: lines,
    reasons: reasons,
    confirmed: confirmed,
  );
}

/// 확정값을 반영한 한 줄.
class EffectiveLine {
  const EffectiveLine(this.line, this.low, this.high, this.confirmed);
  final PaydayLine line;
  final int low, high;
  final bool confirmed;
}

class PaydayForecast {
  const PaydayForecast(this.lines);
  final List<EffectiveLine> lines;

  List<EffectiveLine> ofType(PaydayLineType t) => [
    for (final l in lines)
      if (l.line.type == t) l,
  ];

  int _sum(PaydayLineType t, bool high) => ofType(t).fold(0, (a, l) => a + (high ? l.high : l.low));

  int get cashLow => _sum(PaydayLineType.cash, false);
  int get cashHigh => _sum(PaydayLineType.cash, true);
  int get inLow => _sum(PaydayLineType.income, false);
  int get inHigh => _sum(PaydayLineType.income, true);
  int get outLow => _sum(PaydayLineType.outflow, false);
  int get outHigh => _sum(PaydayLineType.outflow, true);

  /// 가장 나쁠 때: 있는 돈·들어올 돈은 적게, 나갈 돈은 많이.
  int get worst => cashLow + inLow - outHigh;

  /// 가장 좋을 때.
  int get best => cashHigh + inHigh - outLow;

  /// 모든 줄이 확정이면 결과는 한 숫자.
  bool get allConfirmed => lines.isNotEmpty && lines.every((l) => l.confirmed);
}

PaydayForecast forecastPayday(PaydayDoc doc) => PaydayForecast([
  for (final l in doc.lines)
    if (doc.confirmed[l.id] case final c?) EffectiveLine(l, c, c, true) else EffectiveLine(l, l.low, l.high, false),
]);

/// 결제일까지 남은 날(날짜만 비교, 지났으면 음수).
int daysLeft(DateTime payDate, DateTime today) => DateTime.utc(
  payDate.year,
  payDate.month,
  payDate.day,
).difference(DateTime.utc(today.year, today.month, today.day)).inDays;

/// 첫 화면 카드를 보여줄지: 결제일이 오늘 − 3일보다 이르지 않을 때.
bool showPaydayCard(PaydayDoc doc, DateTime today) {
  final d = doc.payDateTime;
  return d != null && daysLeft(d, today) >= -3;
}
