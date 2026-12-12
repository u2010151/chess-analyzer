/// Parsing of Stockfish's UCI `info` output into analysis lines.
library;

/// One candidate line from the engine (one `multipv` entry).
class EngineLine {
  const EngineLine({
    required this.multipv,
    required this.depth,
    required this.pv,
    this.cp,
    this.mate,
  });

  /// 1 = best line, 2 = second best, ...
  final int multipv;
  final int depth;

  /// Centipawns from the point of view of the side to move.
  final int? cp;

  /// Moves to mate from the point of view of the side to move
  /// (negative: the side to move gets mated).
  final int? mate;

  /// Principal variation in UCI notation, e.g. `['e2e4', 'e7e5']`.
  final List<String> pv;
}

/// Parses one engine output line. Returns null for anything that is not a
/// complete, exact-score `info` line with a principal variation.
EngineLine? parseInfoLine(String line) {
  if (!line.startsWith('info ')) return null;
  final t = line.split(' ');
  int? depth, cp, mate;
  var multipv = 1;
  List<String>? pv;
  for (var i = 1; i < t.length; i++) {
    switch (t[i]) {
      case 'depth':
        depth = int.tryParse(t[++i]);
      case 'multipv':
        multipv = int.tryParse(t[++i]) ?? 1;
      case 'score':
        final kind = t[++i];
        final value = int.tryParse(t[++i]);
        if (kind == 'cp') cp = value;
        if (kind == 'mate') mate = value;
      case 'lowerbound' || 'upperbound':
        return null; // not an exact score yet
      case 'string':
        return null;
      case 'pv':
        pv = t.sublist(i + 1).where((m) => m.isNotEmpty).toList();
        i = t.length;
    }
  }
  if (depth == null || pv == null || pv.isEmpty) return null;
  if (cp == null && mate == null) return null;
  return EngineLine(multipv: multipv, depth: depth, cp: cp, mate: mate, pv: pv);
}

/// If [line] is a `bestmove` line, returns the move (or `(none)`).
String? parseBestMove(String line) {
  if (!line.startsWith('bestmove')) return null;
  final t = line.split(' ');
  return t.length > 1 ? t[1] : '(none)';
}
