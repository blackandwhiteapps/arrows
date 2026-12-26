import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/board.dart';
import '../models/difficulty.dart';
import '../services/game_storage.dart';
import 'board_view.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  Difficulty _difficulty = Difficulty.medium;
  Board? _board;
  bool _showGrid = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final showGrid = await GameStorage.loadShowGrid();
    final saved = await GameStorage.loadGame();
    if (!mounted) return;
    _showGrid = showGrid;
    if (saved != null) _difficulty = saved.difficulty;
    if (saved == null || saved.board.isCleared) {
      _newGame(_difficulty);
    } else {
      setState(() => _board = saved.board);
    }
  }

  void _newGame(Difficulty difficulty) {
    final board = Board.generate(difficulty, Random());
    setState(() {
      _difficulty = difficulty;
      _board = board;
    });
    GameStorage.saveNewGame(difficulty, board);
  }

  Future<void> _pickDifficulty() async {
    final picked = await showDialog<Difficulty>(
      context: context,
      builder: (context) => _DifficultyDialog(current: _difficulty),
    );
    if (picked != null && mounted) _newGame(picked);
  }

  void _toggleGrid() {
    setState(() => _showGrid = !_showGrid);
    GameStorage.saveShowGrid(_showGrid);
  }

  void _onCleared() {
    setState(() {});
    GameStorage.saveProgress(_board!);
  }

  @override
  Widget build(BuildContext context) {
    final board = _board;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: board == null
            ? null
            : SafeArea(
                child: Column(
                  children: [
                    _topBar(board),
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          BoardView(
                            board: board,
                            showGrid: _showGrid,
                            onCleared: _onCleared,
                          ),
                          if (board.isCleared)
                            _ClearedMessage(count: board.arrows.length),
                        ],
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        'Pinch to zoom, drag to move, tap an arrow',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white, fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _topBar(Board board) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          ElevatedButton(
            onPressed: _pickDifficulty,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
            child: const Text(
              'New Game',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 12),
          _GridButton(on: _showGrid, onPressed: _toggleGrid),
          const SizedBox(width: 12),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                '${withCommas(board.remaining)} left',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String withCommas(int n) =>
    n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

/// White on black when off, black on white when on.
class _GridButton extends StatelessWidget {
  const _GridButton({required this.on, required this.onPressed});

  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      isSelected: on,
      tooltip: on ? 'Hide grid' : 'Show grid',
      icon: const Icon(Icons.grid_4x4),
      style: IconButton.styleFrom(
        backgroundColor: on ? Colors.white : Colors.black,
        foregroundColor: on ? Colors.black : Colors.white,
        side: const BorderSide(color: Colors.white, width: 2),
        fixedSize: const Size.square(48),
      ),
    );
  }
}

class _DifficultyDialog extends StatelessWidget {
  const _DifficultyDialog({required this.current});

  final Difficulty current;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.black,
      shape: const RoundedRectangleBorder(
        side: BorderSide(color: Colors.white, width: 2),
      ),
      title: const Text(
        'New Game',
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final d in Difficulty.values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  d.label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  d.blurb,
                  style: const TextStyle(color: Colors.white),
                ),
                trailing: d == current
                    ? const Text(
                        'Current',
                        style: TextStyle(color: Colors.white),
                      )
                    : null,
                onTap: () => Navigator.of(context).pop(d),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (context) => const _PrivacyDialog(),
          ),
          child: const Text('Privacy', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}

class _PrivacyDialog extends StatelessWidget {
  const _PrivacyDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.black,
      shape: const RoundedRectangleBorder(
        side: BorderSide(color: Colors.white, width: 2),
      ),
      title: const Text(
        'Privacy Policy',
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
      ),
      content: const SingleChildScrollView(
        child: SelectableText(
          'We collect no data. This app does not collect, transmit or share '
          'any personal information. No ads, no analytics, no tracking.\n\n'
          'Your current puzzle and grid setting are saved on your phone so you '
          'can pick up where you left off. The app never sends them '
          'anywhere.\n\n'
          'The full policy is at\n'
          'blackandwhiteapps.org/arrows-black-and-white/privacy',
          style: TextStyle(color: Colors.white),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}

class _ClearedMessage extends StatelessWidget {
  const _ClearedMessage({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    const small = TextStyle(color: Colors.white, fontSize: 18);
    // Holds back at first, so the last arrow is seen leaving.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1500),
      curve: const Interval(0.6, 1, curve: Curves.easeInOut),
      builder: (context, opacity, child) =>
          Opacity(opacity: opacity, child: child),
      child: ColoredBox(
        color: Colors.black,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'CLEARED',
              style: TextStyle(
                color: Colors.white,
                fontSize: 36,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 20),
            Text('${withCommas(count)} arrows', style: small),
            const SizedBox(height: 10),
            const Text('Tap New Game to play again', style: small),
          ],
        ),
      ),
    );
  }
}
