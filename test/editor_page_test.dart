import 'package:chess_analyzer/ui/editor_page.dart';
import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the editor from a button, like the main screen does. Returns a
/// getter for the position it handed back.
Future<Position? Function()> openEditor(
  WidgetTester tester, {
  Position initial = Chess.initial,
  bool replacesGame = false,
}) async {
  // A phone-sized screen.
  tester.view.physicalSize = const Size(1179, 2556);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  Position? result;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () async {
                result = await Navigator.of(context).push<Position>(
                  MaterialPageRoute(
                    builder: (_) => EditorPage(initial: initial, replacesGame: replacesGame),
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

/// Taps [square] on the board, seen from White's side.
Future<void> tapSquare(WidgetTester tester, Square square) async {
  final board = find.byType(ChessboardEditor);
  final topLeft = tester.getTopLeft(board);
  final size = tester.getSize(board).width / 8;
  await tester.tapAt(
    topLeft + Offset((square.file.value + 0.5) * size, (7 - square.rank.value + 0.5) * size),
  );
  await tester.pump();
}

/// Chooses a piece below the board and puts it on [squares].
Future<void> place(WidgetTester tester, String piece, List<Square> squares) async {
  await tester.tap(find.byKey(ValueKey('palette-$piece')));
  await tester.pump();
  for (final square in squares) {
    await tapSquare(tester, square);
  }
}

Pieces piecesOnBoard(WidgetTester tester) =>
    tester.widget<ChessboardEditor>(find.byType(ChessboardEditor)).pieces;

bool canAnalyse(WidgetTester tester) =>
    tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Analyse')).onPressed != null;

void main() {
  testWidgets('sets up a position piece by piece and hands it back', (tester) async {
    final result = await openEditor(tester);
    expect(canAnalyse(tester), isTrue); // the usual starting position
    final boardSize = tester.getSize(find.byType(ChessboardEditor));

    await tester.tap(find.text('Clear board'));
    await tester.pump();
    expect(piecesOnBoard(tester), isEmpty);
    expect(find.text('Put some pieces on the board.'), findsOneWidget);
    expect(canAnalyse(tester), isFalse);
    // The message never changes the board's size under the user's finger.
    expect(tester.getSize(find.byType(ChessboardEditor)), boardSize);

    await place(tester, 'white-king', [Square.e1]);
    expect(find.text('Put a black king on the board.'), findsOneWidget);
    await place(tester, 'black-king', [Square.e8]);
    await place(tester, 'white-queen', [Square.e7]);
    expect(
      find.text("Black's king is in check, so it must be Black to move."),
      findsOneWidget,
    );
    expect(canAnalyse(tester), isFalse);

    await tester.tap(find.text('Black to move'));
    await tester.pump();
    expect(canAnalyse(tester), isTrue);

    await tester.tap(find.text('Analyse'));
    await tester.pumpAndSettle();
    expect(result()?.fen, '4k3/4Q3/8/8/8/8/8/4K3 b - - 0 1');
  });

  testWidgets('a king moves instead of being added, and pieces can be removed', (tester) async {
    await openEditor(tester);
    await place(tester, 'white-king', [Square.d4]);
    expect(piecesOnBoard(tester)[Square.d4], Piece.whiteKing);
    expect(piecesOnBoard(tester)[Square.e1], isNull);
    expect(piecesOnBoard(tester).values.where((p) => p == Piece.whiteKing), hasLength(1));

    await tester.tap(find.byTooltip('Remove pieces'));
    await tester.pump();
    expect(find.text('Tap pieces to remove them.'), findsOneWidget);
    await tapSquare(tester, Square.a2);
    await tapSquare(tester, Square.a3); // empty: nothing happens
    expect(piecesOnBoard(tester)[Square.a2], isNull);
    expect(piecesOnBoard(tester), hasLength(31));
  });

  testWidgets('says why a position cannot be analysed', (tester) async {
    await openEditor(tester);
    await tester.tap(find.text('Clear board'));
    await tester.pump();
    await place(tester, 'white-king', [Square.e1]);
    await place(tester, 'black-king', [Square.e8]);
    expect(canAnalyse(tester), isTrue);

    await place(tester, 'white-pawn', [Square.a8]);
    expect(find.text("Pawns can't stand on the first or last rank."), findsOneWidget);
    expect(canAnalyse(tester), isFalse);
    await place(tester, 'black-pawn', [Square.a8]);
    expect(find.text("Pawns can't stand on the first or last rank."), findsOneWidget);
    await place(tester, 'black-knight', [Square.a8]);
    expect(canAnalyse(tester), isTrue);

    await place(tester, 'white-pawn', [
      Square.a2, Square.b2, Square.c2, Square.d2, Square.e2, Square.f2, Square.g2, Square.h2, //
      Square.a3,
    ]);
    expect(find.text('White has more than 8 pawns.'), findsOneWidget);
    await place(tester, 'white-queen', [Square.a3]);
    expect(canAnalyse(tester), isTrue); // 8 pawns and 10 pieces
    await place(tester, 'white-queen', [
      Square.a4, Square.b4, Square.c4, Square.d4, Square.e4, Square.f4, Square.g4, //
    ]);
    expect(find.text('White has more than 16 pieces.'), findsOneWidget);
    expect(canAnalyse(tester), isFalse);
  });

  testWidgets('castling counts only while the king and rook are at home', (tester) async {
    final result = await openEditor(tester);
    // Below the other choices: on a small screen they are scrolled to.
    final chips = find.byType(FilterChip, skipOffstage: false);
    expect(chips, findsNWidgets(4));

    await tester.ensureVisible(find.text('White O-O', skipOffstage: false));
    await tester.pump();
    await tester.tap(find.text('White O-O'));
    await tester.pump();
    // Moving Black's rook from a8 ends Black's queenside castling.
    await place(tester, 'black-rook', [Square.a6]);
    await tester.tap(find.byTooltip('Remove pieces'));
    await tester.pump();
    await tapSquare(tester, Square.a8);
    expect(chips, findsNWidgets(3));

    await tester.tap(find.text('Analyse'));
    await tester.pumpAndSettle();
    final castles = result()!.castles;
    expect(castles.rookOf(Side.white, CastlingSide.king), isNull);
    expect(castles.rookOf(Side.white, CastlingSide.queen), Square.a1);
    expect(castles.rookOf(Side.black, CastlingSide.king), Square.h8);
    expect(castles.rookOf(Side.black, CastlingSide.queen), isNull);
  });

  testWidgets('asks before replacing a game with moves', (tester) async {
    final result = await openEditor(tester, replacesGame: true);
    await tester.tap(find.text('Analyse'));
    await tester.pumpAndSettle();
    expect(find.text('Replace the current game?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(EditorPage), findsOneWidget);
    expect(result(), isNull);

    await tester.tap(find.text('Analyse'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();
    expect(result()?.fen, kInitialFEN);
  });

  testWidgets('opens on the position it is given, and loads a FEN', (tester) async {
    // Black to move after 1. e4, at move 1.
    final afterE4 = Chess.initial.play(Move.parse('e2e4')!);
    final result = await openEditor(tester, initial: afterE4);
    expect(piecesOnBoard(tester)[Square.e4], Piece.whitePawn);

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enter FEN'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Load'));
    await tester.pump();
    expect(find.text('Type or paste a FEN first.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'not a position');
    await tester.tap(find.text('Load'));
    await tester.pump();
    expect(find.text("That isn't a FEN."), findsOneWidget);

    await tester.enterText(find.byType(TextField), '6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 40');
    await tester.tap(find.text('Load'));
    await tester.pumpAndSettle();
    expect(piecesOnBoard(tester), hasLength(6));
    expect(find.byType(FilterChip, skipOffstage: false), findsNothing);

    await tester.tap(find.text('Analyse'));
    await tester.pumpAndSettle();
    expect(result()?.fen, '6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 40');
  });
}
