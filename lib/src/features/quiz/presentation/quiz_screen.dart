import 'package:flutter/material.dart';
import 'package:flutter_ebook_app/src/features/quiz/data/static_quiz_source.dart';

class QuizScreen extends StatefulWidget {
  final ChapterQuiz quiz;

  const QuizScreen({
    super.key,
    required this.quiz,
  });

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  late final List<int?> _answers =
      List<int?>.filled(widget.quiz.questions.length, null);
  bool _submitted = false;

  int get _score {
    var score = 0;
    for (var index = 0; index < widget.quiz.questions.length; index++) {
      if (_answers[index] == widget.quiz.questions[index].correctOptionIndex) {
        score += 1;
      }
    }
    return score;
  }

  bool get _allAnswered => _answers.every((answer) => answer != null);

  @override
  Widget build(BuildContext context) {
    final questions = widget.quiz.questions;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.quiz.title),
      ),
      body: ListView(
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
                        'Score: $_score of ${questions.length}',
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
            onPressed: _allAnswered
                ? () {
                    setState(() => _submitted = true);
                  }
                : null,
            icon: const Icon(Icons.check_circle_rounded),
            label: Text(_submitted ? 'Submitted' : 'Submit answers'),
          ),
          if (_submitted)
            TextButton.icon(
              onPressed: () {
                setState(() {
                  for (var index = 0; index < _answers.length; index++) {
                    _answers[index] = null;
                  }
                  _submitted = false;
                });
              },
              icon: const Icon(Icons.replay_rounded),
              label: const Text('Try again'),
            ),
        ],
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
            Expanded(child: Text(label)),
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
            Text(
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
                    child: Text(
                      isCorrect
                          ? 'Correct'
                          : 'Correct answer: '
                              '${question.options[question.correctOptionIndex]}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(question.explanation),
            ],
          ],
        ),
      ),
    );
  }
}
