/// 물어보기: Claude Messages API 를 HTTP 로 직접 부른다(Dart 공식 SDK 없음).
/// API 키는 헤더에만 쓰고 어떤 오류 글·예외에도 넣지 않는다. 오류는 HTTP 상태·`error.type` 으로만 가른다.
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/ask_context.dart' show Json;
import '../domain/ask_model.dart';

/// 화면에 그대로 보여 줄 수 있는 오류. [message] 에는 키도, 서버가 보낸 글도 들어 있지 않다.
class ClaudeException implements Exception {
  const ClaudeException(this.kind, this.message, {this.status});
  final ClaudeErrorKind kind;
  final String message;
  final int? status;

  @override
  String toString() => 'ClaudeException(${kind.name}, $message)';
}

/// 도구 한 번 실행 결과(Claude 에게 `tool_result` 로 돌려준다).
class ToolOutcome {
  const ToolOutcome(this.content, {this.isError = false});
  final String content;
  final bool isError;
}

typedef ToolRunner = Future<ToolOutcome> Function(String name, Json input);

class ClaudeAnswer {
  const ClaudeAnswer({required this.text, required this.usage, this.notice});
  final String text;

  /// 답 밑에 작게 붙일 말(잘림 등).
  final String? notice;
  final AskUsage usage;
}

class ClaudeClient {
  ClaudeClient({
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 90),
    this.retryDelay = const Duration(seconds: 2),
  }) : _http = httpClient ?? http.Client();

  final http.Client _http;
  final Duration timeout, retryDelay;

  static final endpoint = Uri.parse('https://api.anthropic.com/v1/messages');
  static const apiVersion = '2026-10-21';
  static const betaHeader = 'server-side-fallback-2026-07-01';
  static const maxTokens = 16000;

  void close() => _http.close();

  /// 요청 한 번. 500·504·529 는 2초쯤 뒤 한 번만 다시 시도한다. 성공하면 해석한 응답 본문.
  Future<Json> createMessage({
    required String apiKey,
    required AskModel model,
    required String system,
    required List<Json> tools,
    required List<Json> messages,
  }) async {
    final body = jsonEncode({
      'model': model.id,
      'max_tokens': maxTokens,
      'system': [
        {
          'type': 'text',
          'text': system,
          'cache_control': {'type': 'ephemeral'},
        },
      ],
      'cache_control': {'type': 'ephemeral'},
      'output_config': {'effort': 'low'},
      'fallbacks': 'default',
      'tools': tools,
      'messages': messages,
    });
    final headers = {
      'content-type': 'application/json',
      'x-api-key': apiKey,
      'anthropic-version': apiVersion,
      'anthropic-beta': betaHeader,
    };
    for (var attempt = 0; ; attempt++) {
      final http.Response res;
      try {
        res = await _http.post(endpoint, headers: headers, body: body).timeout(timeout);
      } catch (_) {
        // 예외 글에 키가 섞일 수 있어 버린다.
        throw const ClaudeException(ClaudeErrorKind.network, '인터넷 연결을 확인해 주세요');
      }
      final decoded = _decode(res);
      if (res.statusCode >= 200 && res.statusCode < 300) {
        if (decoded == null) throw const ClaudeException(ClaudeErrorKind.other, '응답을 읽지 못했어요');
        return decoded;
      }
      final err = mapError(res.statusCode, _errorType(decoded));
      if (attempt == 0 && err.kind == ClaudeErrorKind.busy) {
        await Future<void>.delayed(retryDelay);
        continue;
      }
      throw err;
    }
  }

  static Json? _decode(http.Response res) {
    try {
      final v = jsonDecode(utf8.decode(res.bodyBytes));
      return v is Map ? v.cast<String, Object?>() : null;
    } catch (_) {
      return null;
    }
  }

  static String? _errorType(Json? body) {
    final e = body?['error'];
    return e is Map && e['type'] is String ? e['type'] as String : null;
  }

  /// HTTP 상태(우선)와 `error.type` 으로 오류를 가른다. 메시지 글은 보지 않는다.
  static ClaudeException mapError(int status, String? type) {
    const bad = ClaudeException(ClaudeErrorKind.badKey, 'API 키가 맞지 않아요', status: 401);
    const billing = ClaudeException(ClaudeErrorKind.billing, 'API 크레딧이나 권한을 확인해 주세요');
    const rate = ClaudeException(ClaudeErrorKind.rateLimit, '잠시 후 다시 물어봐 주세요', status: 429);
    const busy = ClaudeException(ClaudeErrorKind.busy, 'Claude 서버가 바빠요');
    switch (status) {
      case 401:
        return bad;
      case 402:
      case 403:
        return ClaudeException(billing.kind, billing.message, status: status);
      case 429:
        return rate;
      case 500:
      case 504:
      case 529:
        return ClaudeException(busy.kind, busy.message, status: status);
    }
    switch (type) {
      case 'authentication_error':
        return bad;
      case 'permission_error':
      case 'billing_error':
        return ClaudeException(billing.kind, billing.message, status: status);
      case 'rate_limit_error':
        return rate;
      case 'overloaded_error':
      case 'api_error':
      case 'timeout_error':
        return ClaudeException(busy.kind, busy.message, status: status);
    }
    return ClaudeException(ClaudeErrorKind.badRequest, '요청을 처리하지 못했어요 (코드 $status)', status: status);
  }
}

/// 대화 하나. 기록은 덧붙이기만 한다 — 앞의 메시지·system·tools 는 바꾸지 않는다(캐시와 규칙 때문).
/// 요청이 실패하면 이번 질문의 흔적은 기록에 남지 않는다.
class ClaudeConversation {
  ClaudeConversation({
    required this.client,
    required this.model,
    required this.system,
    required this.tools,
    this.maxToolRounds = 6,
  });

  final ClaudeClient client;
  final AskModel model;
  final String system;
  final List<Json> tools;

  /// 도구를 돌려 주는 횟수의 상한(그 뒤에도 도구를 또 부르면 실패).
  final int maxToolRounds;

  List<Json> _history = const [];
  List<Json> get history => List.unmodifiable(_history);

  Future<ClaudeAnswer> ask(String question, {required String apiKey, required ToolRunner runTool}) async {
    final work = <Json>[
      ..._history,
      {'role': 'user', 'content': question},
    ];
    var usage = AskUsage.zero;
    for (var round = 0; ; round++) {
      final res = await client.createMessage(
        apiKey: apiKey,
        model: model,
        system: system,
        tools: tools,
        messages: work,
      );
      usage += AskUsage.fromJson(res['usage']);
      final content = res['content'];
      if (content is! List) throw const ClaudeException(ClaudeErrorKind.other, '응답을 읽지 못했어요');
      final stop = res['stop_reason'];
      // 받은 content 를 한 블록도 건드리지 않고 그대로 기록한다.
      work.add({'role': 'assistant', 'content': content});
      final toolUses = [
        for (final b in content)
          if (b is Map && b['type'] == 'tool_use') b.cast<String, Object?>(),
      ];
      if (stop == 'tool_use') {
        if (toolUses.isEmpty || round >= maxToolRounds) {
          throw const ClaudeException(ClaudeErrorKind.other, '답을 만들지 못했어요. 다시 물어봐 주세요');
        }
        final results = <Json>[];
        for (final use in toolUses) {
          results.add(await _runOne(use, runTool));
        }
        work.add({'role': 'user', 'content': results});
        continue;
      }
      if (toolUses.isNotEmpty) {
        throw const ClaudeException(ClaudeErrorKind.other, '답을 만들지 못했어요. 다시 물어봐 주세요');
      }
      final text = [
        for (final b in content)
          if (b is Map && b['type'] == 'text' && b['text'] is String) b['text'] as String,
      ].join('\n').trim();
      if (stop == 'refusal') {
        _history = work;
        return ClaudeAnswer(text: '이 질문에는 답할 수 없어요', usage: usage);
      }
      if (text.isEmpty) throw const ClaudeException(ClaudeErrorKind.other, '답을 받지 못했어요. 다시 물어봐 주세요');
      _history = work;
      return ClaudeAnswer(text: text, usage: usage, notice: stop == 'max_tokens' ? '답이 길어서 잘렸어요' : null);
    }
  }

  Future<Json> _runOne(Json use, ToolRunner runTool) async {
    final id = use['id'];
    final name = use['name'];
    final input = use['input'];
    ToolOutcome out;
    if (name is! String || input is! Map) {
      out = const ToolOutcome('도구 입력이 올바르지 않아요', isError: true);
    } else {
      try {
        out = await runTool(name, input.cast<String, Object?>());
      } catch (_) {
        out = const ToolOutcome('도구를 실행하지 못했어요', isError: true);
      }
    }
    return {'type': 'tool_result', 'tool_use_id': id, 'content': out.content, if (out.isError) 'is_error': true};
  }
}
