import 'package:flutter/material.dart';

import '../../core/design/tokens.dart';

/// 쓰기 한 번을 실행하고, 실패하면 스낵바로 알린다. Firestore 스냅샷이 곧바로 화면을 바꾸므로 따로 기다리지 않는다.
Future<void> runLedgerWrite(BuildContext context, Future<void> Function() write) async {
  try {
    await write();
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('저장하지 못했어요. 잠시 뒤에 다시 해 주세요')));
    }
  }
}

/// 아직 확인 안 한 줄 안의 작은 버튼 두 개: 써요 / 안 써요.
class InUseButtons extends StatelessWidget {
  const InUseButtons({super.key, required this.onChoose});
  final ValueChanged<bool> onChoose;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final size = Size(0, AppSize.buttonSm);
    const pad = EdgeInsets.symmetric(horizontal: AppGap.lg);
    return Row(
      children: [
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: size,
            padding: pad,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: AppText.label,
          ),
          onPressed: () => onChoose(true),
          child: const Text('써요'),
        ),
        const SizedBox(width: AppGap.sm),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: size,
            padding: pad,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: AppText.label,
            backgroundColor: p.surfaceMuted,
            foregroundColor: p.textSub,
          ),
          onPressed: () => onChoose(false),
          child: const Text('안 써요'),
        ),
      ],
    );
  }
}

/// 써요 / 안 써요 고르기(상세). 고른 걸 다시 누르면 확인 전(null)으로 돌아간다.
class InUseControl extends StatelessWidget {
  const InUseControl({super.key, required this.value, required this.onChanged});
  final bool? value;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<bool>(
    showSelectedIcon: false,
    emptySelectionAllowed: true,
    segments: const [
      ButtonSegment(value: true, label: Text('써요')),
      ButtonSegment(value: false, label: Text('안 써요')),
    ],
    selected: {?value},
    onSelectionChanged: (s) => onChanged(s.isEmpty ? null : s.first),
  );
}

/// 맨 위 안내 카드(확인 안 한 개수).
class UncheckedBanner extends StatelessWidget {
  const UncheckedBanner(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: AppGap.page, vertical: AppGap.xs),
      padding: const EdgeInsets.all(AppGap.lg),
      decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(AppRadius.card)),
      child: Text(text, style: AppText.bodyStrong.copyWith(color: p.accent)),
    );
  }
}

/// 접고 펼치는 목록의 머리 줄.
class FoldHeader extends StatelessWidget {
  const FoldHeader({super.key, required this.title, required this.expanded, required this.onTap});
  final String title;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: AppSize.row),
        padding: const EdgeInsets.symmetric(horizontal: AppGap.xs),
        child: Row(
          children: [
            Expanded(
              child: Text(title, style: AppText.bodyStrong.copyWith(color: p.textSub)),
            ),
            Icon(expanded ? Icons.expand_less : Icons.expand_more, size: AppSize.iconMd, color: p.textMuted),
          ],
        ),
      ),
    );
  }
}

/// 값이 있는 것만 ` · ` 로 잇는다.
String joinDot(Iterable<String?> parts) => parts.whereType<String>().where((s) => s.isNotEmpty).join(' · ');

/// 줄 앞에 붙는 종류 글자(카드·이체·대출·할부).
class KindLabel extends StatelessWidget {
  const KindLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 36,
    child: Text(text, style: AppText.caption.copyWith(color: context.palette.textMuted), maxLines: 1),
  );
}
