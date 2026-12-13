import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/session.dart';
import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import '../../core/format/won.dart';
import '../../domain/ledger.dart';
import 'ledger_common.dart';

/// 대출 탭: 진행 중 대출(남은 빚·갚은 비율), 갚은 대출, 할부 목록.
class LoansView extends ConsumerStatefulWidget {
  const LoansView({super.key});

  @override
  ConsumerState<LoansView> createState() => _LoansViewState();
}

class _LoansViewState extends ConsumerState<LoansView> {
  bool _closedOpen = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final loansAsync = ref.watch(ledgerLoansProvider);
    final installments = ref.watch(installmentsProvider).value ?? const <Installment>[];
    final cards = {for (final c in ref.watch(ledgerAllCardsProvider).value ?? const <LedgerCard>[]) c.id: c};
    final today = ref.watch(ledgerTodayProvider);
    return loansAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('불러오지 못했어요\n$e', textAlign: TextAlign.center)),
      data: (all) {
        final sorted = sortLoans(all);
        final active = [
          for (final l in sorted)
            if (l.active) l,
        ];
        final closed = [
          for (final l in sorted)
            if (!l.active) l,
        ];
        final running = [
          for (final i in installments)
            if (installmentProgress(i, billedMonth(today, cards[i.cardId]?.payDay)) case final pr? when !pr.finished)
              (installment: i, progress: pr),
        ]..sort((a, b) => a.progress.lastMonth.compareTo(b.progress.lastMonth));
        if (all.isEmpty && running.isEmpty) return const Center(child: Text('대출·할부 정보가 아직 없어요'));
        final monthlyTotal = running.fold(0, (a, e) => a + e.installment.monthly);
        return ListView(
          padding: const EdgeInsets.only(bottom: AppGap.xl),
          children: [
            if (active.isNotEmpty)
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('갚고 있는 대출 ${active.length}건', style: AppText.caption.copyWith(color: p.textMuted)),
                    const SizedBox(height: AppGap.xs),
                    MoneyText(manFull(activeLoanTotal(active)), style: AppText.hero, tabular: false),
                    Text('남았어요', style: AppText.body.copyWith(color: p.textSub)),
                  ],
                ),
              ),
            for (final l in active) _LoanCard(loan: l),
            if (closed.isNotEmpty)
              SectionCard(
                list: true,
                child: Column(
                  children: [
                    FoldHeader(
                      title: '갚은 대출 ${closed.length}건',
                      expanded: _closedOpen,
                      onTap: () => setState(() => _closedOpen = !_closedOpen),
                    ),
                    if (_closedOpen)
                      for (final (i, l) in closed.indexed)
                        AmountRow(
                          title: l.name,
                          sub: joinDot([l.lender, l.closedDate == null ? null : '${l.closedDate} 완료']),
                          amount: l.original == null ? '' : man(l.original!),
                          divider: i < closed.length - 1,
                        ),
                  ],
                ),
              ),
            if (running.isNotEmpty)
              SectionCard(
                title: '할부',
                trailing: '${running.length}건 · 월 ${manShort(monthlyTotal)}',
                list: true,
                child: Column(
                  children: [
                    for (final (i, e) in running.indexed)
                      _InstallmentRow(
                        installment: e.installment,
                        progress: e.progress,
                        cardName: cards[e.installment.cardId]?.nickname,
                        divider: i < running.length - 1,
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _LoanCard extends StatelessWidget {
  const _LoanCard({required this.loan});
  final LedgerLoan loan;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = loan;
    final ratio = loanPaidRatio(original: l.original, balance: l.balance);
    final asOf = mdLabel(l.balanceAsOf);
    final facts = joinDot([
      if (l.rate != null) '금리 ${l.rate!.toStringAsFixed(l.rate! % 1 == 0 ? 0 : 2)}%',
      if (l.monthly != null) '월 ${manShort(l.monthly!)}',
      if (l.payDay != null) '매월 ${l.payDay}일',
      if (l.endMonth != null) '${l.endMonth} 끝',
    ]);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(l.name, style: AppText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              if (l.lender != null)
                Flexible(
                  child: Text(
                    l.lender!,
                    textAlign: TextAlign.right,
                    style: AppText.caption.copyWith(color: p.textSub),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppGap.xs),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: MoneyText(manFull(l.balance), style: AppText.hero, tabular: false),
                ),
              ),
              if (asOf != null) ...[
                const SizedBox(width: AppGap.sm),
                Text('$asOf 기준', style: AppText.caption.copyWith(color: p.textMuted).tnum),
              ],
            ],
          ),
          if (ratio != null) ...[
            const SizedBox(height: AppGap.sm),
            ThinBar(ratio: ratio),
            const SizedBox(height: AppGap.xs),
            Text(
              '${(ratio * 100).toStringAsFixed(0)}% 갚았어요 · 원금 ${manFull(l.original!)}',
              style: AppText.caption.copyWith(color: p.textSub).tnum,
            ),
          ],
          if (facts.isNotEmpty) ...[
            const SizedBox(height: AppGap.sm),
            Text(facts, style: AppText.caption.copyWith(color: p.textSub).tnum),
          ],
          if (l.note != null) ...[
            const SizedBox(height: AppGap.xxs),
            Text(l.note!, style: AppText.caption.copyWith(color: p.textMuted)),
          ],
        ],
      ),
    );
  }
}

class _InstallmentRow extends StatelessWidget {
  const _InstallmentRow({
    required this.installment,
    required this.progress,
    required this.cardName,
    required this.divider,
  });
  final Installment installment;
  final InstallmentProgress progress;
  final String? cardName;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      constraints: const BoxConstraints(minHeight: AppSize.rowTwoLine),
      padding: const EdgeInsets.symmetric(vertical: AppGap.snug, horizontal: AppGap.xs),
      decoration: BoxDecoration(
        border: divider ? Border(bottom: BorderSide(color: p.line)) : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(installment.name, style: AppText.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  joinDot(['${progress.paid}/${progress.months}회', '${progress.lastMonth} 끝', cardName]),
                  style: AppText.caption.copyWith(color: p.textSub).tnum,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppGap.sm),
          TrailingFit(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                MoneyText('월 ${manShort(installment.monthly)}'),
                Text(
                  '남은 ${manShort(progress.remainingAmount)}',
                  style: AppText.caption.copyWith(color: p.textMuted).tnum,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
