import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/session.dart';
import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import '../../core/format/won.dart';
import '../../domain/finance_models.dart';
import '../../domain/pace.dart';
import '../../domain/payday_forecast.dart';
import '../checkup/assets_screen.dart';
import '../ask/ask_entry.dart';
import '../checkup/payday_card.dart';
import '../trends/living_detail_screen.dart';

/// 이번 달 — 달 넘기기 · 결제일 · 생활비 링 · 많이 쓴 곳 · 순자산. "무엇에 많이 썼나"가 핵심.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  /// "많이 쓴 곳"에서 고른 분류(포커스). null 이면 전체.
  String? _focus;
  bool _showAll = false;

  static const _topCount = 5;

  @override
  Widget build(BuildContext context) {
    final months = ref.watch(monthsProvider);
    final plan = ref.watch(planProvider).value;
    final current = ref.watch(currentMonthProvider);
    final payday = ref.watch(paydayProvider).value;
    final assets = latestAssetSummary(ref.watch(assetsProvider).value ?? const []);
    final p = context.palette;

    return months.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('불러오지 못했어요\n$e', textAlign: TextAlign.center)),
      data: (list) {
        if (list.isEmpty || current == null) {
          return const Center(child: Text('아직 가계 데이터가 없어요'));
        }
        final m = list.firstWhere((x) => x.month == current, orElse: () => list.last);
        final cats = m.byCategoryRegular.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
        final shownCats = _showAll ? cats : cats.take(_topCount).toList();
        final top = cats.isEmpty ? 1 : cats.first.value;
        final today = DateTime.now();

        return ListView(
          padding: const EdgeInsets.only(bottom: AppGap.xl),
          children: [
            MonthSwitcher(
              month: m.month,
              months: [for (final x in list) x.month],
              onChanged: ref.read(selectedMonthProvider.notifier).set,
              note: m.partial ? '${m.coveredUntil?.substring(8) ?? ''}일까지' : null,
            ),
            if (payday != null && showPaydayCard(payday, today)) PaydayCard(doc: payday, today: today),
            const AskEntryCard(),
            LivingCard(month: m, livingPlan: plan?.livingPlan ?? const {}, planTotal: plan?.livingPlanTotal ?? 0),
            SectionCard(
              title: '많이 쓴 곳',
              trailing: '지출 ${manShort(m.regular)}',
              list: true,
              child: Column(
                children: [
                  for (final (i, e) in shownCats.indexed)
                    AmountRow(
                      title: e.key,
                      sub: m.regular > 0 ? '${(e.value * 100 / m.regular).toStringAsFixed(0)}%' : null,
                      amount: man(e.value),
                      barRatio: top > 0 ? e.value / top : 0,
                      selected: _focus == e.key,
                      dimmed: _focus != null && _focus != e.key,
                      divider: i < shownCats.length - 1,
                      onTap: () => setState(() => _focus = _focus == e.key ? null : e.key),
                    ),
                  if (cats.length > _topCount)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => setState(() => _showAll = !_showAll),
                        child: Text(_showAll ? '접기' : '더 보기 · ${cats.length - _topCount}개'),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(AppGap.xs, AppGap.xs, AppGap.xs, AppGap.sm),
                    child: Text(
                      [
                        _focus == null ? '눌러서 그 분류만 봐요' : '다시 누르면 전체',
                        if (m.oneOff > 0) '일회성 ${manShort(m.oneOff)}은 따로 봐요',
                      ].join(' · '),
                      style: AppText.caption.copyWith(color: p.textMuted),
                    ),
                  ),
                ],
              ),
            ),
            if (_focus != null) _CategoryFocus(month: m.month, category: _focus!),
            if (assets != null) NetWorthRow(summary: assets),
          ],
        );
      },
    );
  }
}

/// 생활비 카드: 쓴 돈 / 계획, 월말 예상, 구성 5개를 링으로. 링을 누르면 그 구성의 세부.
class LivingCard extends StatelessWidget {
  const LivingCard({super.key, required this.month, required this.livingPlan, required this.planTotal});
  final MonthAgg month;
  final Map<String, int> livingPlan;
  final int planTotal;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final m = month;
    final over = planTotal > 0 && m.livingTotal > planTotal * 1.05;
    final pace = m.partial
        ? monthEndPace(
            spent: m.livingTotal,
            coveredDay: coveredDayOf(m.coveredUntil) ?? 0,
            daysInMonth: daysInMonthOf(m.month),
          )
        : null;
    return SectionCard(
      title: '생활비',
      trailing: pace != null ? '이 속도면 월말 ${manShort(pace)}' : (m.partial ? '이번 달은 진행 중' : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: manShort(m.livingTotal),
                          style: AppText.hero.copyWith(color: over ? p.over : p.ink),
                        ),
                        if (planTotal > 0)
                          TextSpan(
                            text: ' / ${manShort(planTotal)}',
                            style: AppText.titleLg.copyWith(color: p.textMuted, letterSpacing: -0.3),
                          ),
                      ],
                    ),
                    maxLines: 1,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppGap.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final g in livingGroups)
                Expanded(
                  child: _RingCell(
                    name: g,
                    actual: m.living[g] ?? 0,
                    plan: livingPlan[g] ?? 0,
                    onTap: () => Navigator.of(
                      context,
                    ).push(MaterialPageRoute<void>(builder: (_) => LivingDetailScreen(group: g))),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RingCell extends StatelessWidget {
  const _RingCell({required this.name, required this.actual, required this.plan, required this.onTap});
  final String name;
  final int actual, plan;
  final VoidCallback onTap;

  /// 링 안·아래 짧은 금액: 1만 이상은 정수 만, 그 아래는 천 단위(`manShort` 의 소수 1자리는 좁은 칸에 길다).
  static String _amt(int v) {
    if (v >= 10000) return '${(v / 10000).round()}만';
    final k = (v / 1000).round();
    return k == 0 ? '0' : (k >= 10 ? '1만' : '$k천');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasPlan = plan > 0;
    final over = hasPlan && actual > plan;
    final Color ring = !hasPlan ? p.lineStrong : (over ? p.overMark : p.accent);
    final ratio = !hasPlan ? 1.0 : (actual / plan);
    final status = !hasPlan ? '계획 없음' : (over ? '${_amt(actual - plan)} 초과' : '${_amt(plan - actual)} 남음');
    Widget fit(String t, TextStyle s) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(t, style: s, maxLines: 1),
    );
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppGap.xxs, vertical: AppGap.xxs),
        child: LayoutBuilder(
          builder: (context, c) => Column(
            children: [
              RingGauge(
                ratio: ratio,
                color: ring,
                size: c.maxWidth < AppSize.ring ? c.maxWidth : AppSize.ring,
                child: fit(_amt(actual), AppText.micro.copyWith(color: p.ink, fontWeight: FontWeight.w600).tnum),
              ),
              const SizedBox(height: AppGap.xs),
              fit(name, AppText.caption.copyWith(color: p.ink)),
              fit(status, AppText.micro.copyWith(color: over ? p.over : p.textSub).tnum),
            ],
          ),
        ),
      ),
    );
  }
}

/// 포커스된 분류 안에서 많이 쓴 곳과 거래 (그 달, 일회성 제외).
class _CategoryFocus extends ConsumerWidget {
  const _CategoryFocus({required this.month, required this.category});
  final String month, category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txs = ref.watch(transactionsProvider(month)).value ?? const [];
    final p = context.palette;
    final shown = txs.where((x) => x.kind == '소비' && !x.oneOff && x.category == category).toList();
    final merchants = <String, int>{};
    for (final x in shown) {
      merchants[x.merchantKey] = (merchants[x.merchantKey] ?? 0) - x.amount;
    }
    final top = (merchants.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(10).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: '가게별 · $category',
          trailing: '${merchants.length}곳',
          list: true,
          child: Column(
            children: [
              for (final (i, e) in top.indexed)
                AmountRow(title: e.key, amount: man(e.value), divider: i < top.length - 1),
            ],
          ),
        ),
        SectionCard(
          title: '거래 · $category',
          trailing: '${shown.length}건',
          list: true,
          child: Column(
            children: [
              for (final (i, x) in shown.indexed)
                AmountRow(
                  title: x.merchant,
                  sub: '${x.date.substring(5).replaceAll('-', '/')} · ${x.payment}',
                  amount: txWon(x.amount),
                  amountColor: x.amount > 0 ? p.under : null,
                  divider: i < shown.length - 1,
                ),
            ],
          ),
        ),
      ],
    );
  }
}
