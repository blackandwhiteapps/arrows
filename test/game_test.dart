import 'dart:typed_data';
import 'package:arrows/main.dart';
import 'package:arrows/widgets/board_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

Finder left(int n) => find.text('$n left');

void main() {
  // An open in-memory box, which the app's own openBox calls then reuse.
  setUp(() => Hive.openBox('arrows', bytes: Uint8List(0)));
  tearDown(Hive.close);

  Future<BoardViewState> startEasy(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ArrowsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('New Game'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Easy'));
    await tester.pumpAndSettle();
    return tester.state(find.byType(BoardView));
  }

  Offset headOf(WidgetTester tester, BoardViewState s, arrow) =>
      tester.getTopLeft(find.byType(BoardView)) +
      s.camera.toView(Offset(arrow.head.x + 0.5, arrow.head.y + 0.5));

  testWidgets('a whole game can be played by tapping', (tester) async {
    final state = await startEasy(tester);
    final board = state.widget.board;
    var count = board.arrows.length;
    expect(left(count), findsOneWidget);
    for (final arrow in board.arrows) {
      await tester.tapAt(headOf(tester, state, arrow));
      await tester.pumpAndSettle();
      expect(arrow.gone, isTrue);
      expect(left(--count), findsOneWidget);
    }
    expect(find.text('CLEARED'), findsOneWidget);
  });

  testWidgets('a blocked arrow stays', (tester) async {
    final state = await startEasy(tester);
    final board = state.widget.board;
    final blocked = board.arrows.firstWhere((a) => board.blockerOf(a) != null);
    await tester.tapAt(headOf(tester, state, blocked));
    await tester.pumpAndSettle();
    expect(blocked.gone, isFalse);
    expect(left(board.arrows.length), findsOneWidget);
  });

  testWidgets('pinch zooms and drag pans without moving arrows', (
    tester,
  ) async {
    final state = await startEasy(tester);
    final middle = tester.getCenter(find.byType(BoardView));
    final before = state.camera.zoom;
    final a = await tester.startGesture(middle - const Offset(40, 0));
    final b = await tester.startGesture(middle + const Offset(40, 0));
    for (var i = 0; i < 10; i++) {
      await a.moveBy(const Offset(-8, 0));
      await b.moveBy(const Offset(8, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(state.camera.zoom, greaterThan(before * 1.4));

    final offset = state.camera.offset;
    await tester.dragFrom(middle, const Offset(-60, -60));
    await tester.pumpAndSettle();
    expect(state.camera.offset.dx, lessThan(offset.dx - 20));
    expect(state.widget.board.remaining, state.widget.board.arrows.length);
  });

  testWidgets('a half finished game is still there after a restart', (
    tester,
  ) async {
    final state = await startEasy(tester);
    final board = state.widget.board;
    for (final arrow in board.arrows.take(3)) {
      await tester.tapAt(headOf(tester, state, arrow));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byTooltip('Show grid'));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const ArrowsApp());
    await tester.pumpAndSettle();
    final again = tester.state<BoardViewState>(find.byType(BoardView)).widget;
    expect(again.board, isNot(same(board)));
    expect(again.showGrid, isTrue);
    expect(left(board.arrows.length - 3), findsOneWidget);
    expect(
      [for (final a in again.board.arrows) (a.cells, a.gone).toString()],
      [for (final a in board.arrows) (a.cells, a.gone).toString()],
    );
  });

  testWidgets('the privacy policy can be read in the app', (tester) async {
    await startEasy(tester);
    await tester.tap(find.text('New Game'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Privacy'));
    await tester.pumpAndSettle();
    expect(find.textContaining('We collect no data'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Brutal'), findsOneWidget);
  });

  testWidgets('the grid button toggles', (tester) async {
    final state = await startEasy(tester);
    expect(state.widget.showGrid, isFalse);
    await tester.tap(find.byTooltip('Show grid'));
    await tester.pumpAndSettle();
    expect(state.widget.showGrid, isTrue);
    expect(find.byTooltip('Hide grid'), findsOneWidget);
  });
}
