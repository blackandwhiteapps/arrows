import 'dart:math';
import 'package:arrows/models/board.dart';
import 'package:arrows/models/difficulty.dart';
import 'package:arrows/services/game_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final d in Difficulty.values) {
    test('${d.label} boards are well formed and always solvable', () {
      final games = d == Difficulty.brutal ? 5 : 25;
      var arrows = 0, open = 0;
      for (var seed = 0; seed < games; seed++) {
        final random = Random(seed);
        final board = Board.generate(d, random);
        arrows += board.arrows.length;

        final seen = <Point<int>>{};
        for (final a in board.arrows) {
          expect(a.cells.length, greaterThanOrEqualTo(2));
          expect(a.cells[0] - a.cells[1], a.step);
          for (var i = 0; i < a.cells.length; i++) {
            expect(seen.add(a.cells[i]), isTrue, reason: 'cells overlap');
            if (i > 0) {
              final gap = a.cells[i] - a.cells[i - 1];
              expect(gap.x.abs() + gap.y.abs(), 1);
            }
          }
        }
        expect(seen.length, greaterThan(d.width * d.height * 0.97));

        // Any legal order must clear it, so take moves at random.
        var free = board.arrows.where((a) => board.blockerOf(a) == null);
        open += free.length;
        while (!board.isCleared) {
          final options = free.toList();
          expect(options, isNotEmpty, reason: 'stuck');
          board.remove(options[random.nextInt(options.length)]);
          free = board.arrows.where(
            (a) => !a.gone && board.blockerOf(a) == null,
          );
        }
      }
      // ignore: avoid_print
      print('${d.label}: ${arrows / games} arrows, ${open / games} open');
    });
  }

  test('arrows survive saving', () {
    final board = Board.generate(Difficulty.easy, Random(1));
    for (final a in board.arrows) {
      final b = GameStorage.decodeArrow(
        GameStorage.encodeArrow(a, board.width),
        board.width,
      );
      expect(b.direction, a.direction);
      expect(b.cells, a.cells);
    }
  });
}
