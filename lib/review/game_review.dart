/// Game Review: the engine looks at every position of a game, then each move
/// gets a label (Best … Blunder) and each side an accuracy score.
///
/// Chances of winning, accuracy and the limits for an inaccuracy, a mistake and
/// a blunder follow Lichess's published method, so the numbers can be compared
/// with a Lichess analysis of the same game.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

import '../engine/uci.dart';
import '../game/game_controller.dart';

/// How hard the engine looks at each position during a review.
const reviewDepth = 16;
const reviewMoveTime = Duration(milliseconds: 600);

/// Chances of winning, 0..100, for a score in centipawns from that side's point
/// of view. Scores beyond ±10 pawns count as ±10 pawns.
double winPercent(int cp) {
  final c = cp.clamp(-1000, 1000);
  return 50 + 50 * (2 / (1 + math.exp(-0.00368208 * c)) - 1);
}

/// Accuracy of one move, 0..100, from the mover's chances of winning before
/// and after it.
double moveAccuracy(double winBefore, double winAfter) {
  if (winAfter >= winBefore) return 100;
  final raw = 103.1668100711649 * math.exp(-0.04354415386753951 * (winBefore - winAfter)) -
      3.166924740191411;
  // +1 allows for the engine's own imprecision, as Lichess does.
  return (raw + 1).clamp(0.0, 100.0);
}

enum MoveLabel {
  best('Best', '★'),
  excellent('Excellent', '!'),
  good('Good', '✓'),
  inaccuracy('Inaccuracy', '?!'),
  mistake('Mistake', '?'),
  blunder('Blunder', '??');

  const MoveLabel(this.title, this.symbol);

  final String title;

  /// Shown next to the move and on the board.
  final String symbol;

  /// An inaccuracy, a mistake or a blunder.
  bool get isError => index >= inaccuracy.index;
}

/// The label for a move that cost the mover [winLoss] points of their chances
/// of winning (0..100). The engine's own choice is always Best.
MoveLabel labelFor({required bool isBest, required double winLoss}) {
  if (isBest) return MoveLabel.best;
  if (winLoss >= 15) return MoveLabel.blunder;
  if (winLoss >= 10) return MoveLabel.mistake;
  if (winLoss >= 5) return MoveLabel.inaccuracy;
  if (winLoss >= 2) return MoveLabel.good;
  return MoveLabel.excellent;
}

/// "+1.25", "-0.40", "0.00": a score in centipawns, shown in pawns.
String formatPawns(int cp) => '${cp > 0 ? '+' : ''}${(cp / 100).toStringAsFixed(2)}';

/// The engine's verdict on one position of the game.
@immutable
class PositionEval {
  const PositionEval({required this.whiteWin, required this.text, this.pv = const []});

  /// From the engine's best line in a position where [turn] is to move.
  factory PositionEval.fromLine(EngineLine line, Side turn) {
    final sign = turn == Side.white ? 1 : -1;
    if (line.mate case final mate?) {
      final m = mate * sign; // positive: White mates
      return PositionEval(
        whiteWin: winPercent(m > 0 ? 1000 : -1000),
        text: m > 0 ? '#$m' : '-#${-m}',
        pv: line.pv,
      );
    }
    final cp = line.cp! * sign;
    return PositionEval(whiteWin: winPercent(cp), text: formatPawns(cp), pv: line.pv);
  }

  /// For a position where the game is over.
  factory PositionEval.gameOver(Position pos) {
    if (pos.isCheckmate) {
      final whiteWon = pos.turn == Side.black;
      return PositionEval(
        whiteWin: winPercent(whiteWon ? 1000 : -1000),
        text: whiteWon ? '1-0' : '0-1',
      );
    }
    return const PositionEval(whiteWin: 50, text: '½-½');
  }

  /// White's chances of winning, 0..100.
  final double whiteWin;

  /// The score from White's point of view, such as "+0.35" or "-#2", or the
  /// result ("1-0", "½-½") when the game is over.
  final String text;

  /// The engine's best line from here, in UCI notation. Empty when the game
  /// is over.
  final List<String> pv;
}

/// The review of one move.
@immutable
class MoveReview {
  const MoveReview({
    required this.ply,
    required this.played,
    required this.side,
    required this.before,
    required this.after,
    required this.label,
  });

  /// 1 for White's first move, 2 for Black's reply, and so on.
  final int ply;
  final PlayedMove played;

  /// Who played it.
  final Side side;

  /// The engine's verdict on the positions before and after the move.
  final PositionEval before;
  final PositionEval after;

  final MoveLabel label;

  /// The mover's chances of winning before and after the move, 0..100.
  double get winBefore => _forMover(before.whiteWin);
  double get winAfter => _forMover(after.whiteWin);

  double _forMover(double whiteWin) => side == Side.white ? whiteWin : 100 - whiteWin;

  double get accuracy => moveAccuracy(winBefore, winAfter);

  /// The engine's choice in the position before the move, in UCI notation,
  /// when it was not the move played.
  String? get betterMove => label == MoveLabel.best ? null : before.pv.firstOrNull;
}

/// Reviews [played], the move made in [position], given the engine's verdicts
/// before and after it.
MoveReview reviewMove({
  required int ply,
  required Position position,
  required PlayedMove played,
  required PositionEval before,
  required PositionEval after,
}) {
  final side = position.turn;
  final best = before.pv.firstOrNull;
  final isBest = best != null && _isSameMove(position, played.move, best);
  final whiteLoss = before.whiteWin - after.whiteWin;
  final loss = side == Side.white ? whiteLoss : -whiteLoss;
  return MoveReview(
    ply: ply,
    played: played,
    side: side,
    before: before,
    after: after,
    label: labelFor(isBest: isBest, winLoss: math.max(0, loss)),
  );
}

/// Whether [uci], as the engine writes it, is [played] (castling is written
/// differently by the engine and by the game).
bool _isSameMove(Position position, Move played, String uci) {
  final move = Move.parse(uci);
  if (move == null) return false;
  return (move is NormalMove ? position.normalizeMove(move) : move) == played;
}

/// Each side's accuracy over the game, 0..100, from White's chances of winning
/// in every position ([whiteWins], starting position first). [firstMover]
/// made the first move: White, unless the game started from a set-up
/// position with Black to move. Null for a side that made no move.
///
/// Lichess's method: the mean of the move accuracies, weighted by how much the
/// chances were swinging around each move (calm positions count less),
/// averaged with their harmonic mean, which a single blunder pulls down.
({double? white, double? black}) gameAccuracy(
  List<double> whiteWins, {
  Side firstMover = Side.white,
}) {
  final n = whiteWins.length;
  if (n < 2) return (white: null, black: null);
  // One window of positions for each move: the first window repeated for the
  // first few moves, then a window sliding along the game.
  final size = ((n - 1) ~/ 10).clamp(2, 8);
  final first = whiteWins.sublist(0, size);
  final windows = [
    for (var i = 0; i < size - 2; i++) first,
    for (var i = 0; i + size <= n; i++) whiteWins.sublist(i, i + size),
  ];
  final white = <(double, double)>[];
  final black = <(double, double)>[];
  for (var i = 0; i < n - 1; i++) {
    final weight = _standardDeviation(windows[i]).clamp(0.5, 12.0);
    final byWhite = i.isEven == (firstMover == Side.white);
    final before = byWhite ? whiteWins[i] : 100 - whiteWins[i];
    final after = byWhite ? whiteWins[i + 1] : 100 - whiteWins[i + 1];
    (byWhite ? white : black).add((moveAccuracy(before, after), weight));
  }
  return (white: _sideAccuracy(white), black: _sideAccuracy(black));
}

double? _sideAccuracy(List<(double, double)> moves) {
  if (moves.isEmpty) return null;
  var weighted = 0.0, weights = 0.0, inverses = 0.0;
  for (final (accuracy, weight) in moves) {
    weighted += accuracy * weight;
    weights += weight;
    inverses += 1 / math.max(1, accuracy);
  }
  return (weighted / weights + moves.length / inverses) / 2;
}

double _standardDeviation(List<double> values) {
  final mean = values.reduce((a, b) => a + b) / values.length;
  final variance =
      values.fold(0.0, (sum, v) => sum + (v - mean) * (v - mean)) / values.length;
  return math.sqrt(variance);
}

/// Reviews a whole game with the engine, one position at a time.
///
/// Listeners hear about every position the engine finishes, so a screen can
/// show the moves reviewed so far while the engine works on the rest. A
/// review that is cancelled keeps what it has done, and [run] continues from
/// there.
class GameReview extends ChangeNotifier {
  GameReview({
    required List<Position> positions,
    required List<PlayedMove> moves,
    required this.evaluate,
    this.timeout = const Duration(seconds: 15),
  })  : assert(positions.length == moves.length + 1),
        positions = List.unmodifiable(positions),
        moves = List.unmodifiable(moves),
        _evals = List.filled(positions.length, null),
        _reviews = List.filled(moves.length, null);

  /// Every position of the game, the starting position first.
  final List<Position> positions;

  /// The moves between them.
  final List<PlayedMove> moves;

  /// Asks the engine for its best line in a position, given as FEN. Null if
  /// the engine could not answer.
  final Future<EngineLine?> Function(String fen) evaluate;

  /// The longest wait for the engine on one position before giving up.
  final Duration timeout;

  final List<PositionEval?> _evals;
  final List<MoveReview?> _reviews;
  int _evaluated = 0;
  ({double? white, double? black})? _accuracy;
  bool _running = false;
  bool _cancelled = false;
  bool _failed = false;
  bool _disposed = false;

  /// Whether this is a review of the game that starts from [start] with
  /// [uciMoves], its moves in UCI notation.
  bool isFor(Position start, List<String> uciMoves) =>
      positions.first == start && listEquals([for (final m in moves) m.move.uci], uciMoves);

  bool get isRunning => _running;

  /// The engine stopped answering before the review was done.
  bool get failed => _failed;

  /// How many positions the engine has looked at so far.
  int get evaluated => _evaluated;

  bool get isComplete => _evaluated == positions.length;

  /// The engine's verdict on the position after [ply] moves (0: the start).
  PositionEval? evalAt(int ply) => _evals[ply];

  /// The review of move [ply] (1 is White's first move). Null until the
  /// positions before and after it have both been looked at.
  MoveReview? moveAt(int ply) => ply < 1 || ply > moves.length ? null : _reviews[ply - 1];

  /// Each side's accuracy, once the whole game is reviewed.
  ({double? white, double? black}) get accuracy {
    if (!isComplete) return (white: null, black: null);
    return _accuracy ??= gameAccuracy(
      [for (final e in _evals) e!.whiteWin],
      firstMover: positions.first.turn,
    );
  }

  /// How many of [side]'s moves got each label so far.
  Map<MoveLabel, int> countsFor(Side side) {
    final counts = {for (final label in MoveLabel.values) label: 0};
    for (final r in _reviews) {
      if (r != null && r.side == side) counts[r.label] = counts[r.label]! + 1;
    }
    return counts;
  }

  /// Starts the review, or continues it after [cancel] or a failure.
  Future<void> run() async {
    _cancelled = false;
    if (_running || isComplete || _disposed) return;
    _running = true;
    _failed = false;
    _notify();
    try {
      for (var i = 0; i < positions.length && !_cancelled; i++) {
        if (_evals[i] != null) continue;
        final position = positions[i];
        final PositionEval eval;
        if (position.isGameOver) {
          eval = PositionEval.gameOver(position);
        } else {
          final line = await _ask(position.fen);
          if (_cancelled) break;
          if (line == null) {
            _failed = true;
            break;
          }
          eval = PositionEval.fromLine(line, position.turn);
        }
        _record(i, eval);
        _notify();
      }
    } finally {
      _running = false;
      _notify();
    }
  }

  Future<EngineLine?> _ask(String fen) async {
    try {
      return await evaluate(fen).timeout(timeout);
    } on TimeoutException {
      debugPrint('Game Review: no answer from the engine on $fen');
      return null;
    } catch (e) {
      debugPrint('Game Review: the engine failed on $fen: $e');
      return null;
    }
  }

  void _record(int i, PositionEval eval) {
    _evals[i] = eval;
    _evaluated++;
    if (i > 0 && _evals[i - 1] != null) _reviews[i - 1] = _reviewOf(i);
    if (i < moves.length && _evals[i + 1] != null) _reviews[i] = _reviewOf(i + 1);
  }

  MoveReview _reviewOf(int ply) => reviewMove(
        ply: ply,
        position: positions[ply - 1],
        played: moves[ply - 1],
        before: _evals[ply - 1]!,
        after: _evals[ply]!,
      );

  /// Stops the review once the engine has finished the position it is on.
  void cancel() => _cancelled = true;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelled = true;
    super.dispose();
  }
}
