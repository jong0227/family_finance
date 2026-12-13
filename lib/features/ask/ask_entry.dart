import 'package:flutter/material.dart';

import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import 'ask_screen.dart';

/// 이번 달 화면의 "물어보기" 줄 — 입력칸처럼 보이지만 누르면 전체 화면이 열린다.
class AskEntryCard extends StatelessWidget {
  const AskEntryCard({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: AppGap.lg),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AskScreen())),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppAsk.touch),
        child: Row(
          children: [
            Icon(Icons.chat_bubble_outline, size: AppSize.iconMd, color: p.accent),
            const SizedBox(width: AppGap.sm),
            Expanded(
              child: Text(
                '예: 이번 주말에 20만 원 써도 돼?',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.body.copyWith(color: p.textMuted),
              ),
            ),
            Text('물어보기', style: AppText.label.copyWith(color: p.accent)),
          ],
        ),
      ),
    );
  }
}
