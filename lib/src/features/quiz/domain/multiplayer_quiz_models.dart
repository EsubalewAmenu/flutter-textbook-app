class MultiplayerQuizRoom {
  final String id;
  final String code;
  final String title;
  final String hostUid;
  final String status;
  final String phase;
  final int currentRound;
  final int questionCount;
  final int playerCount;
  final int maxPlayers;
  final int questionDurationMs;
  final MultiplayerQuestion? currentQuestion;
  final int? correctOption;
  final String explanation;
  final DateTime? phaseEndsAt;

  const MultiplayerQuizRoom({
    required this.id,
    required this.code,
    required this.title,
    required this.hostUid,
    required this.status,
    required this.phase,
    required this.currentRound,
    required this.questionCount,
    required this.playerCount,
    required this.maxPlayers,
    required this.questionDurationMs,
    required this.currentQuestion,
    required this.correctOption,
    required this.explanation,
    required this.phaseEndsAt,
  });

  bool get isLobby => status == 'lobby';
  bool get isFinished => status == 'finished';
  bool get isCancelled => status == 'cancelled';
}

class MultiplayerQuestion {
  final String prompt;
  final List<String> options;

  const MultiplayerQuestion({
    required this.prompt,
    required this.options,
  });
}

class MultiplayerQuizPlayer {
  final String uid;
  final String displayName;
  final String? photoUrl;
  final bool active;
  final bool connected;
  final int score;
  final int totalTimeMs;
  final int answeredRound;
  final bool? lastCorrect;

  const MultiplayerQuizPlayer({
    required this.uid,
    required this.displayName,
    required this.photoUrl,
    required this.active,
    required this.connected,
    required this.score,
    required this.totalTimeMs,
    required this.answeredRound,
    required this.lastCorrect,
  });
}

class MultiplayerRoomReference {
  final String roomId;
  final String code;

  const MultiplayerRoomReference({required this.roomId, required this.code});
}

class MultiplayerQuizException implements Exception {
  final String message;

  const MultiplayerQuizException(this.message);

  @override
  String toString() => message;
}
