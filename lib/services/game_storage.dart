import 'dart:math';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/board.dart';
import '../models/difficulty.dart';

class SavedGame {
  const SavedGame(this.difficulty, this.board);
  final Difficulty difficulty;
  final Board board;
}

/// Keeps the current puzzle on the phone. The board itself is saved, not a
/// seed, so changing the generator later can't break a half-finished game.
/// If storage fails the game still plays, it just won't be remembered.
class GameStorage {
  static const _boxName = 'arrows';

  static Future<void> init() async {
    try {
      await Hive.initFlutter();
    } catch (_) {
      // See the class comment.
    }
  }

  static Future<void> saveNewGame(Difficulty difficulty, Board board) =>
      _write({
        'difficulty': difficulty.name,
        'arrows': [for (final a in board.arrows) encodeArrow(a, board.width)],
        'gone': <int>[],
      });

  static Future<void> saveProgress(Board board) => _write({
    'gone': [
      for (var i = 0; i < board.arrows.length; i++)
        if (board.arrows[i].gone) i,
    ],
  });

  static Future<void> saveShowGrid(bool value) => _write({'showGrid': value});

  static Future<bool> loadShowGrid() async {
    try {
      final box = await Hive.openBox(_boxName);
      return box.get('showGrid') as bool? ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<SavedGame?> loadGame() async {
    try {
      final box = await Hive.openBox(_boxName);
      final difficulty = Difficulty.values.byName(box.get('difficulty'));
      final w = difficulty.width;
      final arrows = [
        for (final data in box.get('arrows') as List)
          decodeArrow(List<int>.from(data as List), w),
      ];
      for (final i in box.get('gone') as List) {
        arrows[i as int].gone = true;
      }
      return SavedGame(difficulty, Board(w, difficulty.height, arrows));
    } catch (_) {
      return null; // Nothing saved, or not readable: start fresh.
    }
  }

  /// Direction, then each cell as one number.
  static List<int> encodeArrow(Arrow a, int width) => [
    a.direction,
    for (final c in a.cells) c.y * width + c.x,
  ];

  static Arrow decodeArrow(List<int> data, int width) => Arrow(data.first, [
    for (final c in data.skip(1)) Point(c % width, c ~/ width),
  ]);

  static Future<void> _write(Map<String, Object> values) async {
    try {
      final box = await Hive.openBox(_boxName);
      await box.putAll(values);
    } catch (_) {
      // See the class comment.
    }
  }
}
