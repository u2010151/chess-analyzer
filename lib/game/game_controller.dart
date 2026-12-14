import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

/// A move that was played, with its notation.
class PlayedMove {
  const PlayedMove(this.move, this.san);

  final Move move;
  final String san;
}

/// Holds the game being entered on the board: every position reached, the
/// moves between them, and which one is on screen.
///
/// A game starts from the usual starting position, or from a position set up
/// on the board editor.
///
/// Moving back and then playing a different move replaces the rest of the
/// line, so you can explore alternatives from any point.
class GameController extends ChangeNotifier {
  final List<Position> _positions = [Chess.initial];
  final List<PlayedMove> _moves = [];
  int _cursor = 0; // index into _positions

  /// The side the user is playing; the app suggests moves for this side.
  Side mySide = Side.white;

  Position get position => _positions[_cursor];

  /// The position the game starts from.
  Position get start => _positions.first;

  /// The starting position as FEN if it was set up, or null if it is the
  /// usual one.
  String? get startFen => isUsualStart(start) ? null : start.fen;

  /// Every position of the game, the starting position first.
  List<Position> get positions => List.unmodifiable(_positions);
  List<PlayedMove> get moves => List.unmodifiable(_moves);
  int get cursor => _cursor;
  Move? get lastMove => _cursor == 0 ? null : _moves[_cursor - 1].move;

  bool get isMyTurn => position.turn == mySide;
  bool get canGoBack => _cursor > 0;
  bool get canGoForward => _cursor < _moves.length;

  /// Plays [move] from the position on screen. Returns false if illegal.
  bool play(Move move) {
    final pos = position;
    final normalized = move is NormalMove ? pos.normalizeMove(move) : move;
    if (!pos.isLegal(normalized)) return false;
    final (next, san) = pos.makeSan(normalized);
    _positions.removeRange(_cursor + 1, _positions.length);
    _moves.removeRange(_cursor, _moves.length);
    _positions.add(next);
    _moves.add(PlayedMove(normalized, san));
    _cursor++;
    notifyListeners();
    return true;
  }

  /// Plays a move given in UCI notation (as Stockfish reports it).
  bool playUci(String uci) {
    final move = Move.parse(uci);
    return move != null && play(move);
  }

  void goTo(int ply) {
    final target = ply.clamp(0, _moves.length);
    if (target == _cursor) return;
    _cursor = target;
    notifyListeners();
  }

  void back() => goTo(_cursor - 1);
  void forward() => goTo(_cursor + 1);

  void setMySide(Side side) {
    if (side == mySide) return;
    mySide = side;
    notifyListeners();
  }

  /// Starts a new game from the usual starting position.
  void reset() => setUp(Chess.initial);

  /// Starts a new game from [start], a position set up on the board editor.
  void setUp(Position start) {
    _positions
      ..clear()
      ..add(start);
    _moves.clear();
    _cursor = 0;
    notifyListeners();
  }

  /// The moves played so far in UCI notation, for saving.
  List<String> get movesUci => [for (final m in _moves) m.move.uci];

  /// Replaces the game with [uciMoves] played from [startFen] (the usual
  /// starting position if null) and shows the position after [cursor] of
  /// them. Stops at the first move that is not legal, and starts from the
  /// usual position if [startFen] is not one, so a damaged save still gives a
  /// valid game.
  void restore(List<String> uciMoves, {required int cursor, String? startFen}) {
    _positions
      ..clear()
      ..add(_readStart(startFen));
    _moves.clear();
    for (final uci in uciMoves) {
      final parsed = Move.parse(uci);
      if (parsed == null) break;
      final pos = _positions.last;
      final move = parsed is NormalMove ? pos.normalizeMove(parsed) : parsed;
      if (!pos.isLegal(move)) break;
      final (next, san) = pos.makeSan(move);
      _positions.add(next);
      _moves.add(PlayedMove(move, san));
    }
    _cursor = cursor.clamp(0, _moves.length);
    notifyListeners();
  }
}

Position _readStart(String? fen) {
  if (fen == null) return Chess.initial;
  try {
    return Chess.fromSetup(Setup.parseFen(fen));
  } on FenException {
    return Chess.initial;
  } on PositionSetupException {
    return Chess.initial;
  }
}

/// Whether [position] is the usual starting position, whatever its move
/// counters say.
bool isUsualStart(Position position) =>
    position.board == Chess.initial.board &&
    position.turn == Side.white &&
    position.castles == Chess.initial.castles &&
    position.epSquare == null;

/// Converts a UCI principal variation into SAN starting from [from].
/// Stops at the first move that is not legal (stale engine output).
List<String> pvToSan(Position from, List<String> pv, {int max = 10}) {
  final sans = <String>[];
  var pos = from;
  for (final uci in pv.take(max)) {
    final parsed = Move.parse(uci);
    if (parsed == null) break;
    final move = parsed is NormalMove ? pos.normalizeMove(parsed) : parsed;
    if (!pos.isLegal(move)) break;
    final (next, san) = pos.makeSan(move);
    sans.add(san);
    pos = next;
  }
  return sans;
}

/// Formats a line as "12. Nf3 Nc6 13. Bb5" given the position it starts from.
String formatLine(Position from, List<String> sans) {
  final b = StringBuffer();
  var moveNo = from.fullmoves;
  var white = from.turn == Side.white;
  for (var i = 0; i < sans.length; i++) {
    if (white) {
      b.write('$moveNo. ');
    } else if (i == 0) {
      b.write('$moveNo… ');
    }
    b.write(sans[i]);
    if (i < sans.length - 1) b.write(' ');
    if (!white) moveNo++;
    white = !white;
  }
  return b.toString();
}
