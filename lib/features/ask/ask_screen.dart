import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/ask.dart';
import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import '../../domain/ask_model.dart' show ClaudeErrorKind;
import 'ask_key_field.dart';
import 'ask_settings.dart';

/// 물어보기 — Claude 에게 우리 집 돈을 묻는다. 키가 없으면 먼저 키를 넣는다.
class AskScreen extends ConsumerStatefulWidget {
  const AskScreen({super.key});

  @override
  ConsumerState<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends ConsumerState<AskScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send([String? text]) {
    final t = (text ?? _input.text).trim();
    if (t.isEmpty || ref.read(askControllerProvider).busy) return;
    _input.clear();
    ref.read(askControllerProvider.notifier).ask(t);
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
  });

  @override
  Widget build(BuildContext context) {
    final key = ref.watch(apiKeyProvider);
    final chat = ref.watch(askControllerProvider);
    ref.listen(askControllerProvider, (_, _) => _toEnd());
    final hasKey = key.value != null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('물어보기'),
        actions: [
          if (hasKey)
            IconButton(
              tooltip: '새 대화',
              onPressed: chat.busy || chat.entries.isEmpty
                  ? null
                  : ref.read(askControllerProvider.notifier).newConversation,
              icon: const Icon(Icons.add_comment_outlined),
            ),
          IconButton(tooltip: '설정', onPressed: () => showAskSettings(context), icon: const Icon(Icons.tune)),
        ],
      ),
      body: key.isLoading
          ? const Center(child: CircularProgressIndicator())
          : hasKey
          ? Column(
              children: [
                Expanded(
                  child: _Chat(scroll: _scroll, onPick: _send),
                ),
                _InputBar(controller: _input, busy: chat.busy, onSend: _send),
              ],
            )
          : const _KeySetup(),
    );
  }
}

class _KeySetup extends StatelessWidget {
  const _KeySetup();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget line(String t) => Padding(
      padding: const EdgeInsets.only(bottom: AppGap.sm),
      child: Text(t, style: AppText.body.copyWith(color: p.textSub)),
    );
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        SectionCard(
          title: 'Claude API 키를 넣어 주세요',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              line('Claude API 키를 넣으면 앱이 우리 집 숫자를 보고 답해요'),
              line('키는 이 폰에만 저장돼요'),
              line('질문할 때 잔액·거래 내역이 Anthropic으로 전송돼요'),
              line('요금은 API 사용량만큼 따로 나와요 (Claude 구독과 별개)'),
              line('키는 platform.claude.com 에서 만들어요'),
              const SizedBox(height: AppGap.xs),
              const ApiKeyField(),
            ],
          ),
        ),
      ],
    );
  }
}

class _Chat extends ConsumerWidget {
  const _Chat({required this.scroll, required this.onPick});
  final ScrollController scroll;
  final void Function(String) onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chat = ref.watch(askControllerProvider);
    final p = context.palette;
    if (chat.entries.isEmpty) {
      final chips = ref.watch(askSuggestionsProvider);
      return ListView(
        controller: scroll,
        padding: const EdgeInsets.all(AppGap.page),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          Text('우리 집 돈에 대해 물어보세요', style: AppText.title),
          const SizedBox(height: AppGap.xs),
          Text('질문할 때 잔액·거래 내역이 Anthropic으로 전송돼요. 대화는 앱을 끄면 사라져요', style: AppText.caption.copyWith(color: p.textSub)),
          const SizedBox(height: AppGap.md),
          Wrap(
            spacing: AppGap.sm,
            runSpacing: AppGap.sm,
            children: [for (final c in chips) ActionChip(label: Text(c), onPressed: () => onPick(c))],
          ),
        ],
      );
    }
    return ListView(
      controller: scroll,
      padding: const EdgeInsets.all(AppGap.page),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        for (final e in chat.entries) _Bubble(entry: e),
        if (chat.busy) const _Thinking(),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.entry});
  final ChatEntry entry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = entry.role == ChatRole.question;
    final err = entry.role == ChatRole.error;
    final bg = q ? p.accent : (err ? p.overBg : p.surface);
    final fg = q ? p.onInk : (err ? p.over : p.ink);
    final style = AppText.body.copyWith(color: fg);
    return LayoutBuilder(
      builder: (context, c) => Align(
        alignment: q ? Alignment.centerRight : Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppGap.xs),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: c.maxWidth * AppAsk.bubbleMaxFraction),
            child: DecoratedBox(
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.xl)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppGap.lg, vertical: AppGap.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (q) Text(entry.text, style: style) else SelectableText(entry.text, style: style),
                    if (entry.meta != null && entry.meta!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: AppGap.xs),
                        child: Text(entry.meta!, style: AppText.caption.copyWith(color: p.textMuted).tnum),
                      ),
                    if (entry.errorKind == ClaudeErrorKind.badKey || entry.errorKind == ClaudeErrorKind.noKey)
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: p.over,
                          minimumSize: const Size(AppAsk.touch, AppAsk.touch),
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: () => showAskSettings(context, editKey: true),
                        child: const Text('키 설정으로 가기'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Thinking extends StatelessWidget {
  const _Thinking();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppGap.xs),
      child: Row(
        children: [
          SizedBox(
            width: AppSize.icon,
            height: AppSize.icon,
            child: CircularProgressIndicator(strokeWidth: AppAsk.spinnerStroke, color: p.accent),
          ),
          const SizedBox(width: AppGap.sm),
          Text('생각하는 중…', style: AppText.body.copyWith(color: p.textSub)),
        ],
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  const _InputBar({required this.controller, required this.busy, required this.onSend});
  final TextEditingController controller;
  final bool busy;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: p.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppGap.page, AppGap.sm, AppGap.sm, AppGap.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  minLines: 1,
                  maxLines: AppAsk.inputMaxLines,
                  textInputAction: TextInputAction.newline,
                  decoration: const InputDecoration(
                    hintText: '예: 이번 주말에 20만 원 써도 돼?',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller,
                builder: (_, v, _) => IconButton.filled(
                  tooltip: '보내기',
                  constraints: const BoxConstraints.tightFor(width: AppAsk.touch, height: AppAsk.touch),
                  onPressed: busy || v.text.trim().isEmpty ? null : onSend,
                  icon: const Icon(Icons.arrow_upward),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
