import 'dart:convert';

import 'package:family_finance/app/ask.dart';
import 'package:family_finance/app/session.dart';
import 'package:family_finance/core/design/theme.dart';
import 'package:family_finance/data/api_key_store.dart';
import 'package:family_finance/data/claude_client.dart';
import 'package:family_finance/domain/finance_models.dart';
import 'package:family_finance/domain/payday_forecast.dart';
import 'package:family_finance/features/ask/ask_entry.dart';
import 'package:family_finance/features/ask/ask_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeKeyStore implements ApiKeyStore {
  FakeKeyStore([this.key]);
  String? key;
  @override
  Future<String?> read() async => key;
  @override
  Future<void> write(String k) async => key = k;
  @override
  Future<void> delete() async => key = null;
}

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

Map<String, Object?> _answer(String t) => {
  'content': [
    {'type': 'text', 'text': t},
  ],
  'stop_reason': 'end_turn',
  'usage': {'input_tokens': 10000, 'output_tokens': 500},
};

PaydayDoc _payday() => parsePaydayDoc('2026-12', {
  'payDate': '2026-12-21',
  'lines': [
    {'id': 'a', 'name': '월급', 'type': 'in', 'low': 100000, 'high': 100000},
  ],
})!;

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  FakeKeyStore? store,
  http.Response Function(http.Request)? respond,
  Brightness brightness = Brightness.light,
  double scale = 1.0,
  Widget home = const AskScreen(),
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final overrides = <Override>[
    sharedPreferencesProvider.overrideWithValue(prefs),
    apiKeyStoreProvider.overrideWithValue(store ?? FakeKeyStore()),
    claudeClientProvider.overrideWithValue(
      ClaudeClient(
        httpClient: MockClient((r) async => (respond ?? (_) => _json(_answer('답이에요')))(r)),
        retryDelay: Duration.zero,
      ),
    ),
    askNowProvider.overrideWithValue(DateTime(2026, 12, 13)),
    paydayProvider.overrideWith((ref) => Stream.value(_payday())),
    monthsProvider.overrideWith((ref) => Stream.value(const <MonthAgg>[])),
    planProvider.overrideWith((ref) => Stream.value(null)),
    assetsProvider.overrideWith((ref) => Stream.value(const [])),
    ledgerAccountsProvider.overrideWith((ref) => Stream.value(const [])),
    ledgerAllCardsProvider.overrideWith((ref) => Stream.value(const [])),
    ledgerLoansProvider.overrideWith((ref) => Stream.value(const [])),
    installmentsProvider.overrideWith((ref) => Stream.value(const [])),
  ];
  final container = ProviderContainer(overrides: overrides);
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTheme(brightness),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  for (final b in Brightness.values) {
    for (final scale in [1.0, 1.3]) {
      group('폭 360 · $b · 글자 $scale배', () {
        testWidgets('키 없음: 안내와 키 칸', (tester) async {
          await _pump(tester, brightness: b, scale: scale);
          expect(tester.takeException(), isNull);
          expect(find.textContaining('앱이 우리 집 숫자를 보고 답해요'), findsOneWidget);
          expect(find.text('키는 이 폰에만 저장돼요'), findsOneWidget);
          expect(find.textContaining('Anthropic으로 전송돼요'), findsOneWidget);
          expect(find.textContaining('Claude 구독과 별개'), findsOneWidget);
          expect(find.textContaining('platform.claude.com'), findsOneWidget);
          final field = tester.widget<TextField>(find.byType(TextField));
          expect(field.obscureText, isTrue);
          expect(field.autocorrect, isFalse);
          expect(field.enableSuggestions, isFalse);
        });

        testWidgets('대화: 추천 질문 → 답 + 비용 줄, 오류는 키 단추', (tester) async {
          var call = 0;
          await _pump(
            tester,
            store: FakeKeyStore('test-key-abcd'),
            brightness: b,
            scale: scale,
            respond: (r) => ++call == 1
                ? _json(_answer('21일에는 약 10만 원 남아요'))
                : _json({
                    'error': {'type': 'authentication_error'},
                  }, 401),
          );
          expect(find.text('21일에 왜 모자라?'), findsOneWidget, reason: '결제일 문서의 날짜');
          await tester.tap(find.text('이번 달 뭐에 많이 썼어?'));
          await tester.pumpAndSettle();
          expect(find.text('이번 달 뭐에 많이 썼어?'), findsOneWidget);
          expect(find.text('21일에는 약 10만 원 남아요'), findsOneWidget);
          expect(find.textContaining('약 \$0.03'), findsOneWidget);
          expect(find.byType(SelectableText), findsOneWidget);
          await tester.enterText(find.byType(TextField), '또 질문');
          await tester.pump();
          await tester.tap(find.byIcon(Icons.arrow_upward));
          await tester.pumpAndSettle();
          expect(find.text('API 키가 맞지 않아요'), findsOneWidget);
          await tester.tap(find.text('키 설정으로 가기'));
          await tester.pumpAndSettle();
          expect(find.text('저장됨 · 끝 abcd'), findsNothing, reason: '바로 키 입력칸이 열린다');
          expect(find.text('Claude API 키'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      });
    }
  }

  testWidgets('키 저장: 끝 4자리만 보이고, SharedPreferences 에는 없다', (tester) async {
    final store = FakeKeyStore();
    final c = await _pump(tester, store: store);
    await tester.enterText(find.byType(TextField), 'test-key-wxyz');
    await tester.pump();
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(store.key, 'test-key-wxyz');
    expect(find.textContaining('test-key'), findsNothing);
    expect(find.byType(TextField), findsOneWidget, reason: '채팅 입력칸');
    expect(
      c
          .read(sharedPreferencesProvider)
          .getKeys()
          .any((k) => (c.read(sharedPreferencesProvider).get(k)).toString().contains('test-key')),
      isFalse,
    );
    await tester.tap(find.byTooltip('설정'));
    await tester.pumpAndSettle();
    expect(find.text('저장됨 · 끝 wxyz'), findsOneWidget);
    expect(find.textContaining('이번 달 사용액 (추정)'), findsOneWidget);
    await tester.tap(find.text('지우기'));
    await tester.pumpAndSettle();
    expect(store.key, isNull);
  });

  testWidgets('공백이 든 키는 거절하고 키 글자를 보여 주지 않는다', (tester) async {
    final store = FakeKeyStore();
    await _pump(tester, store: store);
    await tester.enterText(find.byType(TextField), 'test key 한글');
    await tester.pump();
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(store.key, isNull);
    expect(find.textContaining('키를 저장하지 못했어요'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(Scaffold),
        matching: find.byWidgetPredicate((w) => w is Text && (w.data ?? '').contains('한글')),
      ),
      findsNothing,
    );
  });

  testWidgets('모델을 바꾸면 새 대화, 기록은 비워진다', (tester) async {
    final bodies = <Map<String, Object?>>[];
    final c = await _pump(
      tester,
      store: FakeKeyStore('test-key-abcd'),
      respond: (r) {
        bodies.add(jsonDecode(r.body) as Map<String, Object?>);
        return _json(_answer('답'));
      },
    );
    await tester.tap(find.text('할부는 언제 끝나?'));
    await tester.pumpAndSettle();
    expect(c.read(askControllerProvider).entries.length, 2);
    await tester.tap(find.byTooltip('설정'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('꼼꼼하게'));
    await tester.pumpAndSettle();
    expect(c.read(askModelProvider).id, 'claude-opus-5-5');
    expect(c.read(askControllerProvider).entries, isEmpty);
    expect(c.read(sharedPreferencesProvider).getString('ask_model_v1'), 'claude-opus-5-5');
    expect(c.read(askCostProvider), greaterThan(0));
  });

  testWidgets('이번 달 화면의 입력처럼 생긴 줄을 누르면 물어보기가 열린다', (tester) async {
    await _pump(
      tester,
      home: const Scaffold(body: AskEntryCard()),
      store: FakeKeyStore('test-key-abcd'),
    );
    expect(find.text('예: 이번 주말에 20만 원 써도 돼?'), findsOneWidget);
    await tester.tap(find.byType(AskEntryCard));
    await tester.pumpAndSettle();
    expect(find.text('물어보기'), findsWidgets);
    expect(find.text('이번 달 뭐에 많이 썼어?'), findsOneWidget);
  });
}
