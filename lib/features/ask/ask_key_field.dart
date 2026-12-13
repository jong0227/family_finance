import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/ask.dart';
import '../../core/design/tokens.dart';

/// API 키 입력칸. 가려서 보이고, 자동완성·추천을 끄고, 저장하면 칸을 비운다.
class ApiKeyField extends ConsumerStatefulWidget {
  const ApiKeyField({super.key, this.onSaved});
  final VoidCallback? onSaved;

  @override
  ConsumerState<ApiKeyField> createState() => _ApiKeyFieldState();
}

class _ApiKeyFieldState extends ConsumerState<ApiKeyField> {
  final _c = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(apiKeyProvider.notifier).save(_c.text);
      _c.clear();
      widget.onSaved?.call();
    } catch (e) {
      // 입력한 키가 글에 섞이지 않도록 고정 문구만 쓴다.
      _error = '키를 저장하지 못했어요. 공백 없이 다시 붙여 넣어 주세요';
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _c,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          smartDashesType: SmartDashesType.disabled,
          smartQuotesType: SmartQuotesType.disabled,
          keyboardType: TextInputType.visiblePassword,
          autofillHints: const <String>[],
          decoration: const InputDecoration(labelText: 'Claude API 키', border: OutlineInputBorder()),
          onChanged: (_) => setState(() {}),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: AppGap.xs),
            child: Text(_error!, style: AppText.caption.copyWith(color: p.over)),
          ),
        const SizedBox(height: AppGap.sm),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(AppAsk.touch)),
          onPressed: _saving || _c.text.trim().isEmpty ? null : _save,
          child: const Text('저장'),
        ),
      ],
    );
  }
}
