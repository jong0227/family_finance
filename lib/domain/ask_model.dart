/// 물어보기: 모델 두 개와 사용량·비용 계산. Flutter·Firebase·네트워크를 모른다.
library;

/// 고를 수 있는 모델. [id] 는 API 에 그대로 보내는 문자열이다.
/// 가격은 100만 토큰당 달러(입력·출력·캐시 쓰기·캐시 읽기).
enum AskModel {
  sonnet('claude-sonnet-5-5', '빠르게', input: 2.00, output: 10.00, cacheWrite: 2.50, cacheRead: 0.10),
  opus('claude-opus-5-5', '꼼꼼하게', input: 4.00, output: 20.00, cacheWrite: 5.00, cacheRead: 0.20);

  const AskModel(
    this.id,
    this.label, {
    required this.input,
    required this.output,
    required this.cacheWrite,
    required this.cacheRead,
  });

  final String id, label;
  final double input, output, cacheWrite, cacheRead;

  static AskModel fromId(String? id) => AskModel.values.firstWhere((m) => m.id == id, orElse: () => AskModel.sonnet);
}

int _count(Object? v) => v is num && v.isFinite && v >= 0 ? v.toInt() : 0;

/// 한 질문(여러 번 호출)에서 쓴 토큰 합계.
class AskUsage {
  const AskUsage({this.input = 0, this.cacheWrite = 0, this.cacheRead = 0, this.output = 0});

  static const zero = AskUsage();

  final int input, cacheWrite, cacheRead, output;

  /// 응답의 `usage` 객체. 모르는 필드는 무시하고, 없거나 이상한 값은 0.
  factory AskUsage.fromJson(Object? json) {
    if (json is! Map) return zero;
    return AskUsage(
      input: _count(json['input_tokens']),
      cacheWrite: _count(json['cache_creation_input_tokens']),
      cacheRead: _count(json['cache_read_input_tokens']),
      output: _count(json['output_tokens']),
    );
  }

  AskUsage operator +(AskUsage o) => AskUsage(
    input: input + o.input,
    cacheWrite: cacheWrite + o.cacheWrite,
    cacheRead: cacheRead + o.cacheRead,
    output: output + o.output,
  );

  /// 추정 비용(달러).
  double costUsd(AskModel m) =>
      (input * m.input + cacheWrite * m.cacheWrite + cacheRead * m.cacheRead + output * m.output) / 1000000;
}

/// `약 $0.03`. 1센트 미만은 `약 $0.01 미만`.
String costLabel(double usd) => usd < 0.005 ? '약 \$0.01 미만' : '약 \$${usd.toStringAsFixed(2)}';

/// 오류 종류(화면이 단추를 달지 정할 때 쓴다).
enum ClaudeErrorKind { noKey, badKey, billing, rateLimit, busy, network, badRequest, other }
