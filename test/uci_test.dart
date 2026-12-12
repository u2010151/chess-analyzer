import 'package:chess_analyzer/engine/uci.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses a centipawn line', () {
    final l = parseInfoLine(
        'info depth 14 seldepth 20 multipv 2 score cp -35 nodes 123 nps 1000 pv e7e5 g1f3 b8c6')!;
    expect(l.depth, 14);
    expect(l.multipv, 2);
    expect(l.cp, -35);
    expect(l.mate, isNull);
    expect(l.pv, ['e7e5', 'g1f3', 'b8c6']);
  });

  test('parses a mate line', () {
    final l = parseInfoLine('info depth 30 multipv 1 score mate -2 pv h7h6 d1h5')!;
    expect(l.mate, -2);
    expect(l.cp, isNull);
  });

  test('ignores bound scores, strings and lines without pv', () {
    expect(parseInfoLine('info depth 10 multipv 1 score cp 20 lowerbound pv e2e4'), isNull);
    expect(parseInfoLine('info string NNUE evaluation enabled'), isNull);
    expect(parseInfoLine('info depth 10 currmove e2e4 currmovenumber 1'), isNull);
    expect(parseInfoLine('readyok'), isNull);
  });

  test('parses bestmove', () {
    expect(parseBestMove('bestmove e2e4 ponder e7e5'), 'e2e4');
    expect(parseBestMove('bestmove (none)'), '(none)');
    expect(parseBestMove('info depth 1'), isNull);
  });
}
