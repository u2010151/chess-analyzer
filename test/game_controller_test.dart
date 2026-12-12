import 'package:chess_analyzer/game/game_controller.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('plays legal moves and rejects illegal ones', () {
    final g = GameController();
    expect(g.playUci('e2e4'), isTrue);
    expect(g.playUci('e2e4'), isFalse);
    expect(g.playUci('e7e5'), isTrue);
    expect(g.moves.map((m) => m.san), ['e4', 'e5']);
    expect(g.position.turn, Side.white);
  });

  test('going back and playing a new move replaces the rest of the line', () {
    final g = GameController();
    for (final m in ['e2e4', 'e7e5', 'g1f3']) {
      g.playUci(m);
    }
    g.goTo(1);
    expect(g.canGoForward, isTrue);
    g.playUci('c7c5');
    expect(g.moves.map((m) => m.san), ['e4', 'c5']);
    expect(g.canGoForward, isFalse);
  });

  test('castling given as king-to-g1 (as Stockfish sends it) works', () {
    final g = GameController();
    for (final m in ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1c4', 'g8f6', 'e1g1']) {
      expect(g.playUci(m), isTrue, reason: m);
    }
    expect(g.moves.last.san, 'O-O');
  });

  test('isMyTurn follows the chosen side', () {
    final g = GameController();
    expect(g.isMyTurn, isTrue);
    g.setMySide(Side.black);
    expect(g.isMyTurn, isFalse);
    g.playUci('d2d4');
    expect(g.isMyTurn, isTrue);
  });

  test('pvToSan and formatLine', () {
    final pos = Chess.initial;
    final sans = pvToSan(pos, ['e2e4', 'e7e5', 'g1f3', 'zz', 'b8c6']);
    expect(sans, ['e4', 'e5', 'Nf3']);
    expect(formatLine(pos, sans), '1. e4 e5 2. Nf3');

    final afterE4 = pos.play(Move.parse('e2e4')!);
    expect(formatLine(afterE4, ['e5', 'Nf3']), '1… e5 2. Nf3');
  });

  test('pvToSan stops at the first illegal move', () {
    expect(pvToSan(Chess.initial, ['e2e5', 'e2e4']), isEmpty);
  });
}
