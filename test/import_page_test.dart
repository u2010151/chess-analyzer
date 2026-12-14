import 'package:chess_analyzer/import/game_sources.dart';
import 'package:chess_analyzer/ui/import_page.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeSource implements GameSource {
  FakeSource(this.name, {this.games = const [], this.error});

  @override
  final String name;

  @override
  String get host => '${name.toLowerCase()}.example';

  final List<OnlineGame> games;
  final GameSourceException? error;
  final asked = <String>[];

  @override
  Future<List<OnlineGame>> recentGames(String username, {int max = 20}) async {
    asked.add(username);
    if (error case final error?) throw error;
    return games;
  }
}

final lostGame = OnlineGame(
  moves: const ['e2e4', 'e7e5'],
  mySide: Side.black,
  opponent: 'opp',
  opponentRating: 1500,
  outcome: GameOutcome.lost,
  speed: 'Blitz',
  playedAt: DateTime(2025, 3, 4),
  opening: "King's Pawn Game",
);

/// Opens the import page from a button, like the main screen does. Returns
/// a getter for what the page handed back.
Future<ImportResult? Function()> openImport(
  WidgetTester tester, {
  Side mySide = Side.white,
  bool replacesGame = false,
  List<GameSource>? sources,
}) async {
  ImportResult? result;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () async {
                result = await Navigator.of(context).push<ImportResult>(
                  MaterialPageRoute(
                    builder: (_) => ImportPage(
                      mySide: mySide,
                      replacesGame: replacesGame,
                      sources: sources ?? [FakeSource('Lichess'), FakeSource('Chess.com')],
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
  return () => result;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('imports a pasted game as the side chosen', (tester) async {
    final result = await openImport(tester);
    await tester.enterText(find.byType(TextField), '1. e4 e5 2. Nf3 Nc6');
    await tester.tap(find.text('Black'));
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();

    expect(find.text('Open'), findsOneWidget); // back on the first screen
    expect(result()?.moves, ['e2e4', 'e7e5', 'g1f3', 'b8c6']);
    expect(result()?.mySide, Side.black);
  });

  testWidgets('imports a pasted game that starts from a set-up position', (tester) async {
    final result = await openImport(tester);
    await tester.enterText(
      find.byType(TextField),
      '[FEN "k7/8/8/8/8/8/8/K6R w - - 0 1"]\n\n1. Rh8+ Kb7',
    );
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();

    expect(result()?.moves, ['h1h8', 'a8b7']);
    expect(result()?.startFen, 'k7/8/8/8/8/8/8/K6R w - - 0 1');
  });

  testWidgets('knows your side in a pasted game from a username used before', (tester) async {
    SharedPreferences.setMockInitialValues({'import.username.lichess': 'Thibault'});
    final result = await openImport(tester);
    await tester.enterText(
      find.byType(TextField),
      '[White "Someone"]\n[Black "thibault"]\n\n1. e4 e5',
    );
    await tester.pump();
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
    expect(result()?.mySide, Side.black);
  });

  testWidgets('says why a pasted game cannot be read', (tester) async {
    final result = await openImport(tester);
    await tester.enterText(find.byType(TextField), '1. e4 e5 2. Ke3');
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2. Ke3 is not a legal move'), findsOneWidget);
    expect(result(), isNull);
  });

  testWidgets('lets you pick one game of several', (tester) async {
    final result = await openImport(tester);
    await tester.enterText(find.byType(TextField), '''
[White "Anna"]
[Black "Ben"]
[Result "1-0"]

1. e4 e5 2. Qh5 Nc6 3. Bc4 Nf6 4. Qxf7# 1-0

[White "Ben"]
[Black "Anna"]
[Result "1/2-1/2"]

1. d4 d5 1/2-1/2
''');
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
    expect(find.text('This PGN has 2 games. Pick one:'), findsOneWidget);
    expect(find.text('½-½ · 1 move'), findsOneWidget);

    await tester.tap(find.text('Ben – Anna'));
    await tester.pumpAndSettle();
    expect(result()?.moves, ['d2d4', 'd7d5']);
  });

  testWidgets('finds your games on a site and asks before replacing the game on the board', (
    tester,
  ) async {
    final lichess = FakeSource('Lichess', games: [lostGame]);
    final result = await openImport(
      tester,
      replacesGame: true,
      sources: [lichess, FakeSource('Chess.com')],
    );
    await tester.tap(find.text('Lichess'));
    await tester.pumpAndSettle();
    expect(find.text('Only the username is sent, to lichess.example.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Lichess username'), 'thibault');
    await tester.tap(find.text('Find games'));
    await tester.pumpAndSettle();
    expect(lichess.asked, ['thibault']);
    expect(find.text('Lost'), findsOneWidget);
    expect(find.text('vs opp (1500)'), findsOneWidget);
    expect(find.text("Blitz · as Black · 4 Mar 2025 · 1 move\nKing's Pawn Game"), findsOneWidget);

    await tester.tap(find.text('vs opp (1500)'));
    await tester.pumpAndSettle();
    expect(find.text('Replace the current game?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Import game'), findsOneWidget); // still on the page
    expect(result(), isNull);

    await tester.tap(find.text('vs opp (1500)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();
    expect(result()?.moves, ['e2e4', 'e7e5']);
    expect(result()?.mySide, Side.black);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('import.username.lichess'), 'thibault');
  });

  testWidgets("shows the site's answer when no games come back", (tester) async {
    await openImport(
      tester,
      sources: [
        FakeSource(
          'Lichess',
          error: const GameSourceException('No Lichess player is called "xy".'),
        ),
        FakeSource('Chess.com'),
      ],
    );
    await tester.tap(find.text('Lichess'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Lichess username'), 'x');
    await tester.tap(find.text('Find games'));
    await tester.pumpAndSettle();
    expect(find.text('"x" is too short to be a username.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Lichess username'), 'xy');
    await tester.tap(find.text('Find games'));
    await tester.pumpAndSettle();
    expect(find.text('No Lichess player is called "xy".'), findsOneWidget);

    await tester.tap(find.text('Chess.com'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Chess.com username'), 'newcomer');
    await tester.tap(find.text('Find games'));
    await tester.pumpAndSettle();
    expect(find.text('No finished games of standard chess found for "newcomer".'), findsOneWidget);
  });

  testWidgets('fills in the username used last time', (tester) async {
    SharedPreferences.setMockInitialValues({'import.username.chess.com': 'MagnusCarlsen'});
    await openImport(tester);
    await tester.tap(find.text('Chess.com'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.widgetWithText(TextField, 'Chess.com username'));
    expect(field.controller?.text, 'MagnusCarlsen');
  });
}
