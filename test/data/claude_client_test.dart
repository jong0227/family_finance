import 'dart:async';
import 'dart:convert';

import 'package:family_finance/data/claude_client.dart';
import 'package:family_finance/domain/ask_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _key = 'test-key';

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, Object?> _msg(
  List<Object?> content, {
  String stop = 'end_turn',
  Map<String, Object?> usage = const {'input_tokens': 10, 'output_tokens': 5},
}) => {'type': 'message', 'role': 'assistant', 'content': content, 'stop_reason': stop, 'usage': usage};

Map<String, Object?> _text(String t) => {'type': 'text', 'text': t};
Map<String, Object?> _use(String id, [Map<String, Object?> input = const {}]) => {
  'type': 'tool_use',
  'id': id,
  'name': 'search_transactions',
  'input': input,
};

class _Rig {
  _Rig(this.responses) {
    client = ClaudeClient(
      httpClient: MockClient((req) async {
        requests.add(req);
        bodies.add(jsonDecode(utf8.decode(req.bodyBytes)) as Map<String, Object?>);
        final r = responses.removeAt(0);
        if (r is Function) return await r() as http.Response;
        return r as http.Response;
      }),
      retryDelay: Duration.zero,
    );
  }
  final List<Object> responses;
  final requests = <http.Request>[];
  final bodies = <Map<String, Object?>>[];
  late final ClaudeClient client;

  ClaudeConversation conv({AskModel model = AskModel.sonnet}) => ClaudeConversation(
    client: client,
    model: model,
    system: 'SYS',
    tools: [
      {'name': 'search_transactions'},
    ],
  );
}

Future<ToolOutcome> _ok(String name, Map<String, Object?> input) async => ToolOutcome('{"count":1}');

Future<ClaudeException> _fails(Future<Object?> f) async {
  try {
    await f;
  } on ClaudeException catch (e) {
    return e;
  }
  fail('예외가 나야 한다');
}

void main() {
  test('요청 머리글과 본문 모양', () async {
    final rig = _Rig([
      _json(_msg([_text('안녕하세요')])),
    ]);
    final a = await rig.conv().ask('질문', apiKey: _key, runTool: _ok);
    expect(a.text, '안녕하세요');
    final r = rig.requests.single;
    expect(r.method, 'POST');
    expect(r.url.toString(), 'https://api.anthropic.com/v1/messages');
    expect(r.headers['x-api-key'], _key);
    expect(r.headers['anthropic-version'], '2026-10-21');
    expect(r.headers['anthropic-beta'], 'server-side-fallback-2026-07-01');
    expect(r.headers['content-type'], startsWith('application/json'));
    final b = rig.bodies.single;
    expect(b['model'], 'claude-sonnet-5-5');
    expect(b['max_tokens'], 16000);
    expect(b['system'], [
      {
        'type': 'text',
        'text': 'SYS',
        'cache_control': {'type': 'ephemeral'},
      },
    ]);
    expect(b['cache_control'], {'type': 'ephemeral'});
    expect(b['output_config'], {'effort': 'low'});
    expect(b['fallbacks'], 'default');
    expect(b.containsKey('stream'), isFalse);
    for (final k in ['temperature', 'top_p', 'top_k', 'thinking', 'tool_choice']) {
      expect(b.containsKey(k), isFalse, reason: k);
    }
    expect(b['messages'], [
      {'role': 'user', 'content': '질문'},
    ]);
  });

  test('모델 문자열', () async {
    final rig = _Rig([
      _json(_msg([_text('a')])),
    ]);
    await rig.conv(model: AskModel.opus).ask('q', apiKey: _key, runTool: _ok);
    expect(rig.bodies.single['model'], 'claude-opus-5-5');
  });

  test('도구 반복: 받은 content 를 그대로(모르는 블록·thinking 포함) 보내고 병렬 호출은 한 user 메시지', () async {
    final first = <Object?>[
      {'type': 'thinking', 'thinking': '음…', 'signature': 'sig=='},
      {
        'type': 'brand_new_block',
        'x': 1,
        'nested': {
          'a': [1, 2],
        },
      },
      _text('찾아볼게요'),
      _use('t1', {'keyword': '가'}),
      _use('t2', {'keyword': '나'}),
    ];
    final rig = _Rig([
      _json(_msg(first, stop: 'tool_use', usage: {'input_tokens': 100, 'output_tokens': 20})),
      _json(
        _msg(
          [_text('끝'), _text('이에요')],
          usage: {'input_tokens': 150, 'cache_read_input_tokens': 100, 'output_tokens': 7},
        ),
      ),
    ]);
    final seen = <String>[];
    final c = rig.conv();
    final a = await c.ask(
      'q',
      apiKey: _key,
      runTool: (n, i) async {
        seen.add('$n:${i['keyword']}');
        return i['keyword'] == '나' ? const ToolOutcome('bad', isError: true) : ToolOutcome('r${i['keyword']}');
      },
    );
    expect(seen, ['search_transactions:가', 'search_transactions:나']);
    final second = (rig.bodies[1]['messages']! as List);
    expect(second.length, 3);
    expect((second[1] as Map)['content'], first);
    final results = (second[2] as Map);
    expect(results['role'], 'user');
    expect(results['content'], [
      {'type': 'tool_result', 'tool_use_id': 't1', 'content': 'r가'},
      {'type': 'tool_result', 'tool_use_id': 't2', 'content': 'bad', 'is_error': true},
    ]);
    expect(a.text, '끝\n이에요');
    expect((a.usage.input, a.usage.cacheRead, a.usage.output), (250, 100, 27));
    // 마지막 답도 그대로 기록에 남는다.
    expect(c.history.length, 4);
    expect((c.history.last['content']! as List).length, 2);
  });

  test('도구가 예외를 던지면 is_error 로 돌려준다', () async {
    final rig = _Rig([
      _json(_msg([_use('t1')], stop: 'tool_use')),
      _json(_msg([_text('ok')])),
    ]);
    await rig.conv().ask('q', apiKey: _key, runTool: (n, i) async => throw StateError('boom $_key'));
    final res = ((rig.bodies[1]['messages']! as List).last as Map)['content']! as List;
    expect((res.single as Map)['is_error'], isTrue);
    expect(jsonEncode(res), isNot(contains(_key)));
  });

  test('도구 반복은 6번까지, 넘으면 실패하고 기록은 그대로', () async {
    final rig = _Rig([
      for (var i = 0; i < 8; i++) _json(_msg([_use('t$i')], stop: 'tool_use')),
    ]);
    final c = rig.conv();
    final e = await _fails(c.ask('q', apiKey: _key, runTool: _ok));
    expect(e.kind, ClaudeErrorKind.other);
    expect(rig.requests.length, 7);
    expect(c.history, isEmpty);
  });

  test('기록은 덧붙이기만: 두 번째 질문은 첫 질문·답 뒤에 붙는다', () async {
    final rig = _Rig([
      _json(_msg([_text('하나')])),
      _json(_msg([_text('둘')])),
    ]);
    final c = rig.conv();
    await c.ask('q1', apiKey: _key, runTool: _ok);
    await c.ask('q2', apiKey: _key, runTool: _ok);
    final m = rig.bodies[1]['messages']! as List;
    expect(m.map((e) => (e as Map)['role']).toList(), ['user', 'assistant', 'user']);
    expect((m[0] as Map)['content'], 'q1');
    expect(rig.bodies[1]['system'], rig.bodies[0]['system']);
    expect(rig.bodies[1]['tools'], rig.bodies[0]['tools']);
  });

  test('실패한 요청은 기록을 바꾸지 않아 다음 시도가 유효하다', () async {
    final rig = _Rig([
      _json(_msg([_text('하나')])),
      _json({
        'type': 'error',
        'error': {'type': 'rate_limit_error', 'message': 'x'},
      }, 429),
      _json(_msg([_use('t1')], stop: 'tool_use')),
      _json({
        'type': 'error',
        'error': {'type': 'invalid_request_error', 'message': 'x'},
      }, 400),
      _json(_msg([_text('셋')])),
    ]);
    final c = rig.conv();
    await c.ask('q1', apiKey: _key, runTool: _ok);
    final before = jsonEncode(c.history);
    expect((await _fails(c.ask('q2', apiKey: _key, runTool: _ok))).kind, ClaudeErrorKind.rateLimit);
    expect(jsonEncode(c.history), before);
    // 도구를 한 바퀴 돈 뒤에 실패해도 처음으로 돌아간다.
    expect((await _fails(c.ask('q3', apiKey: _key, runTool: _ok))).kind, ClaudeErrorKind.badRequest);
    expect(jsonEncode(c.history), before);
    await c.ask('q4', apiKey: _key, runTool: _ok);
    final m = rig.bodies.last['messages']! as List;
    expect(m.map((e) => (e as Map)['content']).whereType<String>().toList(), ['q1', 'q4']);
  });

  group('멈춘 이유', () {
    test('max_tokens: 글 + 잘림 안내', () async {
      final a = await _Rig([
        _json(_msg([_text('긴 답')], stop: 'max_tokens')),
      ]).conv().ask('q', apiKey: _key, runTool: _ok);
      expect(a.text, '긴 답');
      expect(a.notice, '답이 길어서 잘렸어요');
    });

    test('refusal', () async {
      final a = await _Rig([_json(_msg([], stop: 'refusal'))]).conv().ask('q', apiKey: _key, runTool: _ok);
      expect(a.text, '이 질문에는 답할 수 없어요');
    });

    test('도구 호출이 남은 채 끝나면(잘림) 실패, 기록 그대로', () async {
      final c = _Rig([
        _json(_msg([_use('t')], stop: 'max_tokens')),
      ]).conv();
      expect((await _fails(c.ask('q', apiKey: _key, runTool: _ok))).kind, ClaudeErrorKind.other);
      expect(c.history, isEmpty);
    });

    test('모르는 필드는 무시', () async {
      final body = _msg([_text('a')])..['unknown_field'] = {'x': 1};
      expect((await _Rig([_json(body)]).conv().ask('q', apiKey: _key, runTool: _ok)).text, 'a');
    });
  });

  group('오류 매핑', () {
    Future<ClaudeException> run(int status, [String? type]) => _fails(
      _Rig([
        _json({
          'type': 'error',
          'error': {'type': ?type, 'message': '무시되는 글 $_key'},
        }, status),
      ]).conv().ask('q', apiKey: _key, runTool: _ok),
    );

    test('401', () async {
      final e = await run(401, 'authentication_error');
      expect((e.kind, e.message), (ClaudeErrorKind.badKey, 'API 키가 맞지 않아요'));
    });
    test('402·403', () async {
      for (final s in [402, 403]) {
        final e = await run(s);
        expect((e.kind, e.message), (ClaudeErrorKind.billing, 'API 크레딧이나 권한을 확인해 주세요'));
      }
    });
    test('429', () async {
      final e = await run(429);
      expect((e.kind, e.message), (ClaudeErrorKind.rateLimit, '잠시 후 다시 물어봐 주세요'));
    });
    test('500·504·529 는 한 번 다시 해 보고 나서 바빠요', () async {
      for (final s in [500, 504, 529]) {
        final rig = _Rig([
          _json({
            'error': {'type': 'overloaded_error'},
          }, s),
          _json({
            'error': {'type': 'overloaded_error'},
          }, s),
        ]);
        final e = await _fails(rig.conv().ask('q', apiKey: _key, runTool: _ok));
        expect((e.kind, e.message), (ClaudeErrorKind.busy, 'Claude 서버가 바빠요'));
        expect(rig.requests.length, 2, reason: '$s');
      }
    });
    test('529 다음에 성공하면 그 답을 쓴다', () async {
      final rig = _Rig([
        _json({
          'error': {'type': 'overloaded_error'},
        }, 529),
        _json(_msg([_text('됐다')])),
      ]);
      expect((await rig.conv().ask('q', apiKey: _key, runTool: _ok)).text, '됐다');
      expect(rig.requests.length, 2);
    });
    test('401·429 는 다시 시도하지 않는다', () async {
      final rig = _Rig([
        _json({}, 429),
        _json(_msg([_text('x')])),
      ]);
      await _fails(rig.conv().ask('q', apiKey: _key, runTool: _ok));
      expect(rig.requests.length, 1);
    });
    test('그 밖의 400', () async {
      final e = await run(400, 'invalid_request_error');
      expect((e.kind, e.message), (ClaudeErrorKind.badRequest, '요청을 처리하지 못했어요 (코드 400)'));
    });
    test('모르는 상태는 error.type 으로, 그것도 모르면 코드와 함께', () async {
      expect((await run(418, 'rate_limit_error')).kind, ClaudeErrorKind.rateLimit);
      expect((await run(422)).message, '요청을 처리하지 못했어요 (코드 422)');
    });
    test('본문이 JSON 이 아니어도 상태로 가른다', () async {
      final rig = _Rig([http.Response('<html>', 401)]);
      expect((await _fails(rig.conv().ask('q', apiKey: _key, runTool: _ok))).kind, ClaudeErrorKind.badKey);
    });
    test('네트워크 오류·시간 초과', () async {
      for (final f in <Object>[
        () async => throw http.ClientException('연결 실패 $_key'),
        () async => throw TimeoutException('늦음 $_key'),
      ]) {
        final e = await _fails(_Rig([f]).conv().ask('q', apiKey: _key, runTool: _ok));
        expect((e.kind, e.message), (ClaudeErrorKind.network, '인터넷 연결을 확인해 주세요'));
      }
    });
    test('90초 안에 안 오면 네트워크 오류', () async {
      final client = ClaudeClient(
        httpClient: MockClient((r) => Completer<http.Response>().future),
        timeout: const Duration(milliseconds: 20),
      );
      final c = ClaudeConversation(client: client, model: AskModel.sonnet, system: 's', tools: const []);
      expect((await _fails(c.ask('q', apiKey: _key, runTool: _ok))).kind, ClaudeErrorKind.network);
      expect(const Duration(seconds: 90), ClaudeClient().timeout);
    });
    test('JSON 이 아닌 성공 응답', () async {
      final e = await _fails(_Rig([http.Response('nope', 200)]).conv().ask('q', apiKey: _key, runTool: _ok));
      expect(e.kind, ClaudeErrorKind.other);
    });
  });

  test('어떤 오류 글·예외 문자열에도 키가 없다', () async {
    final cases = <Object>[
      _json({
        'error': {'type': 'authentication_error', 'message': 'bad $_key'},
      }, 401),
      _json({
        'error': {'message': 'x $_key'},
      }, 400),
      _json({'error': {}}, 529),
      _json({'error': {}}, 529),
      () async => throw http.ClientException('x $_key'),
      http.Response(_key, 200),
    ];
    for (final r in cases) {
      final e = await _fails(_Rig([r]).conv().ask('q', apiKey: _key, runTool: _ok));
      expect(e.message, isNot(contains(_key)));
      expect(e.toString(), isNot(contains(_key)));
    }
  });
}
