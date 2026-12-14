import 'package:dartchess/dartchess.dart';

import '../game/game_controller.dart' show isUsualStart;

/// A game read from PGN: its moves and what the PGN says about it.
class PgnGameInfo {
  const PgnGameInfo({
    required this.moves,
    this.startFen,
    this.white,
    this.black,
    this.result,
    this.date,
  });

  /// The moves in UCI notation from the starting position, as
  /// [GameController.restore] takes them.
  final List<String> moves;

  /// The position the game starts from as FEN, when the PGN sets one up.
  /// Null for the usual starting position.
  final String? startFen;

  /// The players' names, if the PGN gives them.
  final String? white;
  final String? black;

  /// "1-0", "0-1" or "1/2-1/2"; null if the PGN does not say.
  final String? result;

  /// When the game was played, as the PGN writes it ("2026.12.12"); null if
  /// unknown.
  final String? date;
}

/// Why a PGN could not be read, in words to show the user.
class PgnImportException implements Exception {
  const PgnImportException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Reads the games in [text], which may hold one game or several.
///
/// Only the main line is kept: variations and comments are left out. Throws a
/// [PgnImportException] if no game in it can be read.
List<PgnGameInfo> readPgn(String text) {
  final input = text.replaceAll('\r\n', '\n').trim();
  if (input.isEmpty) throw const PgnImportException('Paste a game first.');
  if (RegExp(r'^https?://', caseSensitive: false).hasMatch(input)) {
    throw const PgnImportException(
      "That's a link. Paste the game's PGN (its moves) instead, or use the "
      'Lichess or Chess.com tab.',
    );
  }
  final games = <PgnGameInfo>[];
  PgnImportException? firstError;
  for (final game in PgnGame.parseMultiGamePgn(input)) {
    try {
      final info = _read(game);
      if (info != null) games.add(info);
    } on PgnImportException catch (e) {
      firstError ??= e;
    }
  }
  if (games.isEmpty) {
    throw firstError ??
        const PgnImportException('No moves found. A game looks like this: 1. e4 e5 2. Nf3 Nc6');
  }
  return games;
}

/// Plays [sans] from the starting position and returns them in UCI notation,
/// or null if one of them is not legal.
List<String>? uciFromSans(Iterable<String> sans) {
  Position pos = Chess.initial;
  final moves = <String>[];
  for (final san in sans) {
    final move = pos.parseSan(_castlingWithLetters(san));
    if (move == null) return null;
    moves.add(move.uci);
    pos = pos.play(move);
  }
  return moves;
}

PgnGameInfo? _read(PgnGame<PgnNodeData> game) {
  final headers = game.headers;
  final variant = headers['Variant']?.trim();
  if (variant != null &&
      variant.isNotEmpty &&
      !const {'standard', 'chess', 'from position'}.contains(variant.toLowerCase())) {
    throw PgnImportException('This is a $variant game. Only standard chess can be imported.');
  }
  final start = _start(headers['FEN']?.trim());
  Position pos = start;
  final moves = <String>[];
  for (final node in game.moves.mainline()) {
    final move = pos.parseSan(_castlingWithLetters(node.san));
    if (move == null) {
      final number = '${pos.fullmoves}${pos.turn == Side.white ? '.' : '…'}';
      throw PgnImportException('$number ${node.san} is not a legal move at that point.');
    }
    moves.add(move.uci);
    pos = pos.play(move);
  }
  if (moves.isEmpty) return null;

  String? header(String key) {
    final value = headers[key]?.trim();
    return value == null || value.isEmpty || value.startsWith('?') || value == '*' ? null : value;
  }

  return PgnGameInfo(
    moves: moves,
    startFen: isUsualStart(start) ? null : start.fen,
    white: header('White'),
    black: header('Black'),
    result: header('Result'),
    date: header('Date'),
  );
}

/// The position a game starts from, given the PGN's FEN header if it has one.
Position _start(String? fen) {
  if (fen == null || fen.isEmpty) return Chess.initial;
  try {
    return Chess.fromSetup(Setup.parseFen(fen));
  } on FenException {
    throw const PgnImportException(
      "The game's starting position (its FEN) can't be read.",
    );
  } on PositionSetupException {
    throw const PgnImportException(
      "The game's starting position (its FEN) is not a possible chess position.",
    );
  }
}

/// Some programs write castling with zeros ("0-0"); SAN uses the letter O.
String _castlingWithLetters(String san) => san.startsWith('0-0') ? san.replaceAll('0', 'O') : san;
