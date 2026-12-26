import 'dart:math';
import 'dart:ui';

/// Where the board sits in the view: [zoom] is the size of a cell on screen and
/// [offset] is where the board's top left corner lands.
class Camera {
  static const double maxZoom = 64;

  Size board = Size.zero;
  Size view = Size.zero;
  double zoom = 1;
  Offset offset = Offset.zero;

  double get fitZoom => min(
    maxZoom,
    min((view.width - 24) / board.width, (view.height - 8) / board.height),
  );

  bool get isFitted => zoom <= fitZoom * 1.01;

  Offset toBoard(Offset p) => (p - offset) / zoom;
  Offset toView(Offset p) => p * zoom + offset;

  void fit() {
    zoom = fitZoom;
    _keepInView();
  }

  /// Keeps the same spot in the middle, or the whole board if that was showing.
  void resize(Size size) {
    if (size == view) return;
    final fresh = view.isEmpty || isFitted;
    final middle = fresh ? Offset.zero : toBoard(view.center(Offset.zero));
    view = size;
    if (fresh) return fit();
    offset = view.center(Offset.zero) - middle * zoom;
    _keepInView();
  }

  void panBy(Offset delta) {
    offset += delta;
    _keepInView();
  }

  void zoomTo(double target, Offset around) {
    final z = target.clamp(fitZoom * 0.9, maxZoom);
    offset = around - (around - offset) * (z / zoom);
    zoom = z;
    _keepInView();
  }

  void _keepInView() {
    offset = Offset(
      _axis(offset.dx, board.width * zoom, view.width),
      _axis(offset.dy, board.height * zoom, view.height),
    );
  }

  // Centred when it fits, otherwise free to pull an edge in towards the middle.
  static double _axis(double v, double size, double room) => size <= room
      ? (room - size) / 2
      : v.clamp(room * 0.65 - size, room * 0.35);
}
