/// Opening names, such as "C50 Italian Game", looked up by position.
///
/// The names come from Lichess's list of openings (lichess-org/chess-openings,
/// public domain under CC0), turned into assets/openings.tsv by
/// tool/build_openings.dart. Looking up the position rather than the moves
/// finds the name whatever order the moves were played in.
///
/// This file uses only Dart and dartchess, so the tool can use it too.
library;

import 'package:dartchess/dartchess.dart';

/// Where the app keeps the list.
const openingsAsset = 'assets/openings.tsv';

/// A named opening.
class Opening {
  const Opening(this.eco, this.name);

  /// The opening's code in the Encyclopaedia of Chess Openings, such as "C50".
  final String eco;

  /// Such as "Italian Game: Giuoco Piano".
  final String name;

  @override
  bool operator ==(Object other) => other is Opening && other.eco == eco && other.name == name;

  @override
  int get hashCode => Object.hash(eco, name);

  @override
  String toString() => '$eco $name';
}

/// What the list stores for [position]: its pieces, the side to move,
/// castling rights and any en passant square. The move counters are left
/// out, so a position has the same key however it was reached.
String openingKey(Position position) {
  final fen = position.fen;
  var end = 0;
  for (var spaces = 0; spaces < 4; spaces++) {
    end = fen.indexOf(' ', end + 1);
    if (end == -1) return fen;
  }
  return fen.substring(0, end);
}

/// Every named opening position.
class OpeningBook {
  /// Reads the list as tool/build_openings.dart writes it: one opening a line,
  /// as key, code and name separated by tabs. Lines starting with # are
  /// comments.
  factory OpeningBook.parse(String text) {
    final byKey = <String, Opening>{};
    for (final line in text.split('\n')) {
      if (line.isEmpty || line.startsWith('#')) continue;
      final fields = line.split('\t');
      if (fields.length != 3) continue;
      byKey[fields[0]] = Opening(fields[1], fields[2]);
    }
    return OpeningBook._(byKey);
  }

  OpeningBook._(this._byKey);

  final Map<String, Opening> _byKey;

  /// How many positions have a name.
  int get length => _byKey.length;

  /// The name of [position], or null if it has none.
  Opening? at(Position position) => _byKey[openingKey(position)];

  /// The opening of a game whose positions are [positions], the starting
  /// position first, as far as position [upTo] (all of them if null): the
  /// name of the last position on the way that has one. A game keeps its
  /// opening's name after it leaves the known lines.
  Opening? of(List<Position> positions, [int? upTo]) {
    if (positions.isEmpty) return null;
    final last = (upTo ?? positions.length - 1).clamp(0, positions.length - 1);
    for (var i = last; i >= 0; i--) {
      if (at(positions[i]) case final opening?) return opening;
    }
    return null;
  }
}
