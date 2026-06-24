import 'package:flutter/material.dart';

class QuizHtmlText extends StatelessWidget {
  final String data;
  final TextStyle? style;

  const QuizHtmlText(this.data, {super.key, this.style});

  @override
  Widget build(BuildContext context) {
    final defaultStyle = DefaultTextStyle.of(context).style;
    final effectiveStyle = defaultStyle.merge(style);
    return RichText(
      text: TextSpan(
        style: effectiveStyle,
        children: _InlineHtmlParser(data, effectiveStyle).parse(),
      ),
    );
  }
}

class _InlineHtmlParser {
  final String source;
  final TextStyle baseStyle;
  final List<_InlineHtmlState> _stack = [const _InlineHtmlState()];

  _InlineHtmlParser(this.source, this.baseStyle);

  List<InlineSpan> parse() {
    final spans = <InlineSpan>[];
    final tagPattern = RegExp(r'<\s*(/?)\s*([a-zA-Z0-9]+)(?:\s+[^>]*)?>');
    var cursor = 0;
    for (final match in tagPattern.allMatches(source)) {
      if (match.start > cursor) {
        _addText(spans, source.substring(cursor, match.start));
      }
      _handleTag(spans, match.group(2)!.toLowerCase(), match.group(1) == '/');
      cursor = match.end;
    }
    if (cursor < source.length) _addText(spans, source.substring(cursor));
    return spans;
  }

  void _handleTag(List<InlineSpan> spans, String tag, bool closing) {
    if (tag == 'br') {
      _addText(spans, '\n');
      return;
    }
    if (tag == 'p' && !closing && spans.isNotEmpty) _addText(spans, '\n');
    if (closing) {
      if (_stack.length > 1) _stack.removeLast();
      if (tag == 'p') _addText(spans, '\n');
      return;
    }
    final current = _stack.last;
    switch (tag) {
      case 'b':
      case 'strong':
        _stack.add(current.copyWith(bold: true));
      case 'i':
      case 'em':
        _stack.add(current.copyWith(italic: true));
      case 'u':
        _stack.add(current.copyWith(underline: true));
      case 'sub':
        _stack.add(current.copyWith(script: _HtmlScript.sub));
      case 'sup':
        _stack.add(current.copyWith(script: _HtmlScript.sup));
      default:
    }
  }

  void _addText(List<InlineSpan> spans, String text) {
    final decoded = text
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'");
    if (decoded.isEmpty) return;
    final state = _stack.last;
    final textStyle = state.applyTo(baseStyle);
    if (state.script == _HtmlScript.none) {
      spans.add(TextSpan(text: decoded, style: textStyle));
      return;
    }
    final fontSize = textStyle.fontSize ?? baseStyle.fontSize ?? 14;
    final dy =
        state.script == _HtmlScript.sup ? -fontSize * 0.35 : fontSize * 0.2;
    spans.add(
      WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: Transform.translate(
          offset: Offset(0, dy),
          child: Text(
            decoded,
            textScaler: TextScaler.noScaling,
            style: textStyle.copyWith(fontSize: fontSize * 0.72),
          ),
        ),
      ),
    );
  }
}

enum _HtmlScript { none, sub, sup }

class _InlineHtmlState {
  final bool bold;
  final bool italic;
  final bool underline;
  final _HtmlScript script;

  const _InlineHtmlState({
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.script = _HtmlScript.none,
  });

  _InlineHtmlState copyWith({
    bool? bold,
    bool? italic,
    bool? underline,
    _HtmlScript? script,
  }) {
    return _InlineHtmlState(
      bold: bold ?? this.bold,
      italic: italic ?? this.italic,
      underline: underline ?? this.underline,
      script: script ?? this.script,
    );
  }

  TextStyle applyTo(TextStyle style) {
    return style.copyWith(
      fontWeight: bold ? FontWeight.w700 : style.fontWeight,
      fontStyle: italic ? FontStyle.italic : style.fontStyle,
      decoration: underline ? TextDecoration.underline : style.decoration,
    );
  }
}
