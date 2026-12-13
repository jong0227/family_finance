import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ninedogs_core/ninedogs_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/auth_service.dart';
import '../data/finance_store.dart';
import '../data/shared/shared_household_store.dart';
import '../domain/assets.dart';
import '../domain/cash_check.dart';
import '../domain/diagnosis.dart';
import '../domain/finance_models.dart';
import '../domain/ledger.dart';
import '../domain/payday_forecast.dart';
import '../domain/plan_edit.dart';
import '../domain/tx_note.dart';

/// main() 에서 미리 열어 덮어쓴다.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError());

final authServiceProvider = Provider<AuthService>((ref) => AuthService());
final sharedStoreProvider = Provider<SharedHouseholdStore>((ref) => SharedHouseholdStore());

final userProvider = StreamProvider<User?>((ref) => ref.watch(authServiceProvider).changes);

/// 연결된 가구 id (기기에 기억). 없으면 초대 코드 입력 화면.
class HouseholdIdNotifier extends Notifier<String?> {
  static const _key = 'household_id_v1';

  @override
  String? build() => ref.watch(sharedPreferencesProvider).getString(_key);

  Future<void> set(String? id) async {
    final prefs = ref.read(sharedPreferencesProvider);
    id == null ? await prefs.remove(_key) : await prefs.setString(_key, id);
    state = id;
  }
}

final householdIdProvider = NotifierProvider<HouseholdIdNotifier, String?>(HouseholdIdNotifier.new);

final subscriptionsProvider = StreamProvider<List<Subscription>>((ref) {
  final id = ref.watch(householdIdProvider);
  if (id == null) return Stream.value(const []);
  return ref.watch(sharedStoreProvider).watchSubscriptions(id);
});

final peopleProvider = StreamProvider<People>((ref) {
  final id = ref.watch(householdIdProvider);
  if (id == null) return Stream.value(People.defaults);
  return ref.watch(sharedStoreProvider).watchPeople(id);
});

/// 가구 초대 코드 (더보기에서 배우자에게 알려줄 때).
final inviteCodeProvider = FutureProvider<String?>((ref) {
  final id = ref.watch(householdIdProvider);
  if (id == null) return Future.value(null);
  return ref.watch(sharedStoreProvider).inviteCodeOf(id);
});

final financeStoreProvider = Provider<FinanceStore>((ref) => FinanceStore());

final monthsProvider = StreamProvider<List<MonthAgg>>((ref) {
  final id = ref.watch(householdIdProvider);
  if (id == null) return Stream.value(const []);
  return ref.watch(financeStoreProvider).watchMonths(id);
});

final planProvider = StreamProvider<Plan?>((ref) {
  final id = ref.watch(householdIdProvider);
  if (id == null) return Stream.value(null);
  return ref.watch(financeStoreProvider).watchPlan(id);
});

/// 화면에서 고른 달. null 이면 데이터가 있는 가장 최근 달.
class SelectedMonthNotifier extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String month) => state = month;
}

final selectedMonthProvider = NotifierProvider<SelectedMonthNotifier, String?>(SelectedMonthNotifier.new);

/// 실제로 보여줄 달 (고른 달, 없으면 최근 달).
final currentMonthProvider = Provider<String?>((ref) {
  final picked = ref.watch(selectedMonthProvider);
  if (picked != null) return picked;
  final months = ref.watch(monthsProvider).value ?? const [];
  return months.isEmpty ? null : months.last.month;
});

final livingTxProvider = StreamProvider.family<List<Tx>, String>((ref, group) {
  final id = ref.watch(householdIdProvider);
  if (id == null) return Stream.value(const []);
  return ref.watch(financeStoreProvider).watchLiving(id, group);
});

final transactionsProvider = StreamProvider.family<List<Tx>, String>((ref, month) {
  final id = ref.watch(householdIdProvider);
  if (id == null) return Stream.value(const []);
  return ref.watch(financeStoreProvider).watchTransactions(id, month);
});

/// 진단 결과 (계획 + 완전한 달 최근 6개월). 계획이 없으면 null.
final diagnosisProvider = Provider<DiagnosisResult?>((ref) {
  final plan = ref.watch(planProvider).value;
  final months = ref.watch(monthsProvider).value;
  if (plan == null || months == null) return null;
  return diagnose(plan: plan, months: months);
});

/// 아이별 지출에서 고른 항목(계획 분류 `c:…`, 생활비 구성 `p:…`) — 기기에 기억. 처음엔 비어 있다.
class KidCategoriesNotifier extends Notifier<Set<String>> {
  static const _key = 'kid_selection_v2';

  @override
  Set<String> build() => ref.watch(sharedPreferencesProvider).getStringList(_key)?.toSet() ?? const {};

  Future<void> set(Set<String> value) async {
    state = value;
    await ref.read(sharedPreferencesProvider).setStringList(_key, value.toList());
  }
}

final kidCategoriesProvider = NotifierProvider<KidCategoriesNotifier, Set<String>>(KidCategoriesNotifier.new);

/// 생활비 묶음 전체의 거래(구성별 월 지출용). 묶음마다 이미 구독 중인 [livingTxProvider] 를 모은다.
final allLivingTxProvider = Provider<List<Tx>>(
  (ref) => [for (final g in livingGroups) ...(ref.watch(livingTxProvider(g)).value ?? const <Tx>[])],
);

final accountsProvider = StreamProvider<List<AccountRef>>((ref) {
  final id = ref.watch(householdIdProvider);
  if (id == null) return Stream.value(const []);
  return ref.watch(financeStoreProvider).watchAccounts(id);
});

/// 서버에서 본 가장 높은 계약 버전. 이 앱(kContractVersion)보다 높으면 구독 쓰기를 막는다.
final contractVersionProvider = StreamProvider<int>((ref) {
  final id = ref.watch(householdIdProvider);
  if (id == null) return Stream.value(kContractVersion);
  return ref.watch(sharedStoreProvider).watchContractVersion(id);
});

/// 구독 읽기 전용 여부(더 새로운 계약 버전이 서버에 있음).
final subscriptionsReadOnlyProvider = Provider<bool>(
  (ref) => (ref.watch(contractVersionProvider).value ?? kContractVersion) > kContractVersion,
);

/// 계획 편집 동작 — 화면은 이것만 부른다(data 를 직접 import 하지 않음).
class PlanActions {
  PlanActions(this._ref);
  final Ref _ref;

  Future<void> _edit(PlanTransform t) {
    final hid = _ref.read(householdIdProvider);
    if (hid == null) throw const PlanEditError('가구가 연결돼 있지 않아요');
    return _ref.read(financeStoreProvider).editPlan(hid, t, by: _ref.read(userProvider).value?.uid);
  }

  Future<void> update(String itemId, PlanItemFields f) => _edit((d) => updatePlanItem(d, itemId, f));

  Future<void> add(String group, String category, String name, PlanItemFields f) {
    final id = newPlanItemId();
    return _edit((d) => addPlanItem(d, group: group, category: category, name: name, fields: f, newId: id));
  }

  Future<void> delete(String itemId) => _edit((d) => deletePlanItem(d, itemId));
}

final planActionsProvider = Provider<PlanActions>(PlanActions.new);

/// 구독 쓰기 동작. 계약 버전이 높으면 [ContractTooNewException].
class SubscriptionActions {
  SubscriptionActions(this._ref);
  final Ref _ref;

  String _hid() => _ref.read(householdIdProvider) ?? (throw StateError('가구가 연결돼 있지 않아요'));

  Future<void> save(Subscription s) => _ref.read(sharedStoreProvider).saveSubscription(_hid(), s);
  Future<void> delete(String id) => _ref.read(sharedStoreProvider).deleteSubscription(_hid(), id);
}

final subscriptionActionsProvider = Provider<SubscriptionActions>(SubscriptionActions.new);

/// 결제일 현금 점검 입력(월별, 부부 실시간 공유).
final cashCheckInputProvider = StreamProvider.family<CashCheckInput, String>((ref, month) {
  final id = ref.watch(householdIdProvider);
  if (id == null) return Stream.value(const CashCheckInput());
  return ref.watch(financeStoreProvider).watchCashCheck(id, month);
});

/// 현금 점검 입력·거래 메모 쓰기 — 화면은 이것만 부른다.
class FinanceNoteActions {
  FinanceNoteActions(this._ref);
  final Ref _ref;

  String _hid() => _ref.read(householdIdProvider) ?? (throw StateError('가구가 연결돼 있지 않아요'));
  String? get _uid => _ref.read(userProvider).value?.uid;

  /// 내 uid (메모 작성자 표시용: 나 / 배우자).
  String? get myUid => _uid;

  Future<void> setBalance(String month, String accountId, int? balance) =>
      _ref.read(financeStoreProvider).setCashBalance(_hid(), month, accountId, balance, by: _uid);

  Future<void> setExcluded(String month, String accountId, bool excluded) =>
      _ref.read(financeStoreProvider).setCashExcluded(_hid(), month, accountId, excluded, by: _uid);

  /// 월급날 예상 한 줄의 실제 금액 확정(null = 추정으로 되돌리기).
  Future<void> confirmPayday(String month, String lineId, int? amount) =>
      _ref.read(financeStoreProvider).confirmPaydayLine(_hid(), month, lineId, amount, by: _uid);

  Future<void> saveNote(String txKey, String note, List<String> tags) =>
      _ref.read(financeStoreProvider).setTxNote(_hid(), txKey, notePayload(note: note, tags: tags, by: _uid));
}

final financeNoteActionsProvider = Provider<FinanceNoteActions>(FinanceNoteActions.new);

/// 현금 점검 결과 (선택한 달 기준). 계획이 없으면 null.
final cashCheckProvider = Provider.family<CashCheckResult?, String>((ref, month) {
  final plan = ref.watch(planProvider).value;
  if (plan == null) return null;
  final input = ref.watch(cashCheckInputProvider(month)).value ?? const CashCheckInput();
  final names = {for (final a in ref.watch(accountsProvider).value ?? const <AccountRef>[]) a.id: a.name};
  return computeCashCheck(
    month: month,
    plan: plan,
    balances: input.balances,
    excluded: input.excluded,
    accountNames: names,
    cards: {for (final c in ref.watch(cardsProvider).value ?? const <CardRef>[]) c.id: c},
  );
});

final cardsProvider = StreamProvider<List<CardRef>>((ref) {
  final id = ref.watch(householdIdProvider);
  if (id == null) return Stream.value(const []);
  return ref.watch(financeStoreProvider).watchCards(id);
});

/// 가장 최근 월급날 예상 문서(없으면 null). 부부가 실시간으로 같이 본다.
final paydayProvider = StreamProvider<PaydayDoc?>((ref) {
  final id = ref.watch(householdIdProvider);
  if (id == null) return Stream.value(null);
  return ref.watch(financeStoreProvider).watchPayday(id);
});

/// 자산 스냅샷(최근 13개, 오래된 것부터).
final assetsProvider = StreamProvider<List<AssetSnapshot>>((ref) {
  final id = ref.watch(householdIdProvider);
  if (id == null) return Stream.value(const []);
  return ref.watch(financeStoreProvider).watchAssets(id);
});

/// 통장·카드·대출·할부 장부 — 읽기 전용 스트림(지움 표시 제외). 카드는 숨김까지 포함한 원본.
final ledgerAccountsProvider = StreamProvider<List<LedgerAccount>>((ref) {
  final id = ref.watch(householdIdProvider);
  if (id == null) return Stream.value(const []);
  return ref.watch(financeStoreProvider).watchLedgerAccounts(id);
});

final ledgerAllCardsProvider = StreamProvider<List<LedgerCard>>((ref) {
  final id = ref.watch(householdIdProvider);
  if (id == null) return Stream.value(const []);
  return ref.watch(financeStoreProvider).watchLedgerCards(id);
});

/// 장부 화면에 보이는 카드(숨김 제외).
final ledgerCardsProvider = Provider<AsyncValue<List<LedgerCard>>>(
  (ref) => ref
      .watch(ledgerAllCardsProvider)
      .whenData(
        (l) => [
          for (final c in l)
            if (!c.hidden) c,
        ],
      ),
);

final ledgerLoansProvider = StreamProvider<List<LedgerLoan>>((ref) {
  final id = ref.watch(householdIdProvider);
  if (id == null) return Stream.value(const []);
  return ref.watch(financeStoreProvider).watchLedgerLoans(id);
});

final installmentsProvider = StreamProvider<List<Installment>>((ref) {
  final id = ref.watch(householdIdProvider);
  if (id == null) return Stream.value(const []);
  return ref.watch(financeStoreProvider).watchInstallments(id);
});

/// 할부 진행을 셀 기준 날짜(테스트에서 덮어쓴다).
final ledgerTodayProvider = Provider<DateTime>((ref) => DateTime.now());

/// 통장·카드 `inUse` 쓰기 — 화면은 이것만 부른다. 실패하면 예외를 던지고 화면이 스낵바로 알린다.
class LedgerActions {
  LedgerActions(this._ref);
  final Ref _ref;

  String _hid() => _ref.read(householdIdProvider) ?? (throw StateError('가구가 연결돼 있지 않아요'));

  Future<void> setAccountInUse(String accountId, bool? inUse) =>
      _ref.read(financeStoreProvider).setAccountInUse(_hid(), accountId, inUse);

  Future<void> setCardInUse(String cardId, bool? inUse) =>
      _ref.read(financeStoreProvider).setCardInUse(_hid(), cardId, inUse);
}

final ledgerActionsProvider = Provider<LedgerActions>(LedgerActions.new);
