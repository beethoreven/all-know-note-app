// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme.dart';
import 'common.dart';

/// Two steps before something is deleted: a question, then [phrase] has to be typed.
Future<bool> confirmDeletion(BuildContext context, {required String question, required String phrase, String? note}) async {
  final first = await confirmDialog(context, message: question, confirm: '刪除', danger: true);
  if (!first || !context.mounted) return false;
  return await showDialog<bool>(context: context, builder: (_) => _TypeDialog(phrase: phrase, note: note)) ?? false;
}

class _TypeDialog extends StatefulWidget {
  const _TypeDialog({required this.phrase, this.note});

  final String phrase;
  final String? note;

  @override
  State<_TypeDialog> createState() => _TypeDialogState();
}

class _TypeDialogState extends State<_TypeDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ok = _text.text.trim() == widget.phrase;
    return AlertDialog(
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${widget.note == null ? '' : '${widget.note}\n'}請輸入「${widget.phrase}」確認。'),
        const SizedBox(height: 12),
        TextField(
          controller: _text,
          autofocus: true,
          maxLines: 1,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: widget.phrase),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: c.danger, foregroundColor: Colors.white),
          onPressed: ok ? () => Navigator.pop(context, true) : null,
          child: const Text('刪除'),
        ),
      ],
    );
  }
}

/// Asks for one line of text. Null when cancelled. [submit] throws when it can't be taken; its message
/// shows under the field.
Future<String?> askText(BuildContext context,
        {required String title,
        String initial = '',
        required int maxLength,
        String? hint,
        String confirm = '確定',
        Future<void> Function(String text)? submit}) =>
    showDialog<String>(
        context: context,
        builder: (_) => _TextDialog(
            title: title, initial: initial, maxLength: maxLength, hint: hint, confirm: confirm, submit: submit));

class _TextDialog extends StatefulWidget {
  const _TextDialog(
      {required this.title,
      required this.initial,
      required this.maxLength,
      required this.hint,
      required this.confirm,
      required this.submit});

  final String title, initial, confirm;
  final int maxLength;
  final String? hint;
  final Future<void> Function(String text)? submit;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _text = TextEditingController(text: widget.initial);
  String? _problem;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _ok() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.submit?.call(_text.text);
      if (mounted) Navigator.pop(context, _text.text);
    } catch (e) {
      if (mounted) setState(() => _problem = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _text,
          autofocus: true,
          maxLines: 1,
          maxLength: widget.maxLength,
          onSubmitted: (_) => _ok(),
          decoration: InputDecoration(hintText: widget.hint, errorText: _problem, errorMaxLines: 3),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(onPressed: _busy ? null : _ok, child: Text(widget.confirm)),
        ],
      );
}
