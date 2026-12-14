import 'package:chess_analyzer/game/game_controller.dart';
import 'package:chess_analyzer/import/pgn_import.dart';
import 'package:flutter_test/flutter_test.dart';

/// The SAN of [uciMoves] as the app shows them once loaded.
List<String> sansOf(List<String> uciMoves) {
  final game = GameController()..restore(uciMoves, cursor: uciMoves.length);
  return [for (final m in game.moves) m.san];
}

Matcher throwsImportError(String part) =>
    throwsA(isA<PgnImportException>().having((e) => e.message, 'message', contains(part)));

void main() {
  test('reads a PGN from Lichess with its headers', () {
    const pgn = '''
[Event "Rated rapid game"]
[Site "https://lichess.org/fTNjuEAP"]
[Date "2026.12.13"]
[White "thibault"]
[Black "Beknur77777"]
[Result "1-0"]
[WhiteElo "1822"]
[BlackElo "1802"]
[Opening "King's Gambit Accepted"]

1. e4 e5 2. f4 exf4 3. Nf3 Bc5 4. Bc4 Nc6 5. d4 Bb6 6. Bxf4 a6 7. O-O h6 1-0
''';
    final games = readPgn(pgn);
    expect(games, hasLength(1));
    final game = games.single;
    expect(game.white, 'thibault');
    expect(game.black, 'Beknur77777');
    expect(game.result, '1-0');
    expect(game.date, '2026.12.13');
    expect(sansOf(game.moves), [
      'e4',
      'e5',
      'f4',
      'exf4',
      'Nf3',
      'Bc5',
      'Bc4',
      'Nc6',
      'd4',
      'Bb6',
      'Bxf4',
      'a6',
      'O-O',
      'h6',
    ]);
  });

  test('reads a PGN from Chess.com with clock comments', () {
    const pgn = '''
[Event "Live Chess"]
[Site "Chess.com"]
[White "bubeliang"]
[Black "MagnusCarlsen"]
[Result "0-1"]
[SetUp "1"]
[FEN "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"]
[Termination "MagnusCarlsen won by resignation"]

1. e4 {[%clk 0:02:59.9]} 1... c5 {[%clk 0:02:58.6]} 2. c3 {[%clk 0:02:58.8]}
2... Nf6 {[%clk 0:02:57.1]} 3. e5 {[%clk 0:02:58.1]} 3... Nd5 {[%clk 0:02:56.9]} 0-1
''';
    final game = readPgn(pgn).single;
    expect(game.black, 'MagnusCarlsen');
    expect(sansOf(game.moves), ['e4', 'c5', 'c3', 'Nf6', 'e5', 'Nd5']);
  });

  test('reads bare moves, with or without numbers and spaces', () {
    for (final text in ['1. e4 e5 2. Nf3 Nc6', '1.e4 e5 2.Nf3 Nc6', 'e4 e5 Nf3 Nc6']) {
      final game = readPgn(text).single;
      expect(sansOf(game.moves), ['e4', 'e5', 'Nf3', 'Nc6'], reason: text);
      expect(game.white, isNull, reason: text);
      expect(game.result, isNull, reason: text);
    }
  });

  test('keeps the main line and skips variations, comments and annotations', () {
    final game = readPgn('1. e4 e5 (1... c5 2. Nf3) 2. Nf3!? {A good move} Nc6 \$1 3. Bb5 *')
        .single;
    expect(sansOf(game.moves), ['e4', 'e5', 'Nf3', 'Nc6', 'Bb5']);
  });

  test('castling and promotion load into the game as played', () {
    final castling = readPgn('1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. O-O Nf6').single;
    expect(sansOf(castling.moves).last, 'Nf6');
    expect(sansOf(castling.moves)[6], 'O-O');

    final zeros = readPgn('1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. 0-0 Nf6').single;
    expect(zeros.moves, castling.moves);

    final promotion = readPgn('1. e4 d5 2. exd5 c6 3. dxc6 Qb6 4. cxb7 Qxb2 5. bxa8=Q Qxc1 6. Qxa7')
        .single;
    expect(sansOf(promotion.moves), contains('bxa8=Q'));
  });

  test('reads every game of a PGN with several', () {
    const pgn = '''
[White "Anna"]
[Black "Ben"]
[Result "1-0"]

1. e4 e5 2. Qh5 Nc6 3. Bc4 Nf6 4. Qxf7# 1-0

[White "Ben"]
[Black "Anna"]
[Result "0-1"]

1. f3 e5 2. g4 Qh4# 0-1
''';
    final games = readPgn(pgn);
    expect(games.map((g) => g.white), ['Anna', 'Ben']);
    expect(games.map((g) => g.moves.length), [7, 4]);
  });

  test('explains what is wrong with a PGN it cannot read', () {
    expect(() => readPgn('   '), throwsImportError('Paste a game first'));
    expect(() => readPgn('https://lichess.org/fTNjuEAP'), throwsImportError("That's a link"));
    expect(() => readPgn('hello there'), throwsImportError('No moves found'));
    expect(() => readPgn('1. e4 e5 2. Ke3'), throwsImportError('2. Ke3 is not a legal move'));
    expect(() => readPgn('1. e4 e5 2. Nf3 Ke6'), throwsImportError('2… Ke6 is not a legal move'));
    expect(
      () => readPgn('[Variant "Chess960"]\n\n1. e4 e5'),
      throwsImportError('Only standard chess'),
    );
    expect(
      () => readPgn('[FEN "8/8/8/8/8/8/k7/K7 w - - 0 1"]\n\n1. Kb1'),
      throwsImportError('not a possible chess position'),
    );
    expect(
      () => readPgn('[FEN "this is not a position"]\n\n1. e4'),
      throwsImportError("can't be read"),
    );
  });

  test('reads a game from a set-up position', () {
    final game = readPgn(
      '[SetUp "1"]\n[FEN "k7/8/8/8/8/8/8/K6R b - - 5 40"]\n\n40... Kb7 41. Rh7+',
    ).single;
    expect(game.startFen, 'k7/8/8/8/8/8/8/K6R b - - 5 40');
    expect(game.moves, ['a8b7', 'h1h7']);
    // The usual starting position, written out, is not a set-up one.
    const usual = '[FEN "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"]\n\n1. e4';
    expect(readPgn(usual).single.startFen, isNull);
    expect(readPgn('1. e4').single.startFen, isNull);
  });

  test('skips a broken game when another one can be read', () {
    const pgn = '''
[White "A"]

1. e4 e5 2. Ke3

[White "B"]

1. d4 d5
''';
    expect(readPgn(pgn).single.white, 'B');
  });

  test('uciFromSans turns SAN into moves, or null if one is illegal', () {
    expect(uciFromSans(['e4', 'e5', 'Nf3']), ['e2e4', 'e7e5', 'g1f3']);
    expect(uciFromSans(['e4', 'e4']), isNull);
    expect(uciFromSans([]), isEmpty);
  });
}
