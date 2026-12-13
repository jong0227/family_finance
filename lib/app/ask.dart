import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/api_key_store.dart';
import '../data/claude_client.dart';
import '../domain/ask_context.dart';
import '../domain/ask_model.dart';
import '../domain/ask_tools.dart';
import '../domain/assets.dart';
import '../domain/finance_models.dart';
import '../domain/ledger.dart';
import '../domain/payday_forecast.dart';
import 'session.dart';

/// 물어보기 — 키 보관·모델 선택·이번 달 비용·대화. 화면은 이 파일만 부른다(data 를 직접 import 하지 않음).

final apiKeyStoreProvider = Provider<ApiKeyStore>((ref) => SecureApiKeyStore());

final claudeClientProvider = Provider<ClaudeClient>((ref) {
  final c = ClaudeClient();
  ref.onDispose(c.close);
  return c;
});

/// 지금 시각(테스트에서 덮어쓴다).
final askNowProvider = Provider<DateTime>((ref) => DateTime.now());

/// 자료를 기다리는 최대 시간.
final askLoadTimeoutProvider = Provider<Duration>((ref) => const Duration(seconds: 8));

/// 키 검사: 비어 있지 않고 공백 없는 보이는 ASCII 만. 틀리면 null.
String? cleanApiKey(String raw) {
  final k = raw.trim();
  return RegExp(r'^[\x21-\x7E]+$').hasMatch(k) ? k : null;
}

/// 저장된 키의 끝 4자리(화면에 보이는 건 이것뿐). 키가 없으면 null.
String keySuffix(String key) => key.length <= 4 ? key : key.substring(key.length - 4);

class ApiKeyNotifier extends AsyncNotifier<String?> {
  @override
  Future<String?> build() async {
    final k = await ref.read(apiKeyStoreProvider).read();
    return k == null ? null : keySuffix(k);
  }

  /// 저장하고 끝 4자리를 돌려준다. 못 쓰는 키면 [ApiKeyStoreException].
  Future<void> save(String raw) async {
    final k = cleanApiKey(raw);
    if (k == null) throw const ApiKeyStoreException('키에 공백이나 한글이 들어 있어요');
    await ref.read(apiKeyStoreProvider).write(k);
    state = AsyncData(keySuffix(k));
  }

  Future<void> clear() async {
    await ref.read(apiKeyStoreProvider).delete();
    state = const AsyncData(null);
  }
}

final apiKeyProvider = AsyncNotifierProvider<ApiKeyNotifier, String?>(ApiKeyNotifier.new);

class AskModelNotifier extends Notifier<AskModel> {
  static const _key = 'ask_model_v1';
  @override
  AskModel build() => AskModel.fromId(ref.watch(sharedPreferencesProvider).getString(_key));

  /// 모델을 바꾸면 새 대화가 시작된다.
  Future<void> set(AskModel m) async {
    if (m == state) return;
    state = m;
    await ref.read(sharedPreferencesProvider).setString(_key, m.id);
    ref.read(askControllerProvider.notifier).newConversation();
  }
}

final askModelProvider = NotifierProvider<AskModelNotifier, AskModel>(AskModelNotifier.new);

/// 이번 달 추정 비용(달러). 이 폰에서만, 달(`YYYY-MM`)별로 쌓는다.
class AskCostNotifier extends Notifier<double> {
  static String _key(DateTime now) => 'ask_cost_v1_${ymOfDate(now)}';

  @override
  double build() => ref.watch(sharedPreferencesProvider).getDouble(_key(ref.read(askNowProvider))) ?? 0;

  Future<void> add(double usd) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final k = _key(ref.read(askNowProvider));
    final v = (prefs.getDouble(k) ?? 0) + usd;
    state = v;
    await prefs.setDouble(k, v);
  }
}

final askCostProvider = NotifierProvider<AskCostNotifier, double>(AskCostNotifier.new);

final askSuggestionsProvider = Provider<List<String>>((ref) => askSuggestions(ref.watch(paydayProvider).value));

enum ChatRole { question, answer, error }

class ChatEntry {
  const ChatEntry(this.role, this.text, {this.meta, this.errorKind});
  final ChatRole role;
  final String text;

  /// 답 밑 작은 줄(비용·잘림).
  final String? meta;
  final ClaudeErrorKind? errorKind;
}

class AskState {
  const AskState({this.entries = const [], this.busy = false});
  final List<ChatEntry> entries;
  final bool busy;
}

class AskController extends Notifier<AskState> {
  ClaudeConversation? _conv;
  DateTime? _today;
  AskModel? _convModel;

  @override
  AskState build() => const AskState();

  void newConversation() {
    if (state.busy) return;
    _conv = null;
    _today = null;
    state = const AskState();
  }

  Future<void> ask(String raw) async {
    final q = raw.trim();
    if (q.isEmpty || state.busy) return;
    state = AskState(entries: [...state.entries, ChatEntry(ChatRole.question, q)], busy: true);
    try {
      final key = await ref.read(apiKeyStoreProvider).read();
      if (key == null) throw const ClaudeException(ClaudeErrorKind.noKey, '먼저 API 키를 넣어 주세요');
      final model = ref.read(askModelProvider);
      if (_conv == null || _convModel != model) {
        _convModel = model;
        _conv = await _start(model);
      }
      final a = await _conv!.ask(q, apiKey: key, runTool: _runTool);
      final cost = a.usage.costUsd(model);
      await ref.read(askCostProvider.notifier).add(cost);
      _finish(ChatEntry(ChatRole.answer, a.text, meta: [costLabel(cost), ?a.notice].join(' · ')));
    } on ClaudeException catch (e) {
      _finish(ChatEntry(ChatRole.error, e.message, errorKind: e.kind));
    } catch (_) {
      _finish(const ChatEntry(ChatRole.error, '문제가 생겼어요. 다시 물어봐 주세요', errorKind: ClaudeErrorKind.other));
    }
  }

  void _finish(ChatEntry e) {
    if (!ref.mounted) return;
    state = AskState(entries: [...state.entries, e]);
  }

  /// 대화를 시작할 때 자료를 한 번 찍어 둔다(대화 내내 같은 지시문·자료).
  Future<ClaudeConversation> _start(AskModel model) async {
    final today = ref.read(askNowProvider);
    _today = today;
    final s = await _loadSources(today);
    final ctx = buildAskContext(s);
    return ClaudeConversation(
      client: ref.read(claudeClientProvider),
      model: model,
      system: buildSystemPrompt(ctx),
      tools: [searchTransactionsTool()],
    );
  }

  Future<T?> _first<T extends Object?>(StreamProvider<T> p, Duration timeout) async {
    final cur = ref.read(p);
    if (cur.hasValue) return cur.value;
    try {
      return await ref.read(p.future).timeout(timeout);
    } catch (_) {
      return ref.read(p).value;
    }
  }

  Future<AskSources> _loadSources(DateTime today) async {
    final t = ref.read(askLoadTimeoutProvider);
    final r = await Future.wait<Object?>([
      _first<PaydayDoc?>(paydayProvider, t),
      _first(monthsProvider, t),
      _first<Plan?>(planProvider, t),
      _first(assetsProvider, t),
      _first(ledgerAccountsProvider, t),
      _first(ledgerAllCardsProvider, t),
      _first(ledgerLoansProvider, t),
      _first(installmentsProvider, t),
    ]);
    return AskSources(
      today: today,
      payday: r[0] as PaydayDoc?,
      months: (r[1] as List<MonthAgg>?) ?? const [],
      plan: r[2] as Plan?,
      assets: (r[3] as List<AssetSnapshot>?) ?? const [],
      accounts: (r[4] as List<LedgerAccount>?) ?? const [],
      cards: (r[5] as List<LedgerCard>?) ?? const [],
      loans: (r[6] as List<LedgerLoan>?) ?? const [],
      installments: (r[7] as List<Installment>?) ?? const [],
    );
  }

  Future<ToolOutcome> _runTool(String name, Map<String, Object?> input) async {
    if (name != searchTransactionsName) return const ToolOutcome('모르는 도구예요', isError: true);
    try {
      final q = parseTxQuery(input, _today ?? ref.read(askNowProvider));
      final txs = <Tx>[];
      for (final m in txQueryMonths(q)) {
        txs.addAll(await ref.read(transactionsProvider(m).future).timeout(const Duration(seconds: 20)));
      }
      return ToolOutcome(jsonEncode(searchTransactions(q, txs)));
    } on ToolInputError catch (e) {
      return ToolOutcome(e.message, isError: true);
    } catch (_) {
      return const ToolOutcome('거래를 읽지 못했어요', isError: true);
    }
  }
}

final askControllerProvider = NotifierProvider<AskController, AskState>(AskController.new);
