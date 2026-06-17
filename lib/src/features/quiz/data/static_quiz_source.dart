class QuizQuestion {
  final String prompt;
  final List<String> options;
  final int correctOptionIndex;
  final String explanation;

  const QuizQuestion({
    required this.prompt,
    required this.options,
    required this.correctOptionIndex,
    required this.explanation,
  });
}

class ChapterQuiz {
  final String chapterId;
  final String title;
  final List<QuizQuestion> questions;

  const ChapterQuiz({
    required this.chapterId,
    required this.title,
    required this.questions,
  });
}

class StaticQuizSource {
  const StaticQuizSource();

  static const Map<String, ChapterQuiz> _quizzes = {
    'pdf-high-school-grade10nc-biology-pdf-chapter-1': ChapterQuiz(
      chapterId: 'pdf-high-school-grade10nc-biology-pdf-chapter-1',
      title: 'Biology Chapter 1 Quiz',
      questions: [
        QuizQuestion(
          prompt: 'What is the basic structural and functional unit of life?',
          options: ['Atom', 'Cell', 'Tissue', 'Organ'],
          correctOptionIndex: 1,
          explanation: 'Cells are the smallest living units that perform life '
              'processes.',
        ),
        QuizQuestion(
          prompt: 'Which organelle is mainly responsible for photosynthesis?',
          options: ['Mitochondrion', 'Nucleus', 'Chloroplast', 'Ribosome'],
          correctOptionIndex: 2,
          explanation: 'Chloroplasts contain chlorophyll and capture light '
              'energy during photosynthesis.',
        ),
        QuizQuestion(
          prompt: 'True or false: A hypothesis is a testable explanation.',
          options: ['True', 'False'],
          correctOptionIndex: 0,
          explanation: 'A useful hypothesis can be tested by observation or '
              'experiment.',
        ),
      ],
    ),
    'pdf-high-school-grade11nc-biology-pdf-chapter-1': ChapterQuiz(
      chapterId: 'pdf-high-school-grade11nc-biology-pdf-chapter-1',
      title: 'Biology Chapter 1 Quiz',
      questions: [
        QuizQuestion(
          prompt: 'Which molecule carries genetic information in most cells?',
          options: ['DNA', 'Starch', 'Glucose', 'Lipid'],
          correctOptionIndex: 0,
          explanation: 'DNA stores hereditary information used by living '
              'organisms.',
        ),
        QuizQuestion(
          prompt:
              'Which process produces two genetically identical body cells?',
          options: ['Meiosis', 'Mitosis', 'Fertilization', 'Pollination'],
          correctOptionIndex: 1,
          explanation: 'Mitosis produces two daughter cells with the same '
              'chromosome set.',
        ),
      ],
    ),
  };

  bool hasQuiz(String? chapterId) {
    return chapterId != null && _quizzes.containsKey(chapterId);
  }

  ChapterQuiz? quizForChapter(String? chapterId) {
    if (chapterId == null) return null;
    return _quizzes[chapterId];
  }
}
