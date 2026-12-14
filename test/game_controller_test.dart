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

  group('set-up positions', () {
    // Black: Kg8, Bc6. White: Kg1, Qd1. Black to move, at move 30.
    const fen = '6k1/8/2b5/8/8/8/8/3Q2K1 b - - 0 30';
    final setUp = Chess.fromSetup(Setup.parseFen(fen));

    test('a game can start from a set-up position', () {
      final g = GameController()..playUci('e2e4');
      final heard = <int>[];
      g.addListener(() => heard.add(g.cursor));
      g.setUp(setUp);
      expect(heard, [0]);
      expect(g.start, setUp);
      expect(g.startFen, fen);
      expect(g.moves, isEmpty);
      expect(g.playUci('c6d5'), isTrue); // Black moves first
      expect(g.positions.first, setUp);

      g.reset(); // New game: the usual start again
      expect(g.startFen, isNull);
      expect(g.position, Chess.initial);
    });

    test('restore plays the moves from the saved start', () {
      final g = GameController()..restore(['c6d5', 'd1d5'], cursor: 2, startFen: fen);
      expect(g.moves.map((m) => m.san), ['Bd5', 'Qxd5+']);
      expect(g.startFen, fen);

      // A damaged start gives the usual one, where these moves are illegal.
      final damaged = GameController()..restore(['c6d5'], cursor: 1, startFen: 'nonsense');
      expect(damaged.startFen, isNull);
      expect(damaged.moves, isEmpty);
      expect(GameController().startFen, isNull);
    });

    test('the usual position set up on the editor counts as the usual start', () {
      final g = GameController()..setUp(Chess.fromSetup(Setup.parseFen(kInitialFEN)));
      expect(g.startFen, isNull);
      expect(isUsualStart(setUp), isFalse);
    });
  });

  test('pvToSan stops at the first illegal move', () {
    expect(pvToSan(Chess.initial, ['e2e5', 'e2e4']), isEmpty);
  });
}
