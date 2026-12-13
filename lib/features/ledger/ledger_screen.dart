import 'package:flutter/material.dart';

import '../../core/design/components.dart';
import '../../core/design/tokens.dart';
import 'ledger_accounts.dart';
import 'ledger_cards.dart';
import 'ledger_loans.dart';

/// 통장·카드·대출 — 이미 Firestore 에 있는 장부를 훑어보고, 쓰는 통장·카드만 체크한다(`inUse` 한 필드).
class LedgerScreen extends StatefulWidget {
  const LedgerScreen({super.key});

  @override
  State<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends State<LedgerScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PageHeader('통장·카드·대출'),
      Padding(
        padding: const EdgeInsets.fromLTRB(AppGap.page, 0, AppGap.page, AppGap.xs),
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 0, label: Text('통장')),
            ButtonSegment(value: 1, label: Text('카드')),
            ButtonSegment(value: 2, label: Text('대출')),
          ],
          selected: {_tab},
          onSelectionChanged: (s) => setState(() => _tab = s.first),
        ),
      ),
      Expanded(
        child: IndexedStack(index: _tab, children: const [AccountsView(), CardsView(), LoansView()]),
      ),
    ],
  );
}
