// Runs the real app, with the real Stockfish engine, on a device or emulator:
//   flutter test integration_test -d <device id>
import 'package:chess_analyzer/game/game_store.dart';
import 'package:chess_analyzer/main.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistockfish/multistockfish.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('engine suggests a move and playing it hands over to the opponent',
      (tester) async {
    await tester.pumpWidget(const ChessAnalyzerApp());

    await pumpUntilFound(tester, find.textContaining('Best: '));
    expect(find.text('Your move'), findsOneWidget);
    // Wait for the launch screen to fade away before tapping.
    await pumpUntilFound(tester, find.text('Play it').hitTestable());

    await tester.tap(find.text('Play it'));
    await pumpUntilFound(tester, find.text("Opponent's move"));
    expect(find.textContaining('Best: '), findsNothing);
  });

  testWidgets('Game Review finds the blunder in a saved game', (tester) async {
    await waitForEngineSlot();
    await tester.pumpWidget(const ChessAnalyzerApp(
      saved: SavedGame(
        moves: ['e2e4', 'e7e5', 'g1f3', 'd8h4', 'f3h4'], // 2... Qh4?? loses the queen
        cursor: 5,
        mySide: Side.black,
        orientation: Side.black,
      ),
    ));

    final review = find.byTooltip('Review game');
    await pumpUntilFound(tester, review.hitTestable());
    await tester.tap(review);
    await pumpUntilFound(tester, find.textContaining('Tap Next mistake'));

    await tester.tap(find.text('Next mistake'));
    await pumpUntilFound(tester, find.text('?? Blunder'));
    expect(find.text('2… Qh4'), findsOneWidget);
  });

  testWidgets('a pasted game is imported and opens in Game Review', (tester) async {
    await waitForEngineSlot();
    await tester.pumpWidget(const ChessAnalyzerApp());

    final importLink = find.text('Import a game');
    await pumpUntilFound(tester, importLink.hitTestable());
    await tester.tap(importLink);
    await pumpUntilFound(tester, find.text('Import game'));

    await tester.enterText(find.byType(TextField), '1. e4 e5 2. Nf3 Qh4 3. Nxh4');
    await tester.tap(find.text('Black'));
    await tester.tap(find.text('Import'));

    await pumpUntilFound(tester, find.textContaining('Tap Next mistake'));
    await tester.tap(find.text('Next mistake'));
    await pumpUntilFound(tester, find.text('?? Blunder'));
    expect(find.text('2… Qh4'), findsOneWidget);
  });
}

/// Only one Stockfish can run at a time: waits for the previous test's engine
/// to finish shutting down.
Future<void> waitForEngineSlot() async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (Stockfish.debugLiveEngines.isNotEmpty && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

/// Pumps real frames until [finder] matches; the engine runs in real time.
Future<void> pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 90),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 500));
    if (finder.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Timed out waiting for $finder');
}
