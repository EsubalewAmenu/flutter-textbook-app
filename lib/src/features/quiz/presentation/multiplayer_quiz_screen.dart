import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:flutter_ebook_app/src/features/quiz/data/multiplayer_quiz_repository.dart';
import 'package:flutter_ebook_app/src/features/quiz/domain/domain.dart';
import 'package:flutter_ebook_app/src/features/quiz/presentation/widgets/widgets.dart';
import 'package:flutter_ebook_app/src/features/settings/presentation/notifiers/notifiers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

class MultiplayerQuizHomeScreen extends ConsumerStatefulWidget {
  final String quiz;
  final String title;

  const MultiplayerQuizHomeScreen({
    super.key,
    required this.quiz,
    required this.title,
  });

  @override
  ConsumerState<MultiplayerQuizHomeScreen> createState() =>
      _MultiplayerQuizHomeScreenState();
}

class _MultiplayerQuizHomeScreenState
    extends ConsumerState<MultiplayerQuizHomeScreen> {
  final _roomCodeController = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _roomCodeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Play with Friends')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: !AppFirebase.isReady
                  ? const _ServiceUnavailableView()
                  : StreamBuilder<User?>(
                      stream: FirebaseAuth.instance.authStateChanges(),
                      initialData: FirebaseAuth.instance.currentUser,
                      builder: (context, snapshot) {
                        if (snapshot.data == null) return _buildSignIn(context);
                        return _buildRoomActions(context);
                      },
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSignIn(BuildContext context) {
    final account = ref.watch(googleAccountNotifierProvider);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.groups_rounded, size: 56),
        const SizedBox(height: 16),
        Text(
          'Sign in to play together',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Your account identifies you inside the room. Solo quizzes remain available without signing in.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: account.isLoading
              ? null
              : () => _run(
                    ref.read(googleAccountNotifierProvider.notifier).signIn,
                  ),
          icon: account.isLoading
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.login_rounded),
          label: const Text('Sign in with Google'),
        ),
        if (ref.read(googleAccountNotifierProvider.notifier).supportsApple) ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: account.isLoading
                ? null
                : () => _run(
                      ref
                          .read(googleAccountNotifierProvider.notifier)
                          .signInWithApple,
                    ),
            icon: const Icon(Icons.apple),
            label: const Text('Sign in with Apple'),
          ),
        ],
      ],
    );
  }

  Widget _buildRoomActions(BuildContext context) {
    return ListView(
      shrinkWrap: true,
      children: [
        const Icon(Icons.groups_rounded, size: 56),
        const SizedBox(height: 14),
        Text(
          widget.title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 24),
        const AdaptiveAdBanner(
          placement: AdBannerPlacement.multiplayerHome,
          padding: EdgeInsets.only(bottom: 24),
          loadDelay: Duration(milliseconds: 300),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _createRoom,
          icon: const Icon(Icons.add_circle_outline_rounded),
          label: const Text('Create room'),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Row(
            children: [
              Expanded(child: Divider()),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text('or join a room'),
              ),
              Expanded(child: Divider()),
            ],
          ),
        ),
        TextField(
          controller: _roomCodeController,
          enabled: !_busy,
          textCapitalization: TextCapitalization.characters,
          textAlign: TextAlign.center,
          maxLength: 6,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
            _UpperCaseTextFormatter(),
          ],
          decoration: const InputDecoration(
            labelText: 'Room code',
            hintText: 'ABC234',
            border: OutlineInputBorder(),
            counterText: '',
          ),
          onSubmitted: (_) => _joinRoom(),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _busy ? null : _joinRoom,
          icon: const Icon(Icons.login_rounded),
          label: const Text('Join room'),
        ),
        if (_busy) ...[
          const SizedBox(height: 20),
          const Center(child: CircularProgressIndicator()),
        ],
      ],
    );
  }

  Future<void> _createRoom() async {
    await _run(() async {
      if (!await _watchEntryAd()) return;
      final room = await ref.read(multiplayerQuizRepositoryProvider).createRoom(
            quizKey: widget.quiz,
            title: widget.title,
          );
      await _openRoom(room);
    });
  }

  Future<void> _joinRoom() async {
    final code = _roomCodeController.text.trim();
    if (code.length != 6) {
      _showMessage('Enter the six-character room code.');
      return;
    }
    await _run(() async {
      if (!await _watchEntryAd()) return;
      final room =
          await ref.read(multiplayerQuizRepositoryProvider).joinRoom(code);
      await _openRoom(room);
    });
  }

  Future<void> _openRoom(MultiplayerRoomReference room) async {
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MultiplayerQuizRoomScreen(roomId: room.roomId),
      ),
    );
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      _showMessage(_messageFor(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _watchEntryAd() async {
    final result = await AdService.instance.showMultiplayerEntryRewardedAd();
    if (!mounted) return false;
    if (result == RewardedAdResult.dismissed) {
      _showMessage('Complete the ad to continue.');
      return false;
    }
    return true;
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class MultiplayerQuizRoomScreen extends ConsumerStatefulWidget {
  final String roomId;

  const MultiplayerQuizRoomScreen({super.key, required this.roomId});

  @override
  ConsumerState<MultiplayerQuizRoomScreen> createState() =>
      _MultiplayerQuizRoomScreenState();
}

class _MultiplayerQuizRoomScreenState
    extends ConsumerState<MultiplayerQuizRoomScreen> {
  late final MultiplayerQuizRepository _repository;
  late final Stream<MultiplayerQuizRoom?> _roomStream;
  late final Stream<List<MultiplayerQuizPlayer>> _playersStream;
  Timer? _timer;
  String? _advanceKey;
  int? _selectedOption;
  int _lastRound = -1;
  bool _submitting = false;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    _repository = ref.read(multiplayerQuizRepositoryProvider);
    _roomStream = _repository.watchRoom(widget.roomId);
    _playersStream = _repository.watchPlayers(widget.roomId);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<MultiplayerQuizRoom?>(
      stream: _roomStream,
      builder: (context, roomSnapshot) {
        final room = roomSnapshot.data;
        return Scaffold(
          appBar: AppBar(
            title: Text(room?.title ?? 'Multiplayer Quiz'),
            actions: [
              IconButton(
                tooltip: 'Leave room',
                onPressed: () => _leaveRoom(_repository),
                icon: const Icon(Icons.exit_to_app_rounded),
              ),
            ],
          ),
          body: _buildRoomBody(roomSnapshot),
        );
      },
    );
  }

  Widget _buildRoomBody(
    AsyncSnapshot<MultiplayerQuizRoom?> snapshot,
  ) {
    if (snapshot.hasError) {
      return _RoomMessage(
        icon: Icons.cloud_off_rounded,
        message: _messageFor(snapshot.error!),
      );
    }
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const Center(child: CircularProgressIndicator());
    }
    final room = snapshot.data;
    if (room == null) {
      return const _RoomMessage(
        icon: Icons.meeting_room_outlined,
        message: 'This room is no longer available.',
      );
    }
    if (room.isCancelled) {
      return const _RoomMessage(
        icon: Icons.group_off_outlined,
        message: 'The room was closed.',
      );
    }
    _syncTimer(room);
    if (_lastRound != room.currentRound) {
      _lastRound = room.currentRound;
      _selectedOption = null;
      _advanceKey = null;
    }
    _advanceWhenReady(_repository, room);

    return StreamBuilder<List<MultiplayerQuizPlayer>>(
      stream: _playersStream,
      builder: (context, playersSnapshot) {
        if (playersSnapshot.hasError) {
          return _RoomMessage(
            icon: Icons.cloud_off_rounded,
            message: _messageFor(playersSnapshot.error!),
          );
        }
        final players = playersSnapshot.data ?? const <MultiplayerQuizPlayer>[];
        if (room.isLobby) return _buildLobby(_repository, room, players);
        if (room.isFinished) return _buildResults(room, players);
        return _buildGame(_repository, room, players);
      },
    );
  }

  Widget _buildLobby(
    MultiplayerQuizRepository repository,
    MultiplayerQuizRoom room,
    List<MultiplayerQuizPlayer> players,
  ) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final isHost = room.hostUid == uid;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Center(
          child: Column(
            children: [
              Text('Room code', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 6),
              SelectableText(
                room.code,
                style: Theme.of(context).textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 4,
                    ),
              ),
              const SizedBox(height: 10),
              IconButton.filledTonal(
                tooltip: 'Share room code',
                onPressed: () => SharePlus.instance.share(
                  ShareParams(
                    text: 'Join my ${room.title}. Room code: ${room.code}',
                  ),
                ),
                icon: const Icon(Icons.share_rounded),
              ),
            ],
          ),
        ),
        const AdaptiveAdBanner(
          placement: AdBannerPlacement.multiplayerLobby,
          padding: EdgeInsets.only(top: 8, bottom: 24),
          loadDelay: Duration(milliseconds: 500),
        ),
        Text(
          'Players (${players.length}/${room.maxPlayers})',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 8),
        for (final player in players)
          _PlayerTile(
            player: player,
            trailing: player.uid == room.hostUid
                ? const Chip(label: Text('Host'))
                : null,
          ),
        const SizedBox(height: 20),
        if (isHost)
          FilledButton.icon(
            onPressed: players.length >= 2 && !_starting
                ? () => _startGame(repository)
                : null,
            icon: _starting
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.play_arrow_rounded),
            label: Text(
              players.length < 2 ? 'Waiting for a friend' : 'Start game',
            ),
          )
        else
          const Center(
            child: Text('Waiting for the host to start the game...'),
          ),
      ],
    );
  }

  Widget _buildGame(
    MultiplayerQuizRepository repository,
    MultiplayerQuizRoom room,
    List<MultiplayerQuizPlayer> players,
  ) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final me = players.where((player) => player.uid == uid).firstOrNull;
    final answered = me != null && me.answeredRound >= room.currentRound;
    final question = room.currentQuestion;
    if (question == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final remaining = _remaining(room);
    final progress = room.phase == 'question'
        ? (remaining.inMilliseconds / room.questionDurationMs).clamp(0.0, 1.0)
        : 0.0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Question ${room.currentRound + 1} of ${room.questionCount}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            Text(
              room.phase == 'question'
                  ? '${(remaining.inMilliseconds / 1000).ceil()}s'
                  : 'Answer',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: progress),
        const SizedBox(height: 18),
        QuizHtmlText(
          question.prompt,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 14),
        for (var index = 0; index < question.options.length; index++)
          _MultiplayerOption(
            label: question.options[index],
            selected: _selectedOption == index,
            correct: room.phase == 'reveal' && room.correctOption == index,
            incorrectSelection: room.phase == 'reveal' &&
                _selectedOption == index &&
                room.correctOption != index,
            enabled: room.phase == 'question' && !answered && !_submitting,
            onTap: () => _submitAnswer(repository, index),
          ),
        if (room.phase == 'question' && answered) ...[
          const SizedBox(height: 12),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.hourglass_top_rounded),
              SizedBox(width: 8),
              Text('Answer locked. Waiting for the round...'),
            ],
          ),
        ],
        if (room.phase == 'reveal') ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                me?.lastCorrect == true
                    ? Icons.check_circle_rounded
                    : Icons.cancel_rounded,
                color: me?.lastCorrect == true ? Colors.green : Colors.red,
              ),
              const SizedBox(width: 8),
              Text(
                me?.lastCorrect == true ? 'Correct' : 'Not quite',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          if (room.explanation.isNotEmpty) ...[
            const SizedBox(height: 8),
            QuizHtmlText(room.explanation),
          ],
        ],
        const SizedBox(height: 24),
        Text(
          'Standings',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 6),
        for (var index = 0; index < players.length; index++)
          _PlayerTile(
            player: players[index],
            position: index + 1,
            trailing: Text('${players[index].score} pts'),
          ),
      ],
    );
  }

  Widget _buildResults(
    MultiplayerQuizRoom room,
    List<MultiplayerQuizPlayer> players,
  ) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Icon(Icons.emoji_events_rounded, size: 64, color: Colors.amber),
        const SizedBox(height: 10),
        Text(
          'Final leaderboard',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 20),
        for (var index = 0; index < players.length; index++)
          _PlayerTile(
            player: players[index],
            position: index + 1,
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${players[index].score}/${room.questionCount}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(_formatTime(players[index].totalTimeMs)),
              ],
            ),
          ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.done_rounded),
          label: const Text('Done'),
        ),
      ],
    );
  }

  Duration _remaining(MultiplayerQuizRoom room) {
    final endsAt = room.phaseEndsAt;
    if (endsAt == null) return Duration.zero;
    final remaining = endsAt.difference(DateTime.now());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  void _syncTimer(MultiplayerQuizRoom room) {
    final needsTimer = room.phase == 'question' || room.phase == 'reveal';
    if (needsTimer) {
      _timer ??= Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (mounted) setState(() {});
      });
      return;
    }
    _timer?.cancel();
    _timer = null;
  }

  void _advanceWhenReady(
    MultiplayerQuizRepository repository,
    MultiplayerQuizRoom room,
  ) {
    if (room.phase != 'question' && room.phase != 'reveal') return;
    if (_remaining(room) != Duration.zero) return;
    final key = '${room.currentRound}:${room.phase}';
    if (_advanceKey == key) return;
    _advanceKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await repository.advanceGame(room.id);
      } catch (_) {
        await Future<void>.delayed(const Duration(seconds: 1));
        if (mounted && _advanceKey == key) setState(() => _advanceKey = null);
      }
    });
  }

  Future<void> _startGame(MultiplayerQuizRepository repository) async {
    setState(() => _starting = true);
    try {
      await repository.startGame(widget.roomId);
    } catch (error) {
      _showMessage(_messageFor(error));
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _submitAnswer(
    MultiplayerQuizRepository repository,
    int option,
  ) async {
    setState(() {
      _selectedOption = option;
      _submitting = true;
    });
    try {
      await repository.submitAnswer(widget.roomId, option);
    } catch (error) {
      _showMessage(_messageFor(error));
      if (mounted) setState(() => _selectedOption = null);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _leaveRoom(MultiplayerQuizRepository repository) async {
    try {
      await repository.leaveRoom(widget.roomId);
    } catch (_) {}
    if (mounted) Navigator.of(context).pop();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _MultiplayerOption extends StatelessWidget {
  final String label;
  final bool selected;
  final bool correct;
  final bool incorrectSelection;
  final bool enabled;
  final VoidCallback onTap;

  const _MultiplayerOption({
    required this.label,
    required this.selected,
    required this.correct,
    required this.incorrectSelection,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = correct
        ? Colors.green
        : incorrectSelection
            ? Colors.red
            : selected
                ? Theme.of(context).colorScheme.secondary
                : Theme.of(context).dividerColor;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: color.withValues(
          alpha: correct || incorrectSelection ? 0.12 : 0.04,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: color),
        ),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(
                  correct
                      ? Icons.check_circle_rounded
                      : incorrectSelection
                          ? Icons.cancel_rounded
                          : selected
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_unchecked_rounded,
                  color: color,
                ),
                const SizedBox(width: 10),
                Expanded(child: QuizHtmlText(label)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerTile extends StatelessWidget {
  final MultiplayerQuizPlayer player;
  final int? position;
  final Widget? trailing;

  const _PlayerTile({required this.player, this.position, this.trailing});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (position != null)
            SizedBox(
              width: 28,
              child: Text(
                '$position',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          CircleAvatar(
            radius: 18,
            foregroundImage:
                player.photoUrl == null ? null : NetworkImage(player.photoUrl!),
            child: player.photoUrl == null
                ? Text(player.displayName.substring(0, 1).toUpperCase())
                : null,
          ),
        ],
      ),
      title: Text(
        player.displayName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: player.connected ? null : const Text('Reconnecting...'),
      trailing: trailing,
    );
  }
}

class _ServiceUnavailableView extends StatelessWidget {
  const _ServiceUnavailableView();

  @override
  Widget build(BuildContext context) {
    return const Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.cloud_off_rounded, size: 52),
        SizedBox(height: 14),
        Text(
          'Multiplayer is not configured in this build.',
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _RoomMessage extends StatelessWidget {
  final IconData icon;
  final String message;

  const _RoomMessage({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}

String _messageFor(Object error) {
  if (error is MultiplayerQuizException) return error.message;
  return 'Could not connect to the multiplayer service. Please try again.';
}

String _formatTime(int milliseconds) {
  final seconds = milliseconds / 1000;
  return '${seconds.toStringAsFixed(1)}s';
}
