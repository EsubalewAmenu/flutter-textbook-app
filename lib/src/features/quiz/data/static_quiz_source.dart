import 'dart:math';

import 'package:dio/dio.dart';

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
  final String title;
  final List<QuizQuestion> questions;

  const ChapterQuiz({
    required this.title,
    required this.questions,
  });
}

class GoogleSheetsQuizSource {
  const GoogleSheetsQuizSource();

  static const _driveFilePrefix = '1';
  static const _questionLimit = 10;

  bool hasQuiz(String? catalogQuiz) {
    return catalogQuiz != null && catalogQuiz.trim().isNotEmpty;
  }

  Future<ChapterQuiz> loadQuiz({
    required String catalogQuiz,
    required String title,
  }) async {
    final sheetId = _restoreGoogleSheetId(catalogQuiz);
    final uri = Uri.https(
      'docs.google.com',
      '/spreadsheets/d/$sheetId/gviz/tq',
      const {
        'tqx': 'out:csv',
        'sheet': 'Quiz',
      },
    );
    final response = await Dio().get<String>(
      uri.toString(),
      options: Options(responseType: ResponseType.plain),
    );
    final csv = response.data ?? '';
    final questions = _randomSample(_questionsFromCsv(csv));
    return ChapterQuiz(title: title, questions: questions);
  }

  List<QuizQuestion> _randomSample(List<QuizQuestion> questions) {
    if (questions.length <= _questionLimit) return questions;
    final shuffled = List<QuizQuestion>.of(questions)..shuffle(Random());
    return shuffled.take(_questionLimit).toList();
  }

  String _restoreGoogleSheetId(String catalogQuiz) {
    final trimmed = catalogQuiz.trim();
    if (trimmed.startsWith('_')) {
      return '$_driveFilePrefix${trimmed.substring(1)}';
    }
    if (trimmed.startsWith(_driveFilePrefix)) return trimmed;
    return '$_driveFilePrefix$trimmed';
  }

  List<QuizQuestion> _questionsFromCsv(String csv) {
    final rows = _parseCsv(csv);
    if (rows.length < 2) return const [];

    final headers = <String, int>{};
    for (var index = 0; index < rows.first.length; index++) {
      final header = _normalizeHeader(rows.first[index]);
      if (header.isNotEmpty) headers[header] = index;
    }

    final questions = <QuizQuestion>[];
    for (final row in rows.skip(1)) {
      final prompt = _cell(row, headers, const ['question', 'prompt']);
      if (prompt.isEmpty) continue;

      final options = [
        _cell(row, headers, const ['optiona', 'option1', 'a']),
        _cell(row, headers, const ['optionb', 'option2', 'b']),
        _cell(row, headers, const ['optionc', 'option3', 'c']),
        _cell(row, headers, const ['optiond', 'option4', 'd']),
      ].where((option) => option.isNotEmpty).toList();
      if (options.length < 2) continue;

      final correctIndex = _correctIndex(
        _cell(
          row,
          headers,
          const ['correctoption', 'correctanswer', 'answer', 'correct'],
        ),
        options,
      );
      if (correctIndex == null) continue;

      questions.add(
        QuizQuestion(
          prompt: prompt,
          options: options,
          correctOptionIndex: correctIndex,
          explanation: _cell(row, headers, const ['explanation', 'feedback']),
        ),
      );
    }

    return questions;
  }

  String _cell(
    List<String> row,
    Map<String, int> headers,
    List<String> names,
  ) {
    for (final name in names) {
      final index = headers[_normalizeHeader(name)];
      if (index != null && index < row.length) {
        return row[index].trim();
      }
    }
    return '';
  }

  String _normalizeHeader(String value) {
    return value.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '');
  }

  int? _correctIndex(String value, List<String> options) {
    final answer = value.trim();
    if (answer.isEmpty) return null;

    final normalizedAnswer = _normalizedAnswerValue(answer);
    final exactOptionIndex = options.indexWhere(
      (option) => _normalizedAnswerValue(option) == normalizedAnswer,
    );
    if (exactOptionIndex != -1) return exactOptionIndex;

    final numericAnswer = num.tryParse(normalizedAnswer);
    if (numericAnswer != null) {
      final numericOptionIndex = options.indexWhere((option) {
        final numericOption = num.tryParse(_normalizedAnswerValue(option));
        return numericOption != null && numericOption == numericAnswer;
      });
      if (numericOptionIndex != -1) return numericOptionIndex;
    }

    final letter = normalizedAnswer.toUpperCase();
    if (letter.length == 1) {
      final index = letter.codeUnitAt(0) - 'A'.codeUnitAt(0);
      if (index >= 0 && index < options.length) return index;
    }

    if (numericAnswer != null && numericAnswer % 1 == 0) {
      final index = numericAnswer.toInt();
      if (index >= 1 && index <= options.length) return index - 1;
    }

    return null;
  }

  String _normalizedAnswerValue(String value) {
    return _decodeHtmlEntities(value)
        .replaceAll(RegExp('<[^>]+>'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .toLowerCase();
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

  List<List<String>> _parseCsv(String csv) {
    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var inQuotes = false;

    for (var index = 0; index < csv.length; index++) {
      final char = csv[index];
      if (char == '"') {
        final nextIsQuote = index + 1 < csv.length && csv[index + 1] == '"';
        if (inQuotes && nextIsQuote) {
          cell.write('"');
          index += 1;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (char == ',' && !inQuotes) {
        row.add(cell.toString());
        cell.clear();
      } else if ((char == '\n' || char == '\r') && !inQuotes) {
        if (char == '\r' && index + 1 < csv.length && csv[index + 1] == '\n') {
          index += 1;
        }
        row.add(cell.toString());
        cell.clear();
        if (row.any((value) => value.trim().isNotEmpty)) {
          rows.add(row);
        }
        row = <String>[];
      } else {
        cell.write(char);
      }
    }

    row.add(cell.toString());
    if (row.any((value) => value.trim().isNotEmpty)) {
      rows.add(row);
    }
    return rows;
  }
}
