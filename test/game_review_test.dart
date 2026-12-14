import 'dart:async';

import 'package:chess_analyzer/engine/uci.dart';
import 'package:chess_analyzer/game/game_controller.dart';
import 'package:chess_analyzer/review/game_review.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

import 'review_fixtures.dart';

/// Lets pending async work run.
Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('winning chances and accuracy', () {
    test('winPercent is even at 0, symmetric, and capped at 10 pawns', () {
      expect(winPercent(0), 50);
      expect(winPercent(120) + winPercent(-120), closeTo(100, 1e-9));
      expect(winPercent(1000), closeTo(97.54, 0.01));
      expect(winPercent(5000), winPercent(1000));
      expect(winPercent(-5000), winPercent(-1000));
    });

    test('moveAccuracy is 100 without a loss and falls with the loss', () {
      expect(moveAccuracy(50, 50), 100);
      expect(moveAccuracy(40, 60), 100);
      expect(moveAccuracy(60, 50), closeTo(64.58, 0.01));
      expect(moveAccuracy(100, 0), 0);
    });

    test('gameAccuracy credits each move to the side that made it', () {
      // White's chances: unchanged by the first move, then down to 10%.
      const wins = [50.0, 50.0, 10.0];
      final whiteFirst = gameAccuracy(wins);
      expect(whiteFirst.white, 100); // 1. ... kept the chances
      expect(whiteFirst.black, 100); // 1... ... raised Black's
      final blackFirst = gameAccuracy(wins, firstMover: Side.black);
      expect(blackFirst.black, 100);
      expect(blackFirst.white, closeTo(15.9, 0.1)); // White's move threw them away
    });

    test('labelFor uses the 5 / 10 / 15 point limits', () {
      MoveLabel label(double loss) => labelFor(isBest: false, winLoss: loss);
      expect(label(0), MoveLabel.excellent);
      expect(label(1.99), MoveLabel.excellent);
      expect(label(2), MoveLabel.good);
      expect(label(4.99), MoveLabel.good);
      expect(label(5), MoveLabel.inaccuracy);
      expect(label(9.99), MoveLabel.inaccuracy);
      expect(label(10), MoveLabel.mistake);
      expect(label(15), MoveLabel.blunder);
      expect(labelFor(isBest: true, winLoss: 40), MoveLabel.best);
    });

    test('gameAccuracy: perfect play, and sides without moves', () {
      expect(gameAccuracy([50]), (white: null, black: null));

      final oneMove = gameAccuracy([50, 50]);
      expect(oneMove.white, closeTo(100, 1e-9));
      expect(oneMove.black, isNull);

      final perfect = gameAccuracy(List.filled(30, 50.0));
      expect(perfect.white, closeTo(100, 1e-9));
      expect(perfect.black, closeTo(100, 1e-9));
    });

    test('gameAccuracy: a blunder lowers only that side', () {
      // White's view of the queen blunder game: +0.30 until 2... Qh4, then +9.
      final accuracy = gameAccuracy([30, 30, 30, 30, 900, 900].map(winPercent).toList());
      expect(accuracy.white, closeTo(100, 1e-9));
      expect(accuracy.black, closeTo(20.0, 1.0));
    });
  });

  group('PositionEval', () {
    test("turns the engine's score into White's point of view", () {
      final afterE4 = PositionEval.fromLine(
        const EngineLine(multipv: 1, depth: 10, cp: 50, pv: ['e7e5']),
        Side.black,
      );
      expect(afterE4.text, '-0.50');
      expect(afterE4.whiteWin, lessThan(50));

      final blackMates = PositionEval.fromLine(
        const EngineLine(multipv: 1, depth: 10, mate: 3, pv: ['d8h4']),
        Side.black,
      );
      expect(blackMates.text, '-#3');
      expect(blackMates.whiteWin, closeTo(2.46, 0.01));
    });

    test('scores a finished game by its result', () {
      final foolsMate = gameOf(['f2f3', 'e7e5', 'g2g4', 'd8h4']).position;
      expect(PositionEval.gameOver(foolsMate).text, '0-1');
      expect(PositionEval.gameOver(foolsMate).whiteWin, closeTo(2.46, 0.01));

      final stalemate = Chess.fromSetup(Setup.parseFen('7k/5Q2/6K1/8/8/8/8/8 b - - 0 1'));
      expect(stalemate.isStalemate, isTrue);
      expect(PositionEval.gameOver(stalemate).text, '½-½');
      expect(PositionEval.gameOver(stalemate).whiteWin, 50);
    });
  });

  test("castling matches the engine's king move and counts as Best", () {
    final game = gameOf(['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1c4', 'g8f6']);
    final before = game.position;
    expect(game.playUci('e1g1'), isTrue);
    final review = reviewMove(
      ply: 7,
      position: before,
      played: game.moves.last,
      before: const PositionEval(whiteWin: 55, text: '+0.30', pv: ['e1g1']),
      after: const PositionEval(whiteWin: 54, text: '+0.25'),
    );
    expect(review.label, MoveLabel.best);
    expect(review.betterMove, isNull);
  });

  group('GameReview', () {
    test('labels every move and scores both sides', () async {
      final game = gameOf(queenBlunderMoves);
      final asked = <String>[];
      final review = GameReview(
        positions: game.positions,
        moves: game.moves,
        evaluate: fakeEvaluate(game, queenBlunderLines, asked: asked),
      );
      var updates = 0;
      review.addListener(() => updates++);

      await review.run();

      expect(review.isComplete, isTrue);
      expect(review.failed, isFalse);
      expect(asked, [for (final p in game.positions) p.fen]);
      expect(updates, greaterThanOrEqualTo(6));
      expect(
        [for (var p = 1; p <= 5; p++) review.moveAt(p)!.label],
        [MoveLabel.best, MoveLabel.best, MoveLabel.best, MoveLabel.blunder, MoveLabel.best],
      );
      final blunder = review.moveAt(4)!;
      expect(blunder.side, Side.black);
      expect(blunder.betterMove, 'b8c6');
      expect(blunder.winBefore - blunder.winAfter, greaterThan(40));
      expect(review.countsFor(Side.black)[MoveLabel.blunder], 1);
      expect(review.countsFor(Side.white)[MoveLabel.best], 3);
      expect(review.accuracy.white, closeTo(100, 1e-9));
      expect(review.accuracy.black, closeTo(20.0, 1.0));
    });

    test('the final checkmate is scored without asking the engine', () async {
      final game = gameOf(['f2f3', 'e7e5', 'g2g4', 'd8h4']);
      final lines = {
        game.positions[0].fen: const EngineLine(multipv: 1, depth: 16, cp: 20, pv: ['e2e4']),
        game.positions[1].fen: const EngineLine(multipv: 1, depth: 16, cp: 60, pv: ['e7e5']),
        game.positions[2].fen: const EngineLine(multipv: 1, depth: 16, cp: -70, pv: ['e2e4']),
        game.positions[3].fen: const EngineLine(multipv: 1, depth: 16, mate: 1, pv: ['d8h4']),
      };
      final review = GameReview(
        positions: game.positions,
        moves: game.moves,
        evaluate: (fen) async => lines[fen] ?? (throw StateError('Asked about $fen')),
      );

      await review.run();

      expect(review.failed, isFalse);
      expect(review.isComplete, isTrue);
      expect(review.evalAt(4)!.text, '0-1');
      expect(review.moveAt(3)!.label, MoveLabel.blunder); // 2. g4?? allows mate
      expect(review.moveAt(4)!.label, MoveLabel.best);
    });

    test('a cancelled review continues where it stopped', () async {
      final game = gameOf(queenBlunderMoves);
      final asked = <String>[];
      final engine = fakeEvaluate(game, queenBlunderLines, asked: asked);
      final gate = Completer<void>();
      final review = GameReview(
        positions: game.positions,
        moves: game.moves,
        evaluate: (fen) async {
          if (asked.length == 3) await gate.future; // hold the fourth position
          return engine(fen);
        },
      );

      final first = review.run();
      await settle();
      review.cancel();
      gate.complete();
      await first;
      expect(review.isRunning, isFalse);
      expect(review.evaluated, 3);
      expect(review.moveAt(2), isNotNull);
      expect(review.moveAt(3), isNull);

      await review.run();
      expect(review.isComplete, isTrue);
      for (final pos in game.positions.take(3)) {
        expect(asked.where((fen) => fen == pos.fen), hasLength(1));
      }
    });

    test('stops when the engine gives no answer, and can try again', () async {
      final game = gameOf(queenBlunderMoves);
      final engine = fakeEvaluate(game, queenBlunderLines);
      var broken = true;
      final review = GameReview(
        positions: game.positions,
        moves: game.moves,
        evaluate: (fen) async => broken ? null : engine(fen),
      );

      await review.run();
      expect(review.failed, isTrue);
      expect(review.evaluated, 0);

      broken = false;
      await review.run();
      expect(review.failed, isFalse);
      expect(review.isComplete, isTrue);
    });

    test('gives up on an engine that never answers', () async {
      final game = gameOf(queenBlunderMoves);
      final review = GameReview(
        positions: game.positions,
        moves: game.moves,
        evaluate: (_) => Completer<EngineLine?>().future,
        timeout: const Duration(milliseconds: 10),
      );
      await review.run();
      expect(review.failed, isTrue);
    });

    test('disposing while the engine works is safe', () async {
      final game = gameOf(queenBlunderMoves);
      final answer = Completer<EngineLine?>();
      final review = GameReview(
        positions: game.positions,
        moves: game.moves,
        evaluate: (_) => answer.future,
      );
      final running = review.run();
      review.dispose();
      answer.complete(const EngineLine(multipv: 1, depth: 1, cp: 0, pv: ['e2e4']));
      await running; // would throw if it notified after dispose
      expect(review.evaluated, 0);
    });

    test('isFor tells whether the game has changed', () {
      final game = gameOf(queenBlunderMoves);
      final review = GameReview(
        positions: game.positions,
        moves: game.moves,
        evaluate: fakeEvaluate(game, queenBlunderLines),
      );
      const start = Chess.initial;
      expect(review.isFor(start, queenBlunderMoves), isTrue);
      expect(review.isFor(start, [...queenBlunderMoves, 'g8f6']), isFalse);
      expect(review.isFor(start, queenBlunderMoves.take(4).toList()), isFalse);
      // The same moves from another starting position make another game.
      final setUp = Chess.fromSetup(
        Setup.parseFen('rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 5'),
      );
      expect(review.isFor(setUp, queenBlunderMoves), isFalse);
    });

    test('a game from a set-up position with Black to move is reviewed', () async {
      // Black: Kg8, Bc6. White: Kg1, Qd1. Black to move, at move 30.
      final start = Chess.fromSetup(Setup.parseFen('6k1/8/2b5/8/8/8/8/3Q2K1 b - - 0 30'));
      final game = GameController()..setUp(start);
      expect(game.playUci('c6d5'), isTrue); // 30... Bd5
      expect(game.playUci('d1d2'), isTrue); // 31. Qd2?? instead of taking it
      // From the side to move's point of view, as the engine reports it.
      final lines = [
        (cp: 0, pv: ['c6d5']),
        (cp: 0, pv: ['d1d5']),
        (cp: 300, pv: ['d5c4']),
      ];
      final review = GameReview(
        positions: game.positions,
        moves: game.moves,
        evaluate: fakeEvaluate(game, lines),
      );
      await review.run();
      expect(review.isComplete, isTrue);
      expect(review.moveAt(1)!.side, Side.black);
      expect(review.moveAt(1)!.label, MoveLabel.best);
      expect(review.moveAt(2)!.side, Side.white);
      expect(review.moveAt(2)!.label, MoveLabel.blunder);
      // The blunder counts against White, who made it.
      expect(review.accuracy.black, 100);
      expect(review.accuracy.white, lessThan(60));
    });
  });
}
