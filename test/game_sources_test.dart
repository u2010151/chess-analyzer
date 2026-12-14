import 'dart:convert';

import 'package:chess_analyzer/app_info.dart';
import 'package:chess_analyzer/import/game_sources.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A client that answers from [respond] and keeps every request.
(http.Client, List<http.Request>) fakeClient(
  Future<http.Response> Function(http.Request request) respond,
) {
  final requests = <http.Request>[];
  return (
    MockClient((request) {
      requests.add(request);
      return respond(request);
    }),
    requests,
  );
}

http.Response ok(String body) => http.Response.bytes(utf8.encode(body), 200);

Matcher throwsSourceError(String part) =>
    throwsA(isA<GameSourceException>().having((e) => e.message, 'message', contains(part)));

void main() {
  group('Lichess', () {
    final lines = [
      {
        'variant': 'standard',
        'speed': 'blitz',
        'status': 'mate',
        'lastMoveAt': DateTime.utc(2026, 12, 13, 10).millisecondsSinceEpoch,
        'players': {
          'white': {
            'user': {'name': 'thibault', 'id': 'thibault'},
            'rating': 1822,
          },
          'black': {
            'user': {'name': 'Beknur77777', 'id': 'beknur77777'},
            'rating': 1802,
          },
        },
        'winner': 'white',
        'opening': {'name': "King's Gambit"},
        'moves': 'e4 e5 f4 exf4',
      },
      {
        'variant': 'standard',
        'speed': 'rapid',
        'status': 'stalemate',
        'createdAt': DateTime.utc(2026, 12, 12).millisecondsSinceEpoch,
        'players': {
          'white': {'aiLevel': 3},
          'black': {
            'user': {'name': 'Thibault', 'id': 'thibault'},
            'rating': 1830,
          },
        },
        'moves': 'd4 d5',
      },
      // Not standard chess, never started, or broken: left out.
      {'variant': 'chess960', 'status': 'mate', 'moves': 'e4 e5', 'players': {}},
      {'variant': 'standard', 'status': 'aborted', 'moves': 'e4', 'players': {}},
      {
        'variant': 'standard',
        'status': 'resign',
        'moves': 'e4 e4',
        'players': {
          'white': {
            'user': {'name': 'thibault', 'id': 'thibault'},
          },
          'black': {'aiLevel': 1},
        },
      },
    ];

    test('fetches finished standard games, naming the app', () async {
      final (client, requests) = fakeClient((_) async => ok(lines.map(jsonEncode).join('\n')));
      final games = await LichessSource(client).recentGames(' Thibault ');

      final request = requests.single;
      expect(request.url.host, 'lichess.org');
      expect(request.url.path, '/api/games/user/Thibault');
      expect(request.url.queryParameters['max'], '20');
      expect(request.url.queryParameters['perfType'], contains('blitz'));
      expect(request.headers['User-Agent'], httpUserAgent);
      expect(request.headers['Accept'], 'application/x-ndjson');

      expect(games, hasLength(2));
      final won = games.first;
      expect(won.moves, ['e2e4', 'e7e5', 'f2f4', 'e5f4']);
      expect(won.mySide, Side.white);
      expect(won.opponent, 'Beknur77777');
      expect(won.opponentRating, 1802);
      expect(won.outcome, GameOutcome.won);
      expect(won.speed, 'Blitz');
      expect(won.opening, "King's Gambit");
      expect(won.playedAt.toUtc(), DateTime.utc(2026, 12, 13, 10));

      final drawn = games.last;
      expect(drawn.mySide, Side.black);
      expect(drawn.opponent, 'Stockfish level 3');
      expect(drawn.opponentRating, isNull);
      expect(drawn.outcome, GameOutcome.drawn);
      expect(drawn.opening, isNull);
    });

    test('says what went wrong', () async {
      Future<void> expectError(http.Response response, String message) async {
        final (client, _) = fakeClient((_) async => response);
        await expectLater(LichessSource(client).recentGames('nobody'), throwsSourceError(message));
      }

      await expectError(
        http.Response('{"error":"Not found"}', 404),
        'No Lichess player is called "nobody"',
      );
      await expectError(http.Response('', 429), 'Wait a minute');
      await expectError(http.Response('', 503), 'error 503');
      await expectError(ok('{not json'), "couldn't read");

      final (offline, _) = fakeClient((_) => throw http.ClientException('Connection refused'));
      await expectLater(
        LichessSource(offline).recentGames('nobody'),
        throwsSourceError("Couldn't reach Lichess"),
      );
    });

    test('checks the username before asking', () async {
      final (client, requests) = fakeClient((_) async => ok(''));
      final source = LichessSource(client);
      await expectLater(source.recentGames('  '), throwsSourceError('Type a username'));
      await expectLater(source.recentGames('a/b'), throwsSourceError('Usernames only have'));
      await expectLater(source.recentGames('x'), throwsSourceError('"x" is too short'));
      await expectLater(source.recentGames('a' * 31), throwsSourceError('too long'));
      expect(requests, isEmpty);
      expect(await source.recentGames('nobody'), isEmpty);
    });
  });

  group('Chess.com', () {
    Map<String, Object?> game({
      required int endTime,
      required String white,
      required String black,
      String whiteResult = 'win',
      String blackResult = 'resigned',
      String rules = 'chess',
      String timeClass = 'rapid',
      String moves = '1. e4 e5 2. Nf3 Nc6',
      String? fen,
    }) => {
      'end_time': endTime,
      'rules': rules,
      'time_class': timeClass,
      'white': {'username': white, 'rating': 2000, 'result': whiteResult},
      'black': {'username': black, 'rating': 1900, 'result': blackResult},
      'pgn': '[White "$white"]\n[Black "$black"]\n${fen == null ? '' : '[FEN "$fen"]\n'}\n$moves',
    };

    const base = 'https://api.chess.com/pub/player/magnuscarlsen/games';
    final responses = <String, Object>{
      '$base/archives': {
        'archives': [
          '$base/2026/08', // more than three months back: not read
          '$base/2026/10',
          '$base/2026/11',
          'https://elsewhere.example/2026/11', // not Chess.com: not followed
          'http://api.chess.com/pub/player/magnuscarlsen/games/2026/11', // not encrypted
          '$base/2026/12',
        ],
      },
      '$base/2026/12': {
        'games': [
          game(endTime: 300, white: 'MagnusCarlsen', black: 'a', moves: '1. d4 d5'),
          game(endTime: 400, white: 'b', black: 'MagnusCarlsen', rules: 'chess960'),
        ],
      },
      '$base/2026/11': {
        'games': [
          game(
            endTime: 200,
            white: 'c',
            black: 'magnuscarlsen',
            whiteResult: 'agreed',
            blackResult: 'agreed',
            timeClass: 'blitz',
          ),
          game(
            endTime: 250,
            white: 'd',
            black: 'MagnusCarlsen',
            fen: 'k7/8/8/8/8/8/8/K6R w - - 0 1', // set up: loaded from there
            moves: '1. Rh8+',
          ),
        ],
      },
      '$base/2026/10': {
        'games': [
          game(endTime: 100, white: 'e', black: 'MagnusCarlsen'),
          game(
            endTime: 150,
            white: 'MagnusCarlsen',
            black: 'f',
            whiteResult: 'checkmated',
            blackResult: 'win',
          ),
        ],
      },
    };

    test('reads the latest months, newest game first', () async {
      final (client, requests) = fakeClient((request) async {
        final body = responses[request.url.toString()];
        return body == null ? http.Response('', 404) : ok(jsonEncode(body));
      });
      final games = await ChessComSource(client).recentGames('MagnusCarlsen');

      expect(requests.map((r) => r.url.toString()), [
        '$base/archives',
        '$base/2026/12',
        '$base/2026/11',
        '$base/2026/10',
      ]);
      expect(requests.every((r) => r.headers['User-Agent'] == httpUserAgent), isTrue);

      expect(games.map((g) => g.opponent), ['a', 'd', 'c', 'f', 'e']);
      final first = games.first;
      expect(first.moves, ['d2d4', 'd7d5']);
      expect(first.startFen, isNull);
      expect(first.mySide, Side.white);
      expect(first.outcome, GameOutcome.won);
      expect(first.opponentRating, 1900);
      expect(first.speed, 'Rapid');
      expect(first.playedAt, DateTime.fromMillisecondsSinceEpoch(300 * 1000));
      expect(games[1].startFen, 'k7/8/8/8/8/8/8/K6R w - - 0 1');
      expect(games[1].moves, ['h1h8']);
      expect(games[2].mySide, Side.black);
      expect(games[2].outcome, GameOutcome.drawn);
      expect(games[2].speed, 'Blitz');
      expect(games[3].outcome, GameOutcome.lost);
      expect(games[4].outcome, GameOutcome.lost);
    });

    test('stops once it has enough games', () async {
      final (client, requests) = fakeClient(
        (request) async => ok(jsonEncode(responses[request.url.toString()])),
      );
      final games = await ChessComSource(client).recentGames('magnuscarlsen', max: 1);
      expect(games.single.opponent, 'a');
      expect(requests, hasLength(2));
    });

    test('says when there is no such player, and copes with none of their games', () async {
      final (missing, _) = fakeClient(
        (_) async => http.Response('{"code":0,"message":"User \\"nobody\\" not found."}', 404),
      );
      await expectLater(
        ChessComSource(missing).recentGames('nobody'),
        throwsSourceError('No Chess.com player is called "nobody"'),
      );

      final (empty, _) = fakeClient((_) async => ok('{"archives":[]}'));
      expect(await ChessComSource(empty).recentGames('newcomer'), isEmpty);
    });
  });
}
