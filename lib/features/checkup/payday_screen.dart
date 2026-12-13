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

/// 결제일 예상 상세 — 지금 있는 돈 / 들어올 돈 / 나갈 돈, 줄을 눌러 실제 금액을 넣으면 결과가 바로 바뀐다(부부 실시간).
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

  static const _sections = [
    (PaydayLineType.cash, '지금 있는 돈'),
    (PaydayLineType.income, '들어올 돈'),
    (PaydayLineType.outflow, '나갈 돈'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final f = forecastPayday(doc);
    final pay = doc.payDateTime!;
    final asOf = mdOf(doc.asOf);
    final stamp = asOf.isEmpty ? dLabel(daysLeft(pay, today)) : '${dLabel(daysLeft(pay, today))} · $asOf 기준';
    return ListView(
      padding: const EdgeInsets.only(bottom: AppGap.xl),
      children: [
        for (final (type, title) in _sections)
          if (f.ofType(type).isNotEmpty) _section(context, f, type, title),
        if (doc.reasons.isNotEmpty)
          SectionCard(
            title: '이유',
            list: true,
            child: Column(
              children: [
                for (final (i, r) in doc.reasons.indexed)
                  AmountRow(
                    title: r.name,
                    sub: r.note,
                    amount: manShort(r.amount),
                    divider: i < doc.reasons.length - 1,
                  ),
              ],
            ),
          ),
        SectionCard(
          title: '${pay.day}일 결과',
          trailing: stamp,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PaydayHeadline(f),
              if (!f.allConfirmed && f.worst != f.best)
                Padding(
                  padding: const EdgeInsets.only(top: AppGap.xs),
                  child: Text(
                    '가장 나쁠 때 ${manSigned(f.worst)} · 가장 좋을 때 ${manSigned(f.best)}',
                    style: AppText.caption.copyWith(color: p.textSub).tnum,
                  ),
                ),
            ],
          ),
        ),
        const FootNote('카드 앱의 결제예정금액을 넣으면 정확해져요'),
      ],
    );
  }

  Widget _section(BuildContext context, PaydayForecast f, PaydayLineType type, String title) {
    final rows = f.ofType(type);
    final low = rows.fold(0, (a, l) => a + l.low), high = rows.fold(0, (a, l) => a + l.high);
    return SectionCard(
      title: title,
      trailing: '합계 ${manRange(low, high)}',
      list: true,
      child: Column(
        children: [
          for (final (i, l) in rows.indexed)
            AmountRow(
              title: l.line.name,
              sub: [l.confirmed ? '확정' : '추정', if (l.line.note != null) l.line.note!].join(' · '),
              amount: manRange(l.low, l.high),
              divider: i < rows.length - 1,
              onTap: () => showPaydayLineSheet(context, month: doc.month, line: l),
            ),
        ],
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
