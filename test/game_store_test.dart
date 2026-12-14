import 'package:chess_analyzer/game/game_controller.dart';
import 'package:chess_analyzer/game/game_store.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('a game with castling and promotion comes back exactly', () {
    final g = GameController();
    // 1.e4 d5 2.exd5 c6 3.dxc6 Nf6 4.cxb7 Nbd7 5.bxa8=N e5 6.Nf3 Bd6 7.Bc4 O-O 8.O-O
    for (final m in [
      'e2e4', 'd7d5', 'e4d5', 'c7c6', 'd5c6', 'g8f6', 'c6b7', 'b8d7', //
      'b7a8n', 'e7e5', 'g1f3', 'f8d6', 'f1c4', 'e8g8', 'e1g1',
    ]) {
      expect(g.playUci(m), isTrue, reason: m);
    }
    g.goTo(9);

    final copy = GameController()..restore(g.movesUci, cursor: g.cursor);
    expect(copy.moves.map((m) => m.san), g.moves.map((m) => m.san));
    expect(copy.moves[8].san, 'bxa8=N');
    expect(copy.moves.last.san, 'O-O');
    expect(copy.cursor, 9);
    expect(copy.position.fen, g.position.fen);
  });

  test('restore stops at the first move that is not legal', () {
    final g = GameController()
      ..restore(['e2e4', 'e7e5', 'e4e5', 'g1f3'], cursor: 10);
    expect(g.moves.map((m) => m.san), ['e4', 'e5']);
    expect(g.cursor, 2);
  });

  test('SavedGame survives a round trip and rejects junk', () {
    const saved = SavedGame(
      moves: ['e2e4', 'c7c5'],
      cursor: 1,
      mySide: Side.black,
      orientation: Side.white,
    );
    final back = SavedGame.fromJson(saved.toJson())!;
    expect(back.moves, saved.moves);
    expect(back.cursor, 1);
    expect(back.mySide, Side.black);
    expect(back.orientation, Side.white);

    expect(back.startFen, isNull);

    // A game from a set-up position keeps its start. A save from before the
    // board editor, without one, starts from the usual position.
    const setUp = SavedGame(
      moves: ['c6d5'],
      cursor: 1,
      mySide: Side.black,
      orientation: Side.black,
      startFen: '6k1/8/2b5/8/8/8/8/3Q2K1 b - - 0 30',
    );
    expect(SavedGame.fromJson(setUp.toJson())!.startFen, setUp.startFen);
    expect(saved.toJson().containsKey('startFen'), isFalse);
    expect(SavedGame.fromJson({...saved.toJson(), 'startFen': 42})!.startFen, isNull);

    expect(SavedGame.fromJson(null), isNull);
    expect(SavedGame.fromJson('hello'), isNull);
    expect(
      SavedGame.fromJson({'moves': [], 'cursor': 0, 'mySide': 'red'}),
      isNull,
    );
  });

  group('GameStore', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('loads nothing before the first save', () async {
      expect(await GameStore().load(), isNull);
    });

    test('loads what it saved', () async {
      final store = GameStore();
      await store.save(
        const SavedGame(
          moves: ['d2d4'],
          cursor: 1,
          mySide: Side.black,
          orientation: Side.black,
        ),
      );
      final loaded = await GameStore().load();
      expect(loaded?.moves, ['d2d4']);
      expect(loaded?.mySide, Side.black);
      expect(loaded?.orientation, Side.black);
    });

    test('a damaged save is ignored instead of crashing', () async {
      SharedPreferences.setMockInitialValues({'game.v1': '{not json'});
      expect(await GameStore().load(), isNull);
    });
  });
}
