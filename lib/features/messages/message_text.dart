import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/links.dart';
import 'messages_models.dart';

/// Message text with bold/italic/underline/strike, lists, headings and
/// (http/https) links. Selectable, so it can be copied.
class MessageText extends StatefulWidget {
  const MessageText({super.key, required this.lines});

  final List<TextLine> lines;

  @override
  State<MessageText> createState() => _MessageTextState();
}

class _MessageTextState extends State<MessageText> {
  final _recognizers = <TapGestureRecognizer>[];

  void _clear() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final theme = Theme.of(context);
    final base = theme.textTheme.bodyLarge;
    final spans = <InlineSpan>[];
    var number = 0;
    for (var i = 0; i < widget.lines.length; i++) {
      final line = widget.lines[i];
      if (i > 0) spans.add(const TextSpan(text: '\n'));
      number = line.kind == LineKind.ordered ? number + 1 : 0;
      final prefix = switch (line.kind) {
        LineKind.bullet => '•  ',
        LineKind.ordered => '$number.  ',
        _ => '',
      };
      if (prefix.isNotEmpty) spans.add(TextSpan(text: prefix));
      final heading = line.kind == LineKind.heading;
      for (final r in line.runs) {
        TapGestureRecognizer? tap;
        if (r.link case final url?) {
          tap = TapGestureRecognizer()..onTap = () => openLink(context, url);
          _recognizers.add(tap);
        }
        spans.add(
          TextSpan(
            text: r.text,
            recognizer: tap,
            style: TextStyle(
              fontWeight: r.bold || heading ? FontWeight.bold : null,
              fontStyle: r.italic ? FontStyle.italic : null,
              fontSize: heading ? (base?.fontSize ?? 16) * 1.15 : null,
              color: tap != null ? theme.colorScheme.primary : null,
              decoration: TextDecoration.combine([
                if (r.underline || tap != null) TextDecoration.underline,
                if (r.strike) TextDecoration.lineThrough,
              ]),
            ),
          ),
        );
      }
    }
    return SelectableText.rich(TextSpan(style: base, children: spans));
  }
}
