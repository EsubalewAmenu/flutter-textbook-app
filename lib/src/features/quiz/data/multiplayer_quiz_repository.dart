import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:flutter_ebook_app/src/features/quiz/domain/domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final multiplayerQuizRepositoryProvider = Provider<MultiplayerQuizRepository>(
  (_) => MultiplayerQuizRepository(
    firestore: FirebaseFirestore.instance,
    functions: AppFirebase.functions,
  ),
);

class MultiplayerQuizRepository {
  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;

  const MultiplayerQuizRepository({
    required FirebaseFirestore firestore,
    required FirebaseFunctions functions,
  })  : _firestore = firestore,
        _functions = functions;

  Future<MultiplayerRoomReference> createRoom({
    required String quizKey,
    required String title,
  }) async {
    final data =
        await _call('createRoom', {'quizKey': quizKey, 'title': title});
    return MultiplayerRoomReference(
      roomId: data['roomId'] as String,
      code: data['code'] as String,
    );
  }

  Future<MultiplayerRoomReference> joinRoom(String code) async {
    final data = await _call('joinRoom', {'code': code.trim().toUpperCase()});
    return MultiplayerRoomReference(
      roomId: data['roomId'] as String,
      code: data['code'] as String,
    );
  }

  Future<void> startGame(String roomId) =>
      _call('startGame', {'roomId': roomId});

  Future<void> submitAnswer(String roomId, int selectedOption) => _call(
        'submitAnswer',
        {'roomId': roomId, 'selectedOption': selectedOption},
      );

  Future<void> advanceGame(String roomId) =>
      _call('advanceGame', {'roomId': roomId});

  Future<void> leaveRoom(String roomId) =>
      _call('leaveRoom', {'roomId': roomId});

  Stream<MultiplayerQuizRoom?> watchRoom(String roomId) {
    return _firestore
        .collection('rooms')
        .doc(roomId)
        .snapshots()
        .map((snapshot) {
      if (!snapshot.exists || snapshot.data() == null) return null;
      final data = snapshot.data()!;
      final rawQuestion = data['currentQuestion'];
      MultiplayerQuestion? question;
      if (rawQuestion is Map) {
        final map = Map<String, dynamic>.from(rawQuestion);
        question = MultiplayerQuestion(
          prompt: map['prompt'] as String? ?? '',
          options: (map['options'] as List<dynamic>? ?? const [])
              .map((option) => option.toString())
              .toList(),
        );
      }
      return MultiplayerQuizRoom(
        id: snapshot.id,
        code: data['code'] as String? ?? '',
        title: data['title'] as String? ?? 'Multiplayer Quiz',
        hostUid: data['hostUid'] as String? ?? '',
        status: data['status'] as String? ?? 'lobby',
        phase: data['phase'] as String? ?? 'lobby',
        currentRound: (data['currentRound'] as num?)?.toInt() ?? -1,
        questionCount: (data['questionCount'] as num?)?.toInt() ?? 0,
        playerCount: (data['playerCount'] as num?)?.toInt() ?? 0,
        maxPlayers: (data['maxPlayers'] as num?)?.toInt() ?? 8,
        questionDurationMs:
            (data['questionDurationMs'] as num?)?.toInt() ?? 20000,
        currentQuestion: question,
        correctOption: (data['correctOption'] as num?)?.toInt(),
        explanation: data['explanation'] as String? ?? '',
        phaseEndsAt: (data['phaseEndsAt'] as Timestamp?)?.toDate(),
      );
    });
  }

  Stream<List<MultiplayerQuizPlayer>> watchPlayers(String roomId) {
    return _firestore
        .collection('rooms')
        .doc(roomId)
        .collection('players')
        .where('active', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
      final players = snapshot.docs.map((doc) {
        final data = doc.data();
        return MultiplayerQuizPlayer(
          uid: doc.id,
          displayName: data['displayName'] as String? ?? 'Player',
          photoUrl: data['photoUrl'] as String?,
          active: data['active'] as bool? ?? false,
          connected: data['connected'] as bool? ?? false,
          score: (data['score'] as num?)?.toInt() ?? 0,
          totalTimeMs: (data['totalTimeMs'] as num?)?.toInt() ?? 0,
          answeredRound: (data['answeredRound'] as num?)?.toInt() ?? -1,
          lastCorrect: data['lastCorrect'] as bool?,
        );
      }).toList();
      players.sort(_comparePlayers);
      return players;
    });
  }

  Future<Map<String, dynamic>> _call(
    String functionName,
    Map<String, dynamic> data,
  ) async {
    try {
      final result = await _functions.httpsCallable(functionName).call(data);
      return Map<String, dynamic>.from(result.data as Map);
    } on FirebaseFunctionsException catch (error) {
      throw MultiplayerQuizException(
        error.message ??
            'The multiplayer service could not complete this request.',
      );
    }
  }

  static int _comparePlayers(
    MultiplayerQuizPlayer first,
    MultiplayerQuizPlayer second,
  ) {
    final score = second.score.compareTo(first.score);
    if (score != 0) return score;
    final time = first.totalTimeMs.compareTo(second.totalTimeMs);
    if (time != 0) return time;
    return first.displayName.compareTo(second.displayName);
  }
}
