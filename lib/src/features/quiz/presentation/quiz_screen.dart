import 'package:flutter/material.dart';
import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:flutter_ebook_app/src/features/quiz/data/static_quiz_source.dart';

class QuizScreen extends StatefulWidget {
  final String quiz;
  final String title;

  const QuizScreen({
    super.key,
    required this.quiz,
    required this.title,
  });

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  static const _quizSource = GoogleSheetsQuizSource();

  late Future<ChapterQuiz> _quizFuture = _loadQuiz();
  List<int?> _answers = const [];
  bool _submitted = false;
  bool _submitting = false;

  Future<ChapterQuiz> _loadQuiz() {
    return _quizSource.loadQuiz(
      catalogQuiz: widget.quiz,
      title: widget.title,
    );
  }

  int _score(ChapterQuiz quiz) {
    var score = 0;
    for (var index = 0; index < quiz.questions.length; index++) {
      if (_answers[index] == quiz.questions[index].correctOptionIndex) {
        score += 1;
      }
    }
    return score;
  }

  bool get _allAnswered => _answers.every((answer) => answer != null);

  void _syncAnswerSlots(ChapterQuiz quiz) {
    if (_answers.length == quiz.questions.length) return;
    _answers = List<int?>.filled(quiz.questions.length, null);
    _submitted = false;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ChapterQuiz>(
      future: _quizFuture,
      builder: (context, snapshot) {
        final title = snapshot.data?.title ?? widget.title;
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: Column(
            children: [
              const AdaptiveAdBanner(placement: AdBannerPlacement.quiz),
              Expanded(child: _buildBody(context, snapshot)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    AsyncSnapshot<ChapterQuiz> snapshot,
  ) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const Center(child: CircularProgressIndicator());
    }

    if (snapshot.hasError) {
      return _MessageView(
        icon: Icons.cloud_off_rounded,
        message: 'Could not load this quiz. Please check your connection.',
        action: TextButton.icon(
          onPressed: () {
            setState(() {
              _quizFuture = _loadQuiz();
            });
          },
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Retry'),
        ),
      );
    }

    final quiz = snapshot.data;
    if (quiz == null || quiz.questions.isEmpty) {
      return const _MessageView(
        icon: Icons.quiz_outlined,
        message: 'No quiz questions are available yet.',
      );
    }

    _syncAnswerSlots(quiz);
    final questions = quiz.questions;
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_submitted)
          Card(
            margin: const EdgeInsets.only(bottom: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.workspace_premium_rounded,
                    color: theme.colorScheme.secondary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Score: ${_score(quiz)} of ${questions.length}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        for (var index = 0; index < questions.length; index++)
          _QuestionCard(
            questionNumber: index + 1,
            question: questions[index],
            selectedOptionIndex: _answers[index],
            submitted: _submitted,
            onChanged: (optionIndex) {
              if (_submitted) return;
              setState(() => _answers[index] = optionIndex);
            },
          ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _allAnswered && !_submitting && !_submitted
              ? _submitAnswers
              : null,
          icon: _submitting
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check_circle_rounded),
          label: Text(
            _submitting
                ? 'Preparing result'
                : _submitted
                    ? 'Submitted'
                    : 'Submit answers',
          ),
        ),
        if (_submitted)
          TextButton.icon(
            onPressed: () {
              setState(() {
                _answers = List<int?>.filled(questions.length, null);
                _submitted = false;
              });
            },
            icon: const Icon(Icons.replay_rounded),
            label: const Text('Try again'),
          ),
      ],
    );
  }

  Future<void> _submitAnswers() async {
    final continueToAd = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('View your result'),
            content: const Text(
              'Watch a short ad before viewing your quiz result.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Not now'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Continue'),
              ),
            ],
          ),
        ) ??
        false;
    if (!continueToAd || !mounted) return;

    setState(() => _submitting = true);
    final result = await AdService.instance.showQuizRewardedAd();
    if (!mounted) return;
    setState(() => _submitting = false);

    if (result == RewardedAdResult.dismissed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Complete the ad to view your result.')),
      );
      return;
    }
    setState(() => _submitted = true);
  }
}

class _MessageView extends StatelessWidget {
  final IconData icon;
  final String message;
  final Widget? action;

  const _MessageView({
    required this.icon,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: theme.colorScheme.secondary),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            if (action != null) ...[
              const SizedBox(height: 8),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _OptionRow({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final iconColor = selected
        ? theme.colorScheme.secondary
        : theme.iconTheme.color?.withValues(alpha: 0.72);

    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: iconColor,
            ),
            const SizedBox(width: 10),
            Expanded(child: _HtmlText(label)),
          ],
        ),
      ),
    );
  }
}

class _QuestionCard extends StatelessWidget {
  final int questionNumber;
  final QuizQuestion question;
  final int? selectedOptionIndex;
  final bool submitted;
  final ValueChanged<int> onChanged;

  const _QuestionCard({
    required this.questionNumber,
    required this.question,
    required this.selectedOptionIndex,
    required this.submitted,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCorrect = selectedOptionIndex == question.correctOptionIndex;

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Question $questionNumber',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.secondary,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            _HtmlText(
              question.prompt,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            for (var index = 0; index < question.options.length; index++)
              _OptionRow(
                label: question.options[index],
                selected: selectedOptionIndex == index,
                enabled: !submitted,
                onTap: () => onChanged(index),
              ),
            if (submitted) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    isCorrect
                        ? Icons.check_circle_rounded
                        : Icons.cancel_rounded,
                    color: isCorrect ? Colors.green : Colors.red,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _HtmlText(
                      isCorrect
                          ? 'Correct'
                          : 'Correct answer: '
                              '${question.options[question.correctOptionIndex]}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              if (question.explanation.isNotEmpty) ...[
                const SizedBox(height: 6),
                _HtmlText(question.explanation),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _HtmlText extends StatelessWidget {
  final String data;
  final TextStyle? style;

  const _HtmlText(this.data, {this.style});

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

      final closing = match.group(1) == '/';
      final tag = match.group(2)!.toLowerCase();
      _handleTag(spans, tag, closing);
      cursor = match.end;
    }

    if (cursor < source.length) {
      _addText(spans, source.substring(cursor));
    }

    return spans;
  }

  void _handleTag(List<InlineSpan> spans, String tag, bool closing) {
    if (tag == 'br') {
      _addText(spans, '\n');
      return;
    }

    if (tag == 'p' && !closing && spans.isNotEmpty) {
      _addText(spans, '\n');
    }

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
    final decoded = _decodeHtmlEntities(text);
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

  String _decodeHtmlEntities(String value) {
    return value
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'");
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
