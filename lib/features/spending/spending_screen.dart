import 'package:flutter/material.dart';

import '../../core/design/components.dart';
import '../transactions/transactions_screen.dart';
import '../trends/trends_screen.dart';

/// 지출 탭: 추이 │ 거래. 두 화면을 그대로 품는다. 제목 줄은 여기 하나뿐이고, 추이 쪽 머리는 제목 없이 조각 고르개만 둔다.
class SpendingScreen extends StatefulWidget {
  const SpendingScreen({super.key});

  @override
  State<SpendingScreen> createState() => _SpendingScreenState();
}

class _SpendingScreenState extends State<SpendingScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PageHeader(
        '지출',
        trailing: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 0, label: Text('추이')),
            ButtonSegment(value: 1, label: Text('거래')),
          ],
          selected: {_tab},
          onSelectionChanged: (s) => setState(() => _tab = s.first),
        ),
      ),
      Expanded(
        child: IndexedStack(index: _tab, children: const [TrendsScreen(embedded: true), TransactionsScreen()]),
      ),
    ],
  );
}
