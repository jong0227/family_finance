import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/session.dart';
import '../../core/design/components.dart';
import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import '../../core/format/won.dart';
import '../../domain/ledger.dart';
import 'ledger_common.dart';

/// 통장 탭: 쓰는 통장을 체크하고, 잔액·마지막 거래를 근거로 훑어본다.
class AccountsView extends ConsumerStatefulWidget {
  const AccountsView({super.key});

  @override
  ConsumerState<AccountsView> createState() => _AccountsViewState();
}

class _AccountsViewState extends ConsumerState<AccountsView> {
  String? _owner;
  bool _offOpen = false;

  void _setInUse(String id, bool? v) =>
      runLedgerWrite(context, () => ref.read(ledgerActionsProvider).setAccountInUse(id, v));

  @override
  Widget build(BuildContext context) => ref
      .watch(ledgerAccountsProvider)
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('불러오지 못했어요\n$e', textAlign: TextAlign.center)),
        data: (all) {
          if (all.isEmpty) return const Center(child: Text('통장 정보가 아직 없어요'));
          final owners = ownersOf(all);
          final owner = owners.contains(_owner) ? _owner : null;
          final shown = sortAccounts(all.where((a) => owner == null || a.owner == owner));
          final on = [
            for (final a in shown)
              if (a.inUse != false) a,
          ];
          final off = [
            for (final a in shown)
              if (a.inUse == false) a,
          ];
          final unchecked = all.where((a) => a.inUse == null).length;
          return ListView(
            padding: const EdgeInsets.only(bottom: AppGap.xl),
            children: [
              if (unchecked > 0) UncheckedBanner('쓰는 통장을 체크해 주세요 · $unchecked개 남음'),
              if (owners.length >= 2)
                ChipBar(
                  children: [
                    ChoiceChip(
                      label: const Text('전체'),
                      selected: owner == null,
                      onSelected: (_) => setState(() => _owner = null),
                    ),
                    for (final o in owners)
                      ChoiceChip(label: Text(o), selected: owner == o, onSelected: (_) => setState(() => _owner = o)),
                  ],
                ),
              if (on.isNotEmpty)
                SectionCard(
                  title: '통장',
                  trailing: '${on.length}개',
                  list: true,
                  child: Column(
                    children: [
                      for (final (i, a) in on.indexed)
                        _AccountRow(account: a, divider: i < on.length - 1, onChoose: (v) => _setInUse(a.id, v)),
                    ],
                  ),
                ),
              if (off.isNotEmpty)
                SectionCard(
                  list: true,
                  child: Column(
                    children: [
                      FoldHeader(
                        title: '안 쓰는 통장 ${off.length}개',
                        expanded: _offOpen,
                        onTap: () => setState(() => _offOpen = !_offOpen),
                      ),
                      if (_offOpen)
                        for (final (i, a) in off.indexed)
                          _AccountRow(account: a, divider: i < off.length - 1, onChoose: (v) => _setInUse(a.id, v)),
                    ],
                  ),
                ),
            ],
          );
        },
      );
}

String accountSub(LedgerAccount a) =>
    joinDot([a.owner, a.bank, a.last4 == null ? null : '····${a.last4}', a.purpose, if (a.excluded) '합계 제외']);

class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.account, required this.divider, required this.onChoose});
  final LedgerAccount account;
  final bool divider;
  final ValueChanged<bool> onChoose;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = account;
    final sub = accountSub(a);
    final last = mdLabel(a.lastTx);
    final asOf = mdLabel(a.balanceAsOf);
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: () =>
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AccountDetailScreen(accountId: a.id))),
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
                      Text(a.nickname, style: AppText.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                      if (sub.isNotEmpty)
                        Text(
                          sub,
                          style: AppText.caption.copyWith(color: p.textSub).tnum,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      if (last != null)
                        Text('마지막 거래 $last', style: AppText.caption.copyWith(color: p.textMuted).tnum, maxLines: 1),
                    ],
                  ),
                ),
                const SizedBox(width: AppGap.sm),
                TrailingFit(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      a.balance == null
                          ? Text('잔액 모름', style: AppText.body.copyWith(color: p.textMuted))
                          : MoneyText(won(a.balance!)),
                      if (a.balance != null && asOf != null)
                        Text('$asOf 기준', style: AppText.caption.copyWith(color: p.textMuted).tnum),
                    ],
                  ),
                ),
              ],
            ),
            if (a.inUse == null) ...[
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

/// 통장 상세: 잔액, 이 통장에서 빠지는 돈, 써요 / 안 써요.
class AccountDetailScreen extends ConsumerWidget {
  const AccountDetailScreen({super.key, required this.accountId});
  final String accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(ledgerAccountsProvider).value ?? const <LedgerAccount>[];
    final account = accounts.where((a) => a.id == accountId).firstOrNull;
    if (account == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('통장')),
        body: const Center(child: Text('통장을 찾지 못했어요')),
      );
    }
    final p = context.palette;
    final today = ref.watch(ledgerTodayProvider);
    final out = outflowsOfAccount(
      accountId,
      cards: ref.watch(ledgerCardsProvider).value ?? const [],
      planItems: ref.watch(planProvider).value?.items ?? const [],
      loans: ref.watch(ledgerLoansProvider).value ?? const [],
      installments: ref.watch(installmentsProvider).value ?? const [],
    );
    final running = [
      for (final e in out.installments)
        if (installmentProgress(e.installment, billedMonth(today, e.card.payDay)) case final pr? when !pr.finished)
          (e: e, pr: pr),
    ];
    final sub = accountSub(account);
    final asOf = mdLabel(account.balanceAsOf), last = mdLabel(account.lastTx);
    final rows = <Widget>[
      for (final c in out.cards)
        AmountRow(
          leading: const KindLabel('카드'),
          title: c.nickname,
          sub: joinDot([
            c.payDay == null ? null : '결제일 ${c.payDay}일',
            if (c.usedSoFar != null)
              '이번 사용 ${manShort(c.usedSoFar!)}${mdLabel(c.usedAsOf) == null ? '' : ' (${mdLabel(c.usedAsOf)})'}',
          ]),
          amount: c.usedSoFar == null ? '모름' : manShort(c.usedSoFar!),
        ),
      for (final i in out.planItems)
        AmountRow(leading: const KindLabel('이체'), title: i.name, sub: i.payDayText, amount: manShort(i.monthlyAmount)),
      for (final l in out.loans)
        AmountRow(
          leading: const KindLabel('대출'),
          title: l.name,
          sub: joinDot([l.payDay == null ? null : '매월 ${l.payDay}일', l.lender]),
          amount: l.monthly == null ? '모름' : manShort(l.monthly!),
        ),
      for (final e in running)
        AmountRow(
          leading: const KindLabel('할부'),
          title: e.e.installment.name,
          sub: joinDot([e.e.card.nickname, '${e.pr.paid}/${e.pr.months}회']),
          amount: manShort(e.e.installment.monthly),
        ),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(account.nickname)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppGap.xl),
        children: [
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (sub.isNotEmpty) Text(sub, style: AppText.caption.copyWith(color: p.textSub).tnum),
                const SizedBox(height: AppGap.sm),
                Text('잔액', style: AppText.caption.copyWith(color: p.textMuted)),
                account.balance == null
                    ? Text('잔액 모름', style: AppText.numMd.copyWith(color: p.textMuted))
                    : MoneyText(won(account.balance!), style: AppText.hero, tabular: false),
                if (account.balance != null && asOf != null)
                  Text('$asOf 기준', style: AppText.caption.copyWith(color: p.textMuted).tnum),
                if (last != null) Text('마지막 거래 $last', style: AppText.caption.copyWith(color: p.textMuted).tnum),
                const SizedBox(height: AppGap.md),
                Text('쓰는 통장이에요?', style: AppText.caption.copyWith(color: p.textMuted)),
                const SizedBox(height: AppGap.xs),
                InUseControl(
                  value: account.inUse,
                  onChanged: (v) =>
                      runLedgerWrite(context, () => ref.read(ledgerActionsProvider).setAccountInUse(account.id, v)),
                ),
              ],
            ),
          ),
          SectionCard(
            title: '이 통장에서 빠지는 돈',
            list: true,
            child: rows.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(AppGap.md),
                    child: Text('빠지는 돈 정보가 없어요', style: AppText.body.copyWith(color: p.textMuted)),
                  )
                : Column(children: rows),
          ),
        ],
      ),
    );
  }
}
