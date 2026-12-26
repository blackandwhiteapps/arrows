# arrows

arrows: black and white. A calm, very hard arrow puzzle. No ads, no tracking, fully offline.

Tap an arrow and it leaves the way it points, if nothing is in front of it. If something is, that arrow blinks. Clear them all.

- `lib/models/board.dart` makes the boards and holds the rules. Every board can be solved, and no move can get you stuck.
- `lib/models/difficulty.dart` has the four difficulties. Tune sizes and hardness here.
- `lib/widgets/board_view.dart` draws the board and handles pinch, drag and tap.
- `lib/services/game_storage.dart` keeps the current game on the phone.

Run the tests with `flutter test`. Icons come from `assets/*.svg`: export them to PNG at 1024px, then run `dart run flutter_launcher_icons`.

For a signed Android release, add `android/key.properties` as in the other apps.
