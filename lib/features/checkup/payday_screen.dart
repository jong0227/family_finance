import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/session.dart';
import '../../core/design/components.dart';
import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import '../../core/format/won.dart';
import '../../domain/payday_forecast.dart';
import '../recurring/plan_item_sheet.dart' show SheetFrame;
import 'payday_card.dart';

/// 결제일 예상 상세 — 결과 → 이유 칩 → 들어올 돈 / 나갈 돈(막대 하나씩), 줄을 눌러 실제 금액을 넣으면 결과가 바로 바뀐다(부부 실시간).
class PaydayScreen extends ConsumerWidget {
  const PaydayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final doc = ref.watch(paydayProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('결제일 예상')),
      body: doc == null ? const Center(child: Text('예상 데이터가 아직 없어요')) : PaydayBody(doc: doc, today: DateTime.now()),
    );
  }
}

class PaydayBody extends ConsumerWidget {
  const PaydayBody({super.key, required this.doc, required this.today});
  final PaydayDoc doc;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final f = forecastPayday(doc);
    final pay = doc.payDateTime!;
    final asOf = mdOf(doc.asOf);
    final incoming = [...f.ofType(PaydayLineType.cash), ...f.ofType(PaydayLineType.income)];
    final outgoing = f.ofType(PaydayLineType.outflow);
    return ListView(
      padding: const EdgeInsets.only(bottom: AppGap.xl),
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      paydayCaption(pay, today),
                      style: AppText.caption.copyWith(color: p.textSub).tnum,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (asOf.isNotEmpty) Text('$asOf 기준', style: AppText.caption.copyWith(color: p.textMuted).tnum),
                ],
              ),
              const SizedBox(height: AppGap.xs),
              PaydayHeroText(f),
              if (!f.allConfirmed && f.worst != f.best)
                Padding(
                  padding: const EdgeInsets.only(top: AppGap.xs),
                  child: Text(
                    '가장 나쁠 때 ${manSigned(f.worst)} · 가장 좋을 때 ${manSigned(f.best)}',
                    style: AppText.caption.copyWith(color: p.textSub).tnum,
                  ),
                ),
              if (doc.reasons.isNotEmpty) ...[
                const SizedBox(height: AppGap.md),
                LayoutBuilder(
                  builder: (context, c) => Wrap(
                    spacing: AppGap.sm,
                    runSpacing: AppGap.sm,
                    children: [
                      for (final r in doc.reasons)
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: c.maxWidth),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: AppGap.md, vertical: AppGap.snug),
                            decoration: BoxDecoration(
                              color: p.surfaceMuted,
                              borderRadius: BorderRadius.circular(AppRadius.pill),
                            ),
                            child: Text(
                              '${r.name} ${manShort(r.amount)}',
                              style: AppText.caption.copyWith(color: p.textSub).tnum,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (incoming.isNotEmpty) _flowCard(context, '들어올 돈', incoming, (i) => p.accent.withValues(alpha: _step(i))),
        if (outgoing.isNotEmpty)
          _flowCard(context, '나갈 돈', outgoing, (i) => p.textMuted.withValues(alpha: _step(i) * 0.8)),
        const FootNote('카드 앱의 결제예정금액을 넣으면 정확해져요'),
      ],
    );
  }

  static double _step(int i) => AppAlpha.steps[i % AppAlpha.steps.length];

  Widget _flowCard(BuildContext context, String title, List<EffectiveLine> rows, Color Function(int) colorOf) {
    final low = rows.fold(0, (a, l) => a + l.low), high = rows.fold(0, (a, l) => a + l.high);
    return SectionCard(
      title: title,
      trailing: approxRange(low, high),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentBar(parts: [for (final (i, l) in rows.indexed) (value: (l.low + l.high) / 2, color: colorOf(i))]),
          const SizedBox(height: AppGap.sm),
          for (final (i, l) in rows.indexed)
            _LineRow(
              line: l,
              color: colorOf(i),
              divider: i < rows.length - 1,
              onTap: () => showPaydayLineSheet(context, month: doc.month, line: l),
            ),
        ],
      ),
    );
  }
}

/// 한 줄: 색 점 · 이름 · 금액. 확정이면 금액 + `확정`, 아직 추정인 나갈 돈(카드값 등)은 `금액 입력` 알약. 누르면 입력 시트.
class _LineRow extends StatelessWidget {
  const _LineRow({required this.line, required this.color, required this.divider, required this.onTap});
  final EffectiveLine line;
  final Color color;
  final bool divider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = line;
    final isOut = l.line.type == PaydayLineType.outflow;
    final sub = [if (l.line.type == PaydayLineType.cash) '지금 잔액', if (l.line.note != null) l.line.note!].join(' · ');
    final Widget trailing;
    if (l.confirmed) {
      trailing = Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          MoneyText(manShort(l.low)),
          Text(
            '확정',
            style: AppText.caption.copyWith(color: p.accent, fontWeight: FontWeight.w600),
          ),
        ],
      );
    } else if (isOut) {
      trailing = Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(approxRange(l.low, l.high), style: AppText.label.copyWith(color: p.textSub).tnum),
          const SizedBox(height: AppGap.xxs),
          const PillTag('금액 입력'),
        ],
      );
    } else {
      trailing = Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          MoneyText(approxRange(l.low, l.high)),
          Text('추정', style: AppText.caption.copyWith(color: p.textMuted)),
        ],
      );
    }
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: AppSize.rowTwoLine),
        padding: const EdgeInsets.symmetric(vertical: AppGap.snug),
        decoration: BoxDecoration(
          border: divider ? Border(bottom: BorderSide(color: p.line)) : null,
        ),
        child: Row(
          children: [
            Container(
              width: AppSize.dot,
              height: AppSize.dot,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: AppGap.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.line.name, style: AppText.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (sub.isNotEmpty)
                    Text(
                      sub,
                      style: AppText.caption.copyWith(color: p.textMuted),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            const SizedBox(width: AppGap.sm),
            Flexible(
              child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: trailing),
            ),
          ],
        ),
      ),
    );
  }
}

/// 한 줄의 실제 금액 입력 시트. 저장하면 확정, 되돌리면 추정.
Future<void> showPaydayLineSheet(BuildContext context, {required String month, required EffectiveLine line}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _LineSheet(month: month, line: line),
    );

class _LineSheet extends ConsumerStatefulWidget {
  const _LineSheet({required this.month, required this.line});
  final String month;
  final EffectiveLine line;

  @override
  ConsumerState<_LineSheet> createState() => _LineSheetState();
}

class _LineSheetState extends ConsumerState<_LineSheet> {
  late final _c = TextEditingController(text: widget.line.confirmed ? widget.line.low.toString() : '');
  bool _busy = false;

  Future<void> _write(int? amount) async {
    setState(() => _busy = true);
    try {
      await ref.read(financeNoteActionsProvider).confirmPayday(widget.month, widget.line.line.id, amount);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('저장하지 못했어요\n$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = widget.line;
    final base = l.line;
    final amount = int.tryParse(_c.text);
    return SheetFrame(
      title: base.name,
      children: [
        Text(
          l.confirmed
              ? '지금 확정 ${won(l.low)} · 원래 추정 ${manRange(base.low, base.high)}'
              : '추정 ${manRange(base.low, base.high)}',
          style: AppText.caption.copyWith(color: p.textSub).tnum,
        ),
        if (base.note != null)
          Padding(
            padding: const EdgeInsets.only(top: AppGap.xxs),
            child: Text(base.note!, style: AppText.caption.copyWith(color: p.textMuted)),
          ),
        const SizedBox(height: AppGap.md),
        TextField(
          controller: _c,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(12)],
          style: AppText.body,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(hintText: '실제 금액(원)', suffixText: '원'),
        ),
        const SizedBox(height: AppGap.sm),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: AppGap.sm,
          children: [
            if (l.confirmed) TextButton(onPressed: _busy ? null : () => _write(null), child: const Text('추정으로 되돌리기')),
            FilledButton(onPressed: _busy || amount == null ? null : () => _write(amount), child: const Text('저장')),
          ],
        ),
      ],
    );
  }
}
