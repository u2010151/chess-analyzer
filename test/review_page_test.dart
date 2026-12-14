import 'package:chess_analyzer/openings/opening_book.dart';
import 'package:chess_analyzer/review/game_review.dart';
import 'package:chess_analyzer/ui/review_page.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'review_fixtures.dart';

void main() {
  late GameReview review;
  int? explored;

  /// Opens the review of the queen blunder game, played as Black.
  Future<void> openReview(WidgetTester tester) async {
    final game = gameOf(queenBlunderMoves);
    review = GameReview(
      positions: game.positions,
      moves: game.moves,
      evaluate: fakeEvaluate(game, queenBlunderLines),
    );
    addTearDown(review.dispose);
    explored = null;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  explored = await Navigator.of(context).push<int>(
                    MaterialPageRoute(
                      builder: (_) => ReviewPage(
                        review: review,
                        mySide: Side.black,
                        orientation: Side.black,
                        opening: const Opening('C40', "King's Knight Opening"),
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows both accuracies and the summary when the review is done', (tester) async {
    await openReview(tester);

    expect(review.isComplete, isTrue);
    expect(find.text('Black · You'), findsOneWidget);
    expect(find.text('100.0%'), findsOneWidget); // White
    expect(find.text('${review.accuracy.black!.toStringAsFixed(1)}%'), findsOneWidget);
    expect(find.textContaining('Tap Next mistake'), findsOneWidget);
    expect(find.textContaining('Reviewing move'), findsNothing);
    expect(find.text("C40 King's Knight Opening"), findsOneWidget);
  });

  testWidgets('Next mistake goes to the blunder and names the better move', (tester) async {
    await openReview(tester);

    await tester.tap(find.text('Next mistake'));
    await tester.pumpAndSettle();

    expect(find.text('2… Qh4'), findsOneWidget);
    expect(find.text('?? Blunder'), findsOneWidget);
    expect(find.text('Better was Nc6.'), findsOneWidget);
    expect(find.textContaining('Engine line: 2… Nc6 3. Bb5'), findsOneWidget);
    expect(find.textContaining("Black's winning chances: 47% → 4%"), findsOneWidget);

    // That was the only one.
    final next = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Next mistake'));
    expect(next.onPressed, isNull);
  });

  testWidgets('the arrows step through the moves', (tester) async {
    await openReview(tester);

    await tester.tap(find.byTooltip('Forward'));
    await tester.pumpAndSettle();
    expect(find.text('1. e4'), findsWidgets); // also in the list of moves
    expect(find.text('★ Best'), findsOneWidget);
    expect(find.text("The engine's top choice."), findsOneWidget);

    await tester.tap(find.byTooltip('End'));
    await tester.pumpAndSettle();
    expect(find.text('3. Nxh4'), findsWidgets);
    expect(find.textContaining("White's winning chances: 96% → 96%"), findsOneWidget);

    await tester.tap(find.byTooltip('Start'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tap Next mistake'), findsOneWidget);
  });

  testWidgets('Explore on board returns the move on screen', (tester) async {
    await openReview(tester);

    await tester.tap(find.text('Next mistake'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Explore on board'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Explore on board'));
    await tester.pumpAndSettle();

    expect(explored, 4);
    expect(find.text('Open'), findsOneWidget);
  });
}
