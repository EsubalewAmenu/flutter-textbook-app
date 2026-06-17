import 'package:flutter/material.dart';
import 'package:flutter_ebook_app/src/features/quiz/data/static_quiz_source.dart';

class QuizScreen extends StatefulWidget {
  final String quizSheetId;
  final String title;

  const QuizScreen({
    super.key,
    required this.quizSheetId,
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

  Future<ChapterQuiz> _loadQuiz() {
    return _quizSource.loadQuiz(
      catalogSheetId: widget.quizSheetId,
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
          body: _buildBody(context, snapshot),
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
              if (question.explanation.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(question.explanation),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
