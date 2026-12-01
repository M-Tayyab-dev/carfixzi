import 'package:flutter/material.dart';

/// Renders the light Markdown that AI replies use (headings, **bold**, *italic*,
/// `code`, bullet / numbered lists, tables, links) as clean formatted text, so
/// users never see raw `**`, `#` or `|` symbols.
class ChatRichText extends StatelessWidget {
  final String text;
  final TextStyle style;

  const ChatRichText(this.text, {super.key, required this.style});

  static final _tableSeparator = RegExp(r'^\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?$');
  static final _rule = RegExp(r'^(\*{3,}|-{3,}|_{3,})$');
  static final _heading = RegExp(r'^(#{1,6})\s+(.*)$');
  static final _bullet = RegExp(r'^([-*+•])\s+(.*)$');
  static final _numbered = RegExp(r'^(\d+)[.)]\s+(.*)$');
  static final _inline = RegExp(r'(\*\*|__)(.+?)\1|`([^`]+)`|\[([^\]]+)\]\(([^)]+)\)|(?<![\w*])[*_]([^*_\n]+)[*_](?![\w*])');

  @override
  Widget build(BuildContext context) {
    final lines = text.replaceAll('\r\n', '\n').split('\n');
    final blocks = <Widget>[];
    var inCode = false;

    for (final raw in lines) {
      final line = raw.trimRight();
      final trimmed = line.trim();

      if (trimmed.startsWith('```')) {
        inCode = !inCode;
        continue;
      }
      if (inCode) {
        blocks.add(Text(line, style: style.copyWith(fontFamily: 'monospace')));
        continue;
      }
      if (trimmed.isEmpty) {
        blocks.add(const SizedBox(height: 6));
        continue;
      }
      if (_rule.hasMatch(trimmed) || _tableSeparator.hasMatch(trimmed)) continue;

      final heading = _heading.firstMatch(trimmed);
      if (heading != null) {
        final level = heading.group(1)!.length;
        blocks.add(Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 2),
          child: Text.rich(
            TextSpan(children: _inlineSpans(heading.group(2)!)),
            style: style.copyWith(
              fontWeight: FontWeight.w800,
              fontSize: (style.fontSize ?? 14) + (level <= 2 ? 3 : 1),
            ),
          ),
        ));
        continue;
      }

      // Table row: show cells separated by a dot.
      if (trimmed.startsWith('|') && trimmed.endsWith('|')) {
        final cells = trimmed.substring(1, trimmed.length - 1).split('|').map((c) => c.trim()).where((c) => c.isNotEmpty);
        blocks.add(Text.rich(TextSpan(children: _inlineSpans(cells.join('  ·  '))), style: style));
        continue;
      }

      final indent = (line.length - line.trimLeft().length) >= 2 ? 16.0 : 0.0;
      final bullet = _bullet.firstMatch(trimmed);
      final numbered = _numbered.firstMatch(trimmed);
      if (bullet != null || numbered != null) {
        final marker = bullet != null ? '•' : '${numbered!.group(1)}.';
        final body = bullet != null ? bullet.group(2)! : numbered!.group(2)!;
        blocks.add(Padding(
          padding: EdgeInsets.only(left: indent, top: 1, bottom: 1),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 20, child: Text(marker, style: style.copyWith(fontWeight: FontWeight.w700))),
              Expanded(child: Text.rich(TextSpan(children: _inlineSpans(body)), style: style)),
            ],
          ),
        ));
        continue;
      }

      blocks.add(Padding(
        padding: EdgeInsets.only(left: indent),
        child: Text.rich(TextSpan(children: _inlineSpans(trimmed)), style: style),
      ));
    }

    // Drop leading/trailing spacers.
    while (blocks.isNotEmpty && blocks.first is SizedBox) {
      blocks.removeAt(0);
    }
    while (blocks.isNotEmpty && blocks.last is SizedBox) {
      blocks.removeLast();
    }

    return SelectionArea(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: blocks),
    );
  }

  List<InlineSpan> _inlineSpans(String input) {
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in _inline.allMatches(input)) {
      if (m.start > last) spans.add(TextSpan(text: input.substring(last, m.start)));
      if (m.group(2) != null) {
        spans.add(TextSpan(text: m.group(2), style: const TextStyle(fontWeight: FontWeight.w700)));
      } else if (m.group(3) != null) {
        spans.add(TextSpan(
          text: m.group(3),
          style: TextStyle(fontFamily: 'monospace', backgroundColor: Colors.black.withOpacity(0.06)),
        ));
      } else if (m.group(4) != null) {
        spans.add(TextSpan(text: m.group(4), style: const TextStyle(decoration: TextDecoration.underline)));
      } else if (m.group(6) != null) {
        spans.add(TextSpan(text: m.group(6), style: const TextStyle(fontStyle: FontStyle.italic)));
      }
      last = m.end;
    }
    if (last < input.length) spans.add(TextSpan(text: input.substring(last)));
    return spans;
  }
}
