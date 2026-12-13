import 'package:family_finance/core/format/won.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  _shortFormats();
  test('원화 표기', () {
    expect(won(1234567), '1,234,567원');
    expect(won(0), '0원');
    expect(man(1234567), '123만');
    expect(man(45000), '4.5만');
  });

  test('음수는 하이픈이 아니라 마이너스(U+2212)', () {
    expect(won(-12800), '−12,800원');
    expect(man(-32000), '−3.2만');
  });

  test('만 단위 경계와 억', () {
    expect(man(999400), '99.9만');
    expect(man(999500), '100만'); // 100.0만으로 나오지 않게
    expect(man(120000000), '1.2억');
  });

  test('거래 금액: 지출은 부호 없음, 환불·수입은 +', () {
    expect(txWon(-12800), '12,800원');
    expect(txWon(15000), '+15,000원');
  });
}

void _shortFormats() {
  test('한눈용 표기', () {
    expect(manShort(2300000), '230만');
    expect(manShort(45000), '4.5만');
    expect(manShort(-300000), '−30만');
    expect(manSigned(200000), '+20만');
    expect(manSigned(0), '0');
    expect(manRange(2300000, 3000000), '230만~300만');
    expect(manFull(123450000), '1억 2,345만');
    expect(manFull(-12500000), '−1,250만');
    expect(manFull(300000000), '3억');
    expect(manRange(500000, 500000), '50만');
  });
}
