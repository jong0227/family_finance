import 'package:intl/intl.dart';

final _won = NumberFormat('#,##0', 'ko_KR');

/// 음수 기호는 하이픈이 아니라 마이너스(U+2212) — 숫자 폭이 `+`와 같다(DESIGN_SYSTEM 4.4).
const minus = '−';

String _sign(num v) => v < 0 ? minus : '';

/// 1,234,567원 — 거래 한 건·구독 한 건처럼 정확해야 하는 곳.
String won(int amount) => '${_sign(amount)}${_won.format(amount.abs())}원';

/// 거래 금액: 지출(음수)은 부호 없이, 환불·수입(양수)은 `+` (4.4).
String txWon(int amount) => amount > 0 ? '+${won(amount)}' : won(-amount);

/// 목록·차트용 짧은 표기 (4.4): 8.4만 · 123만 · 1.2억.
String man(int amount) {
  final a = amount.abs();
  if (a >= 100000000) return '${_sign(amount)}${(a / 100000000).toStringAsFixed(1)}억';
  final v = a / 10000;
  // 99.95만 이상은 소수 1자리로 반올림하면 100.0만이 되므로 정수 구간으로 본다.
  return '${_sign(amount)}${v >= 99.95 ? v.round() : v.toStringAsFixed(1)}만';
}

/// 억 단위까지 만 원으로 빠짐없이: 1억 2,345만 · 1,250만. 빚·순자산처럼 큰 금액을 크게 보여 줄 때.
String manFull(int amount) {
  final v = (amount.abs() / 10000).round();
  final eok = v ~/ 10000, rest = v % 10000;
  if (eok == 0) return '${_sign(amount)}${_won.format(v)}만';
  return rest == 0 ? '${_sign(amount)}$eok억' : '${_sign(amount)}$eok억 ${_won.format(rest)}만';
}

/// 한눈용 짧은 표기: 10만 이상은 정수 만(230만), 그보다 작거나 1억 이상은 [man] 과 같다.
String manShort(int amount) {
  final a = amount.abs();
  if (a >= 100000000 || a < 100000) return man(amount);
  final v = (a / 10000).round();
  if (v >= 10000) return man(amount);
  return '${_sign(amount)}$v만';
}

/// 부호를 항상 붙인 짧은 표기: +20만 · −30만 · 0.
String manSigned(int amount) => amount == 0 ? '0' : (amount > 0 ? '+${manShort(amount)}' : manShort(amount));

/// 범위 표기: 같으면 하나, 다르면 `230만~300만`.
String manRange(int low, int high) {
  final a = manShort(low), b = manShort(high);
  return a == b ? a : '$a~$b';
}
