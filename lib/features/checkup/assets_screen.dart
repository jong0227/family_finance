import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/session.dart';
import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import '../../core/format/won.dart';
import '../../domain/assets.dart';
import 'payday_card.dart' show mdOf;

/// 가장 최근 스냅샷과 그 직전 스냅샷 요약. 없으면 null.
AssetSummary? latestAssetSummary(List<AssetSnapshot> list) {
  if (list.isEmpty) return null;
  return summarizeAssets(list.last, previous: list.length >= 2 ? list[list.length - 2] : null);
}

/// 첫 화면 순자산 한 줄: 순자산 · 직전 대비 변화. 누르면 자산 화면.
class NetWorthRow extends StatelessWidget {
  const NetWorthRow({super.key, required this.summary, this.onTap});
  final AssetSummary summary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: AppGap.lg, vertical: AppGap.md),
      onTap: onTap ?? () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AssetsScreen())),
      child: Row(
        children: [
          Text('순자산', style: AppText.body.copyWith(color: p.textSub)),
          const SizedBox(width: AppGap.sm),
          Flexible(
            flex: 2,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: MoneyText(manFull(summary.net), style: AppText.numMd, tabular: false),
            ),
          ),
          const Spacer(),
          Flexible(
            flex: 2,
            child: Text(
              summary.netDelta == null ? '' : '${manSigned(summary.netDelta!)} (${mdOf(summary.previousAsOf!)} 대비)',
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.caption.copyWith(color: p.textSub).tnum,
            ),
          ),
          Icon(Icons.chevron_right, size: AppSize.icon, color: p.textMuted),
        ],
      ),
    );
  }
}

/// 자산 상세 — 그룹별 항목, 직전 스냅샷이 있으면 변화.
class AssetsScreen extends ConsumerWidget {
  const AssetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(assetsProvider).value ?? const <AssetSnapshot>[];
    final s = latestAssetSummary(list);
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(title: const Text('자산')),
      body: s == null
          ? const Center(child: Text('자산 데이터가 아직 없어요'))
          : ListView(
              padding: const EdgeInsets.only(bottom: AppGap.xl),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppGap.page, vertical: AppGap.xs),
                  child: Row(
                    children: [
                      KpiTile(
                        label: '순자산',
                        value: manShort(s.net),
                        sub: s.netDelta == null
                            ? '${mdOf(s.snapshot.asOf)} 기준'
                            : '${manSigned(s.netDelta!)} · ${mdOf(s.previousAsOf!)} 대비',
                      ),
                      const SizedBox(width: AppGap.sm),
                      KpiTile(label: '자산 합계', value: manShort(s.gross)),
                      const SizedBox(width: AppGap.sm),
                      KpiTile(label: '부채', value: manShort(s.debt)),
                    ],
                  ),
                ),
                for (final g in s.groups)
                  SectionCard(
                    title: g.name,
                    trailing: g.delta == null ? manShort(g.amount) : '${manShort(g.amount)} · ${manSigned(g.delta!)}',
                    list: true,
                    child: Column(
                      children: [
                        for (final (i, it) in g.items.indexed)
                          AmountRow(
                            title: it.name,
                            sub: s.itemDelta[it.id] == null
                                ? null
                                : '${manSigned(s.itemDelta[it.id]!)} (${mdOf(s.previousAsOf!)} 대비)',
                            amount: manShort(it.amount),
                            divider: i < g.items.length - 1,
                          ),
                      ],
                    ),
                  ),
                if (list.length >= 2)
                  SectionCard(
                    title: '순자산 추이',
                    list: true,
                    child: Column(
                      children: [
                        for (final (i, snap) in list.reversed.indexed)
                          AmountRow(
                            title: mdOf(snap.asOf),
                            amount: manShort(summarizeAssets(snap).net),
                            divider: i < list.length - 1,
                          ),
                      ],
                    ),
                  ),
                if (s.snapshot.note != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(AppGap.page + AppGap.md, AppGap.sm, AppGap.page, AppGap.sm),
                    child: Text(s.snapshot.note!, style: AppText.caption.copyWith(color: p.textMuted)),
                  ),
              ],
            ),
    );
  }
}
