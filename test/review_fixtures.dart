import 'package:chess_analyzer/engine/uci.dart';
import 'package:chess_analyzer/game/game_controller.dart';

/// Plays [uciMoves] from the starting position.
GameController gameOf(List<String> uciMoves) {
  final game = GameController();
  for (final m in uciMoves) {
    if (!game.playUci(m)) throw ArgumentError('illegal move $m');
  }
  return game;
}

/// 1. e4 e5 2. Nf3 Qh4?? 3. Nxh4: Black gives the queen away.
const queenBlunderMoves = ['e2e4', 'e7e5', 'g1f3', 'd8h4', 'f3h4'];

/// What a fake engine says about each position of [queenBlunderMoves], from
/// the side to move's point of view.
const queenBlunderLines = [
  (cp: 30, pv: ['e2e4', 'e7e5']), // start
  (cp: -30, pv: ['e7e5', 'g1f3']), // after 1. e4
  (cp: 30, pv: ['g1f3', 'b8c6']), // after 1... e5
  (cp: -30, pv: ['b8c6', 'f1b5']), // after 2. Nf3: Nc6 is best
  (cp: 900, pv: ['f3h4', 'g8f6']), // after 2... Qh4: Nxh4 wins the queen
  (cp: -900, pv: ['g8f6', 'h4f3']), // after 3. Nxh4
];

/// A stand-in for the engine that answers from [lines], one per position of
/// [game], and records the positions it was asked about in [asked].
Future<EngineLine?> Function(String fen) fakeEvaluate(
  GameController game,
  List<({int cp, List<String> pv})> lines, {
  List<String>? asked,
}) {
  final byFen = {for (var i = 0; i < lines.length; i++) game.positions[i].fen: lines[i]};
  return (fen) async {
    asked?.add(fen);
    final line = byFen[fen];
    if (line == null) throw StateError('No engine line for $fen');
    return EngineLine(multipv: 1, depth: 16, cp: line.cp, pv: line.pv);
  };
}
