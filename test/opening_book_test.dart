import 'dart:io';

import 'package:chess_analyzer/openings/opening_book.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';

/// Every position of [pgn] played from the usual start, the start first.
List<Position> positionsOf(String pgn) {
  final positions = <Position>[Chess.initial];
  for (final node in PgnGame.parsePgn(pgn).moves.mainline()) {
    final move = positions.last.parseSan(node.san);
    if (move == null) throw ArgumentError('Illegal move ${node.san}');
    positions.add(positions.last.play(move));
  }
  return positions;
}

void main() {
  // The list as the app ships it.
  final book = OpeningBook.parse(File(openingsAsset).readAsStringSync());

  test("has every opening on Lichess's list", () {
    expect(book.length, 3865);
  });

  test('names positions', () {
    expect(book.at(Chess.initial), isNull);
    expect(book.at(positionsOf('1. e4').last), const Opening('B00', "King's Pawn Game"));
    expect(
      book.at(positionsOf('1. e4 e5 2. Nf3 Nc6 3. Bc4').last),
      const Opening('C50', 'Italian Game'),
    );
    expect(
      book.at(positionsOf('1. e4 c5 2. Nf3 d6 3. d4 cxd4 4. Nxd4 Nf6 5. Nc3 a6').last),
      const Opening('B90', 'Sicilian Defense: Najdorf Variation'),
    );
  });

  test('finds the name whatever order the moves were played in', () {
    final queensGambit = book.at(positionsOf('1. d4 d5 2. c4 e6 3. Nc3 Nf6').last);
    expect(queensGambit?.name, startsWith("Queen's Gambit Declined"));
    expect(book.at(positionsOf('1. c4 Nf6 2. Nc3 e6 3. d4 d5').last), queensGambit);
  });

  test("a game keeps its opening's name after it leaves the known lines", () {
    final game = positionsOf('1. e4 e5 2. Nf3 Nc6 3. Bc4 Nf6 4. a4 a5 5. h4 h5 6. Ra3 Ra6');
    expect(book.at(game.last), isNull);
    expect(book.of(game), isNotNull);
    expect(book.of(game)!.name, startsWith('Italian Game'));
    expect(book.of(game, 5), const Opening('C50', 'Italian Game')); // after 3. Bc4
    expect(book.of(game, 0), isNull);
    expect(book.of(game, 99), book.of(game));
    expect(book.of(const []), isNull);
  });

  test('the key leaves out the move counters', () {
    final later = Chess.fromSetup(Setup.parseFen('$kInitialEPD 7 30'));
    expect(openingKey(later), openingKey(Chess.initial));
    expect(openingKey(Chess.initial), kInitialEPD);
  });

  test('reads comments and broken lines without trouble', () {
    final small = OpeningBook.parse('# A comment\n\n$kInitialEPD\tA00\tStart\nbroken line\n');
    expect(small.length, 1);
    expect(small.at(Chess.initial), const Opening('A00', 'Start'));
  });
}
