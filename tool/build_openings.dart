// Builds assets/openings.tsv, the opening names the app shows, from Lichess's
// list of openings.
//
// 1. Download a.tsv to e.tsv from https://github.com/lichess-org/chess-openings
//    (public domain, CC0) into an empty folder.
// 2. From this project's folder, run:
//      dart run tool/build_openings.dart <that folder>
//
// Each opening in the source is a line of moves. This plays the moves and
// stores the position they reach, so the app can name a position however its
// moves were ordered.

import 'dart:io';

import 'package:chess_analyzer/openings/opening_book.dart';
import 'package:dartchess/dartchess.dart' hide File;

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln('Usage: dart run tool/build_openings.dart <folder with a.tsv to e.tsv>');
    exit(64);
  }
  final byKey = <String, (String eco, String name, String pgn)>{};
  var lines = 0;
  for (final letter in ['a', 'b', 'c', 'd', 'e']) {
    final file = File('${args.first}/$letter.tsv');
    for (final line in file.readAsLinesSync().skip(1)) {
      if (line.trim().isEmpty) continue;
      final fields = line.split('\t');
      if (fields.length != 3) throw FormatException('Not eco, name and pgn', line);
      final [eco, name, pgn] = fields;
      if (!RegExp(r'^[A-E]\d\d$').hasMatch(eco) || name.contains('\t')) {
        throw FormatException('Unexpected opening', line);
      }
      final key = openingKey(_play(pgn));
      final earlier = byKey[key];
      if (earlier != null) {
        // Lichess gives each position one name. If that ever changes, keep
        // the first, as the list is ordered from general to specific.
        stderr.writeln('Same position: "${earlier.$2}" (${earlier.$3}) and "$name" ($pgn)');
        continue;
      }
      byKey[key] = (eco, name, pgn);
      lines++;
    }
  }

  final out = StringBuffer()
    ..writeln('# Opening names by position: key (FEN without move counters), ECO code, name.')
    ..writeln('# From https://github.com/lichess-org/chess-openings (public domain, CC0).')
    ..writeln('# Built by tool/build_openings.dart. Do not edit by hand.');
  for (final MapEntry(:key, value: (eco, name, _)) in byKey.entries) {
    out.writeln('$key\t$eco\t$name');
  }
  File('assets/openings.tsv').writeAsStringSync(out.toString());
  stdout.writeln('Wrote $lines openings to assets/openings.tsv');
}

/// The position reached by the moves in [pgn], such as "1. e4 e5 2. Nf3".
Position _play(String pgn) {
  Position pos = Chess.initial;
  for (final node in PgnGame.parsePgn(pgn).moves.mainline()) {
    final move = pos.parseSan(node.san);
    if (move == null) throw FormatException('Illegal move ${node.san}', pgn);
    pos = pos.play(move);
  }
  return pos;
}
