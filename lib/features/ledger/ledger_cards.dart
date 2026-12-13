import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/session.dart';
import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import '../../core/format/won.dart';
import '../../domain/ledger.dart';
import '../recurring/plan_item_sheet.dart' show SheetFrame;
import 'ledger_common.dart';

/// 카드 탭: 카드마다 → 출금 통장, 결제일, 이번 사용액, 걸린 할부.
class CardsView extends ConsumerStatefulWidget {
  const CardsView({super.key});

  @override
  ConsumerState<CardsView> createState() => _CardsViewState();
}

class _CardsViewState extends ConsumerState<CardsView> {
  bool _offOpen = false;

  void _setInUse(String id, bool? v) =>
      runLedgerWrite(context, () => ref.read(ledgerActionsProvider).setCardInUse(id, v));

  @override
  Widget build(BuildContext context) => ref
      .watch(ledgerCardsProvider)
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('불러오지 못했어요\n$e', textAlign: TextAlign.center)),
        data: (all) {
          if (all.isEmpty) return const Center(child: Text('카드 정보가 아직 없어요'));
          final names = {
            for (final a in ref.watch(ledgerAccountsProvider).value ?? const <LedgerAccount>[]) a.id: a.nickname,
          };
          final installments = ref.watch(installmentsProvider).value ?? const <Installment>[];
          final today = ref.watch(ledgerTodayProvider);
          final sorted = sortCards(all);
          final on = [
            for (final c in sorted)
              if (c.inUse != false) c,
          ];
          final off = [
            for (final c in sorted)
              if (c.inUse == false) c,
          ];
          final unchecked = all.where((c) => c.inUse == null).length;
          Widget row(LedgerCard c, bool divider) => _CardRow(
            card: c,
            accountName: names[c.withdrawalAccountId],
            installments: [
              for (final i in installmentsOfCard(c.id, installments))
                if (installmentProgress(i, billedMonth(today, c.payDay)) case final pr? when !pr.finished)
                  (installment: i, progress: pr),
            ],
            divider: divider,
            onChoose: (v) => _setInUse(c.id, v),
            onTap: () => _showInUseSheet(context, c.id),
          );
          return ListView(
            padding: const EdgeInsets.only(bottom: AppGap.xl),
            children: [
              if (unchecked > 0) UncheckedBanner('쓰는 카드를 체크해 주세요 · $unchecked개 남음'),
              if (on.isNotEmpty)
                SectionCard(
                  title: '카드',
                  trailing: '${on.length}장',
                  list: true,
                  child: Column(children: [for (final (i, c) in on.indexed) row(c, i < on.length - 1)]),
                ),
              if (off.isNotEmpty)
                SectionCard(
                  list: true,
                  child: Column(
                    children: [
                      FoldHeader(
                        title: '안 쓰는 카드 ${off.length}장',
                        expanded: _offOpen,
                        onTap: () => setState(() => _offOpen = !_offOpen),
                      ),
                      if (_offOpen)
                        for (final (i, c) in off.indexed) row(c, i < off.length - 1),
                    ],
                  ),
                ),
            ],
          );
        },
      );

  void _showInUseSheet(BuildContext context, String cardId) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => Consumer(
      builder: (context, ref, _) {
        final card = (ref.watch(ledgerAllCardsProvider).value ?? const <LedgerCard>[])
            .where((c) => c.id == cardId)
            .firstOrNull;
        return SheetFrame(
          title: card?.nickname ?? '카드',
          children: [
            Text('쓰는 카드예요?', style: AppText.caption.copyWith(color: context.palette.textMuted)),
            const SizedBox(height: AppGap.xs),
            InUseControl(value: card?.inUse, onChanged: (v) => _setInUse(cardId, v)),
          ],
        );
      },
    ),
  );
}

class _CardRow extends StatelessWidget {
  const _CardRow({
    required this.card,
    required this.accountName,
    required this.installments,
    required this.divider,
    required this.onChoose,
    required this.onTap,
  });
  final LedgerCard card;
  final String? accountName;
  final List<({Installment installment, InstallmentProgress progress})> installments;
  final bool divider;
  final ValueChanged<bool> onChoose;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = card;
    final sub = joinDot([c.owner, c.issuer]);
    final asOf = mdLabel(c.usedAsOf);
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppGap.cozy, horizontal: AppGap.xs),
        decoration: BoxDecoration(
          border: divider ? Border(bottom: BorderSide(color: p.line)) : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.nickname, style: AppText.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                      if (sub.isNotEmpty)
                        Text(
                          sub,
                          style: AppText.caption.copyWith(color: p.textSub),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      Text(
                        joinDot(['→ ${accountName ?? '출금 통장 모름'}', c.payDay == null ? null : '매월 ${c.payDay}일 결제']),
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
                      Text('이번 사용액', style: AppText.caption.copyWith(color: p.textMuted)),
                      c.usedSoFar == null
                          ? Text('모름', style: AppText.body.copyWith(color: p.textMuted))
                          : MoneyText(manShort(c.usedSoFar!)),
                      if (c.usedSoFar != null && asOf != null)
                        Text('$asOf 기준', style: AppText.caption.copyWith(color: p.textMuted).tnum),
                    ],
                  ),
                ),
              ],
            ),
            for (final e in installments)
              Padding(
                padding: const EdgeInsets.only(top: AppGap.xxs),
                child: Text(
                  '할부 · ${e.installment.name} ${e.progress.paid}/${e.progress.months}회 · 월 ${manShort(e.installment.monthly)}',
                  style: AppText.caption.copyWith(color: p.textMuted).tnum,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            if (c.note != null)
              Padding(
                padding: const EdgeInsets.only(top: AppGap.xxs),
                child: Text(
                  c.note!,
                  style: AppText.caption.copyWith(color: p.textMuted),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            if (c.inUse == null) ...[
              const SizedBox(height: AppGap.sm),
              Align(
                alignment: Alignment.centerLeft,
                child: InUseButtons(onChoose: onChoose),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
