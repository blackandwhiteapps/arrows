import 'dart:math';
import 'dart:typed_data';
import 'difficulty.dart';

/// Up, right, down, left.
const List<Point<int>> directions = [
  Point(0, -1),
  Point(1, 0),
  Point(0, 1),
  Point(-1, 0),
];

class Arrow {
  Arrow(this.direction, this.cells);

  /// Index into [directions].
  final int direction;

  /// Head first, tail last.
  final List<Point<int>> cells;

  bool gone = false;

  Point<int> get head => cells.first;
  Point<int> get step => directions[direction];
}

/// What stops an arrow, and how many empty cells it can move before hitting it.
class Blocker {
  const Blocker(this.arrow, this.freeCells);
  final Arrow arrow;
  final int freeCells;
}

class Board {
  Board(this.width, this.height, this.arrows)
    : _owner = Int32List(width * height)..fillRange(0, width * height, _gap) {
    for (var i = 0; i < arrows.length; i++) {
      for (final c in arrows[i].cells) {
        _owner[c.y * width + c.x] = i;
      }
    }
    _remaining = arrows.where((a) => !a.gone).length;
  }

  /// Fills the grid by peeling it from the outside in. The way out of each new
  /// arrow may only cross arrows made before it, so clearing them in the order
  /// they were made always works. Clearing never blocks anything, so no legal
  /// move can make a board unsolvable either.
  factory Board.generate(Difficulty difficulty, Random random) {
    final w = difficulty.width, h = difficulty.height;
    final owner = Int32List(w * h)..fillRange(0, w * h, _unfilled);
    final arrows = <Arrow>[];
    final depth = <int>[];

    int at(Point<int> p) => p.x < 0 || p.y < 0 || p.x >= w || p.y >= h
        ? _outside
        : owner[p.y * w + p.x];
    List<Point<int>> unfilledAround(Point<int> p) => [
      for (final d in directions)
        if (at(p + d) == _unfilled) p + d,
    ];

    // The first unfilled cell of each row and column, seen from both ends, is
    // the only place a head can go.
    final lanes = [
      for (var x = 0; x < w; x++) ...[
        _Lane(Point(x, 0), 0),
        _Lane(Point(x, h - 1), 2),
      ],
      for (var y = 0; y < h; y++) ...[
        _Lane(Point(0, y), 3),
        _Lane(Point(w - 1, y), 1),
      ],
    ];

    // A lone unfilled cell can't hold an arrow. It was never on anyone's way
    // out, so a neighbouring tail may take it. Otherwise it stays empty.
    void absorbIfAlone(Point<int> p) {
      if (at(p) != _unfilled || unfilledAround(p).isNotEmpty) return;
      for (final d in directions) {
        final id = at(p + d);
        if (id >= 0 && arrows[id].cells.last == p + d) {
          owner[p.y * w + p.x] = id;
          arrows[id].cells.add(p);
          return;
        }
      }
      owner[p.y * w + p.x] = _gap;
    }

    while (true) {
      final options = <_Lane>[];
      final weights = <double>[];
      var total = 0.0;
      for (final lane in lanes) {
        final d = directions[lane.direction];
        var id = at(lane.cell);
        while (id >= 0 || id == _gap) {
          if (id >= 0) lane.depth = max(lane.depth, depth[id]);
          lane.cell -= d;
          id = at(lane.cell);
        }
        if (id == _outside || at(lane.cell - d) != _unfilled) continue;
        final weight = lane.depth == 0
            ? difficulty.edgeWeight
            : pow(lane.depth, difficulty.depthBias).toDouble();
        options.add(lane);
        weights.add(weight);
        total += weight;
      }
      if (options.isEmpty) break;

      var pick = random.nextDouble() * total;
      var chosen = 0;
      for (; chosen < options.length - 1; chosen++) {
        pick -= weights[chosen];
        if (pick <= 0) break;
      }
      final lane = options[chosen];

      final id = arrows.length;
      final cells = [lane.cell, lane.cell - directions[lane.direction]];
      for (final c in cells) {
        owner[c.y * w + c.x] = id;
      }
      final length = min(
        4 + (-log(1 - random.nextDouble()) * 9).floor(),
        max(12, w),
      );
      while (cells.length < length) {
        // Lean towards tight corners, so few cells get stranded.
        Point<int>? next;
        var best = double.infinity;
        for (final c in unfilledAround(cells.last)) {
          final score = unfilledAround(c).length + random.nextDouble() * 3;
          if (score < best) {
            best = score;
            next = c;
          }
        }
        if (next == null) break;
        owner[next.y * w + next.x] = id;
        cells.add(next);
      }
      arrows.add(Arrow(lane.direction, cells));
      depth.add(lane.depth + 1);
      for (final c in [...cells]) {
        for (final d in directions) {
          absorbIfAlone(c + d);
        }
      }
    }
    return Board(w, h, arrows);
  }

  static const _unfilled = -1, _outside = -2, _gap = -3;

  final int width;
  final int height;

  /// In an order that solves the board.
  final List<Arrow> arrows;
  final Int32List _owner;

  late int _remaining;
  int get remaining => _remaining;
  bool get isCleared => _remaining == 0;

  Arrow? arrowAt(int x, int y) {
    if (x < 0 || y < 0 || x >= width || y >= height) return null;
    final id = _owner[y * width + x];
    return id < 0 || arrows[id].gone ? null : arrows[id];
  }

  /// The first arrow in the way of [arrow], or null if it can leave.
  Blocker? blockerOf(Arrow arrow) {
    var p = arrow.head + arrow.step;
    for (
      var free = 0;
      p.x >= 0 && p.y >= 0 && p.x < width && p.y < height;
      free++
    ) {
      final other = arrowAt(p.x, p.y);
      if (other != null) return Blocker(other, free);
      p += arrow.step;
    }
    return null;
  }

  void remove(Arrow arrow) {
    if (arrow.gone) return;
    arrow.gone = true;
    _remaining--;
  }

  /// The arrow with a cell nearest to a point given in cells, within [reach].
  Arrow? nearest(double x, double y, double reach) {
    Arrow? found;
    var best = reach;
    final r = reach.ceil();
    for (var j = y.floor() - r; j <= y.floor() + r; j++) {
      for (var i = x.floor() - r; i <= x.floor() + r; i++) {
        final arrow = arrowAt(i, j);
        if (arrow == null) continue;
        final dx = i + 0.5 - x, dy = j + 0.5 - y;
        final distance = sqrt(dx * dx + dy * dy);
        if (distance < best) {
          best = distance;
          found = arrow;
        }
      }
    }
    return found;
  }
}

class _Lane {
  _Lane(this.cell, this.direction);
  Point<int> cell;
  final int direction;
  int depth = 0;
}
