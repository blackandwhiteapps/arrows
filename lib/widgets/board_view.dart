import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import '../models/board.dart';
import 'camera.dart';

/// The puzzle: pinch to zoom, drag to move, tap an arrow to send it out.
class BoardView extends StatefulWidget {
  const BoardView({
    super.key,
    required this.board,
    required this.showGrid,
    required this.onCleared,
  });

  final Board board;
  final bool showGrid;

  /// Called as each arrow leaves.
  final VoidCallback onCleared;

  @override
  State<BoardView> createState() => BoardViewState();
}

class BoardViewState extends State<BoardView>
    with SingleTickerProviderStateMixin {
  /// Below this cell size arrows are too small to aim at, so a tap zooms in.
  static const double _aimableZoom = 15;
  static const double _closeUpZoom = 30;

  final camera = Camera();
  final _repaint = _Repaint();
  final _moves = <Arrow, _Move>{};
  late final Ticker _ticker;
  Duration _now = Duration.zero;
  _Glide? _glide;
  Offset _drift = Offset.zero;
  double _lastScale = 1;
  ui.Vertices? _resting;

  bool get _still => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _useBoard();
  }

  @override
  void didUpdateWidget(BoardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.board != widget.board) {
      _useBoard();
      if (!camera.view.isEmpty) camera.fit();
    }
  }

  void _useBoard() {
    camera.board = Size(
      widget.board.width.toDouble(),
      widget.board.height.toDouble(),
    );
    _moves.clear();
    _glide = null;
    _drift = Offset.zero;
    _restingChanged();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    _resting?.dispose();
    super.dispose();
  }

  void _restingChanged() {
    _resting?.dispose();
    _resting = null;
    _repaint.ping();
  }

  // Everything at rest is one batch of triangles, rebuilt only when an arrow
  // starts or stops moving. Panning and zooming then cost almost nothing.
  ui.Vertices _restingArrows() => _resting ??=
      (_Triangles()..addAll(
            widget.board.arrows.where((a) => !a.gone && !_moves.containsKey(a)),
          ))
          .build();

  void _wake() {
    if (_ticker.isActive) return;
    _now = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _now).inMicroseconds / 1e6;
    _now = elapsed;

    final glide = _glide;
    if (glide != null) {
      glide.time += dt;
      final p = min(1.0, glide.time / 0.28);
      final eased = Curves.easeOutCubic.transform(p);
      camera.zoomTo(
        glide.from * pow(glide.to / glide.from, eased),
        glide.around,
      );
      if (p >= 1) _glide = null;
    }
    if (_drift != Offset.zero) {
      camera.panBy(_drift * dt);
      _drift *= exp(-dt / 0.26);
      if (_drift.distance < 15) _drift = Offset.zero;
    }

    var settled = false;
    for (final entry in _moves.entries.toList()) {
      final move = entry.value..time += dt;
      if (move.kind == _Kind.bump && move.progress >= 0.5 && !move.hit) {
        move.hit = true;
        HapticFeedback.mediumImpact();
        _blink(move.blocker!);
      }
      if (move.progress >= 1) {
        _moves.remove(entry.key);
        settled = true;
      }
    }
    if (settled) _restingChanged();
    if (_moves.isEmpty && _glide == null && _drift == Offset.zero) {
      _ticker.stop();
    }
    _repaint.ping();
  }

  void _start(Arrow arrow, _Move move) {
    _moves[arrow] = move;
    _restingChanged();
    _wake();
  }

  void _blink(Arrow arrow) {
    if (arrow.gone || _moves.containsKey(arrow)) return;
    _start(arrow, _Move(_Kind.blink, 0.48));
  }

  void _tapArrow(Arrow arrow) {
    if (_moves.containsKey(arrow)) return;
    final board = widget.board;
    final blocker = board.blockerOf(arrow);
    if (blocker != null) {
      if (_still) {
        HapticFeedback.mediumImpact();
        _blink(blocker.arrow);
        return;
      }
      final distance = blocker.freeCells + 0.12;
      _start(
        arrow,
        _Move(
          _Kind.bump,
          min(1.1, 0.24 + distance * 0.06),
          distance: distance,
          blocker: blocker.arrow,
        ),
      );
      return;
    }

    HapticFeedback.lightImpact();
    board.remove(arrow);
    if (_still) {
      _restingChanged();
    } else {
      // Far enough for the tail to leave the screen, not just the board.
      final d = arrow.step, h = arrow.head;
      final toEdge = d.x > 0
          ? board.width - h.x
          : d.x < 0
          ? h.x + 1
          : d.y > 0
          ? board.height - h.y
          : h.y + 1;
      final distance =
          toEdge +
          arrow.cells.length +
          camera.view.longestSide / camera.zoom * 0.4;
      _start(
        arrow,
        _Move(
          _Kind.leave,
          min(1.5, 0.3 + distance * 0.022),
          distance: distance,
        ),
      );
    }
    widget.onCleared();
  }

  void _onTapUp(TapUpDetails details) {
    final p = details.localPosition;
    if (camera.zoom < _aimableZoom) {
      if (_still) {
        camera.zoomTo(_closeUpZoom, p);
        _repaint.ping();
      } else {
        _glide = _Glide(camera.zoom, _closeUpZoom, p);
        _wake();
      }
      return;
    }
    final cell = camera.toBoard(p);
    final reach = (22 / camera.zoom).clamp(0.75, 1.6);
    final arrow = widget.board.nearest(cell.dx, cell.dy, reach);
    if (arrow != null) _tapArrow(arrow);
  }

  void _onScaleStart(ScaleStartDetails details) {
    _glide = null;
    _drift = Offset.zero;
    _lastScale = 1;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    camera.panBy(details.focalPointDelta);
    if (details.scale != _lastScale && details.scale > 0) {
      camera.zoomTo(
        camera.zoom * details.scale / _lastScale,
        details.localFocalPoint,
      );
      _lastScale = details.scale;
    }
    _repaint.ping();
  }

  void _onScaleEnd(ScaleEndDetails details) {
    final v = details.velocity.pixelsPerSecond;
    if (_still || details.pointerCount > 0 || v.distance < 150) return;
    _drift = v;
    _wake();
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    _glide = null;
    camera.zoomTo(
      camera.zoom * exp(-event.scrollDelta.dy.clamp(-60, 60) * 0.004),
      event.localPosition,
    );
    _repaint.ping();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        camera.resize(constraints.biggest);
        return Semantics(
          label: 'Puzzle board',
          child: Listener(
            onPointerSignal: _onPointerSignal,
            // A finger down catches a board that is still gliding.
            onPointerDown: (_) => _drift = Offset.zero,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: _onTapUp,
              onScaleStart: _onScaleStart,
              onScaleUpdate: _onScaleUpdate,
              onScaleEnd: _onScaleEnd,
              child: ClipRect(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _BoardPainter(this, widget.showGrid),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Repaint extends ChangeNotifier {
  void ping() => notifyListeners();
}

class _Glide {
  _Glide(this.from, this.to, this.around);
  final double from, to;
  final Offset around;
  double time = 0;
}

enum _Kind { leave, bump, blink }

class _Move {
  _Move(this.kind, this.seconds, {this.distance = 0, this.blocker});
  final _Kind kind;
  final double seconds;
  final double distance;
  final Arrow? blocker;
  double time = 0;
  bool hit = false;

  double get progress => min(1, time / seconds);
  bool get visible => kind != _Kind.blink || (progress * 5).floor().isEven;

  /// How far along its path the arrow is, in cells.
  double get travelled => switch (kind) {
    _Kind.leave => distance * progress * progress,
    _Kind.bump => distance * sin(pi * progress),
    _Kind.blink => 0,
  };
}

class _BoardPainter extends CustomPainter {
  _BoardPainter(this.state, this.showGrid) : super(repaint: state._repaint);

  final BoardViewState state;
  final bool showGrid;

  @override
  void paint(Canvas canvas, Size size) {
    final camera = state.camera;
    final white = Paint()..color = Colors.white;
    if (showGrid) _paintGrid(canvas, camera, white);

    canvas.save();
    canvas.translate(camera.offset.dx, camera.offset.dy);
    canvas.scale(camera.zoom);
    canvas.drawVertices(state._restingArrows(), BlendMode.srcOver, white);
    if (state._moves.isNotEmpty) {
      final moving = _Triangles();
      state._moves.forEach((arrow, move) {
        if (move.visible) moving.add(arrow, move.travelled);
      });
      final vertices = moving.build();
      canvas.drawVertices(vertices, BlendMode.srcOver, white);
      vertices.dispose();
    }
    canvas.restore();
  }

  void _paintGrid(Canvas canvas, Camera camera, Paint paint) {
    // Zoomed out, a line per cell would be solid white, so draw fewer.
    final every = [
      1,
      5,
      10,
    ].firstWhere((n) => n * camera.zoom >= 14, orElse: () => 10);
    final board = Offset.zero & camera.board;
    final area = Rect.fromPoints(
      camera.toView(board.topLeft),
      camera.toView(board.bottomRight),
    );
    paint.strokeWidth = 0.5;
    for (var x = 0; x <= board.width; x += every) {
      final dx = area.left + x * camera.zoom;
      canvas.drawLine(Offset(dx, area.top), Offset(dx, area.bottom), paint);
    }
    for (var y = 0; y <= board.height; y += every) {
      final dy = area.top + y * camera.zoom;
      canvas.drawLine(Offset(area.left, dy), Offset(area.right, dy), paint);
    }
  }

  @override
  bool shouldRepaint(_BoardPainter old) =>
      old.showGrid != showGrid || old.state != state;
}

/// Builds arrows out of triangles, measured in cells.
class _Triangles {
  static const _half = 0.15;
  final _points = <double>[];

  void addAll(Iterable<Arrow> arrows) {
    for (final a in arrows) {
      add(a, 0);
    }
  }

  /// Adds [arrow] after sliding [travelled] cells head first along its path.
  void add(Arrow arrow, double travelled) {
    final cells = arrow.cells;
    final step = Offset(arrow.step.x.toDouble(), arrow.step.y.toDouble());
    final length = cells.length - 1;
    // Distance runs from the tail (0) through the head (length) and beyond.
    Offset at(double s) {
      if (s >= length) return _centre(cells.first) + step * (s - length);
      final i = s.floor();
      final a = _centre(cells[length - i]), b = _centre(cells[length - i - 1]);
      return Offset.lerp(a, b, s - i)!;
    }

    final end = length + travelled;
    var from = travelled;
    while (from < end) {
      // One bar per straight run.
      var to = from >= length ? end : from.floorToDouble() + 1;
      if (from < length) {
        final d = _heading(cells, length, from.floor());
        while (to < length && _heading(cells, length, to.floor()) == d) {
          to++;
        }
      }
      if (to > end) to = end;
      _bar(at(from), at(to));
      from = to;
    }

    final tip = at(end);
    final side = Offset(-step.dy, step.dx);
    for (final p in [
      tip + step * 0.46,
      tip - step * 0.1 + side * 0.4,
      tip - step * 0.1 - side * 0.4,
    ]) {
      _points.addAll([p.dx, p.dy]);
    }
  }

  static Point<int> _heading(List<Point<int>> cells, int length, int i) =>
      cells[length - i - 1] - cells[length - i];

  static Offset _centre(Point<int> c) => Offset(c.x + 0.5, c.y + 0.5);

  // The bar runs half a width past each end, which squares off the corners.
  void _bar(Offset a, Offset b) {
    final l = min(a.dx, b.dx) - _half, r = max(a.dx, b.dx) + _half;
    final t = min(a.dy, b.dy) - _half, m = max(a.dy, b.dy) + _half;
    _points.addAll([l, t, r, t, r, m, l, t, r, m, l, m]);
  }

  ui.Vertices build() =>
      ui.Vertices.raw(ui.VertexMode.triangles, Float32List.fromList(_points));
}
