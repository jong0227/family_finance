import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/ask.dart';
import '../../core/design/tokens.dart';
import '../../domain/ask_model.dart';
import 'ask_key_field.dart';

Future<void> showAskSettings(BuildContext context, {bool editKey = false}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _AskSettings(startEditing: editKey),
);

class _AskSettings extends ConsumerStatefulWidget {
  const _AskSettings({required this.startEditing});
  final bool startEditing;

  @override
  ConsumerState<_AskSettings> createState() => _AskSettingsState();
}

class _AskSettingsState extends ConsumerState<_AskSettings> {
  late bool _editing = widget.startEditing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final model = ref.watch(askModelProvider);
    final suffix = ref.watch(apiKeyProvider).value;
    final cost = ref.watch(askCostProvider);
    final busy = ref.watch(askControllerProvider).busy;
    final sub = AppText.caption.copyWith(color: p.textSub);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppGap.page,
        AppGap.lg,
        AppGap.page,
        AppGap.lg + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('물어보기 설정', style: AppText.title),
          const SizedBox(height: AppGap.lg),
          Text('답하는 방식', style: AppText.label),
          const SizedBox(height: AppGap.sm),
          SegmentedButton<AskModel>(
            showSelectedIcon: false,
            segments: [for (final m in AskModel.values) ButtonSegment(value: m, label: Text(m.label))],
            selected: {model},
            onSelectionChanged: busy ? null : (s) => ref.read(askModelProvider.notifier).set(s.first),
          ),
          Padding(
            padding: const EdgeInsets.only(top: AppGap.xs),
            child: Text('바꾸면 새 대화가 시작돼요', style: sub),
          ),
          const SizedBox(height: AppGap.lg),
          Text('API 키', style: AppText.label),
          const SizedBox(height: AppGap.xs),
          if (suffix != null && !_editing)
            Row(
              children: [
                Expanded(child: Text('저장됨 · 끝 $suffix', style: AppText.body)),
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(AppAsk.touch, AppAsk.touch)),
                  onPressed: () => setState(() => _editing = true),
                  child: const Text('바꾸기'),
                ),
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(AppAsk.touch, AppAsk.touch)),
                  onPressed: () => ref.read(apiKeyProvider.notifier).clear(),
                  child: const Text('지우기'),
                ),
              ],
            )
          else
            ApiKeyField(onSaved: () => setState(() => _editing = false)),
          const SizedBox(height: AppGap.lg),
          Text('이번 달 사용액 (추정)', style: AppText.label),
          const SizedBox(height: AppGap.xs),
          Text(costLabel(cost), style: AppText.body.tnum),
          Text('실제 청구와 다를 수 있어요. 이 폰에서 쓴 것만 더해요', style: sub),
        ],
      ),
    );
  }
}
