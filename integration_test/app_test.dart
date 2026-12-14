// Runs the real app, with the real Stockfish engine, on a device or emulator:
//   flutter test integration_test -d <device id>
import 'package:chess_analyzer/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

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
