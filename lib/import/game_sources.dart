import 'dart:async';
import 'dart:convert';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../app_info.dart';
import 'pgn_import.dart';

/// How a game ended for the player whose games were fetched.
enum GameOutcome { won, lost, drawn }

/// A finished game found on Lichess or Chess.com.
class OnlineGame {
  const OnlineGame({
    required this.moves,
    required this.mySide,
    required this.opponent,
    this.opponentRating,
    required this.outcome,
    required this.speed,
    required this.playedAt,
    this.opening,
    this.startFen,
  });

  /// The moves in UCI notation, from the starting position.
  final List<String> moves;

  /// The position the game starts from as FEN, when it was set up. Null for
  /// the usual starting position.
  final String? startFen;

  /// The side the player whose games were fetched played.
  final Side mySide;
  final String opponent;
  final int? opponentRating;
  final GameOutcome outcome;

  /// The time control, such as "Blitz".
  final String speed;
  final DateTime playedAt;

  /// The opening's name, when the site gives it.
  final String? opening;
}

/// Why games could not be fetched, in words to show the user.
class GameSourceException implements Exception {
  const GameSourceException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A site the user's recent games can be fetched from.
abstract interface class GameSource {
  /// The site's name, as shown in the app.
  String get name;

  /// Where the username is sent, as told to the user.
  String get host;

  /// The player's most recent finished games of standard chess, newest first.
  /// Throws a [GameSourceException] if they cannot be fetched.
  Future<List<OnlineGame>> recentGames(String username, {int max = 20});
}

/// Checks that [input] can be a Lichess or Chess.com username and returns it
/// without surrounding spaces.
String checkUsername(String input) {
  final name = input.trim();
  if (name.isEmpty) throw const GameSourceException('Type a username first.');
  if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(name)) {
    throw const GameSourceException('Usernames only have letters, numbers, - and _.');
  }
  if (name.length < 2) throw GameSourceException('"$name" is too short to be a username.');
  if (name.length > 30) throw const GameSourceException('That is too long to be a username.');
  return name;
}

const _timeout = Duration(seconds: 20);

/// Fetches [url] and returns its body, or throws a [GameSourceException]
/// that says what went wrong.
Future<String> _fetch(
  http.Client client,
  Uri url, {
  required String site,
  required String username,
  Map<String, String> headers = const {},
}) async {
  final http.Response response;
  try {
    response = await client
        .get(url, headers: {'User-Agent': httpUserAgent, ...headers})
        .timeout(_timeout);
  } on TimeoutException {
    throw GameSourceException('$site took too long to answer. Try again.');
  } on Exception catch (e) {
    debugPrint('$site: $e');
    throw GameSourceException("Couldn't reach $site. Check your internet connection.");
  }
  return switch (response.statusCode) {
    200 => utf8.decode(response.bodyBytes, allowMalformed: true),
    404 => throw GameSourceException('No $site player is called "$username".'),
    429 => throw GameSourceException(
      '$site has had too many requests. Wait a minute and try again.',
    ),
    final code => throw GameSourceException(
      "$site couldn't send the games (error $code). Try again later.",
    ),
  };
}

String _capitalized(String word) =>
    word.isEmpty ? word : '${word[0].toUpperCase()}${word.substring(1)}';

/// The user's games on lichess.org, from its public API.
class LichessSource implements GameSource {
  LichessSource(this._client);

  final http.Client _client;

  @override
  String get name => 'Lichess';

  @override
  String get host => 'lichess.org';

  @override
  Future<List<OnlineGame>> recentGames(String username, {int max = 20}) async {
    final user = checkUsername(username);
    // Finished games only (the API's default), standard chess at any speed.
    final url = Uri.https('lichess.org', '/api/games/user/$user', {
      'max': '$max',
      'perfType': 'ultraBullet,bullet,blitz,rapid,classical,correspondence',
      'opening': 'true',
    });
    final body = await _fetch(
      _client,
      url,
      site: name,
      username: user,
      headers: {'Accept': 'application/x-ndjson'},
    );
    final games = <OnlineGame>[];
    try {
      for (final line in const LineSplitter().convert(body)) {
        if (line.trim().isEmpty) continue;
        if (_readGame(jsonDecode(line), user) case final game?) games.add(game);
      }
    } on FormatException {
      throw const GameSourceException("Lichess sent something the app couldn't read.");
    }
    return games;
  }

  static OnlineGame? _readGame(Object? json, String username) {
    if (json is! Map || json['variant'] != 'standard') return null;
    if (const {'aborted', 'noStart'}.contains(json['status'])) return null;
    final moveText = json['moves'];
    if (moveText is! String) return null;
    final moves = uciFromSans(moveText.split(' ').where((s) => s.isNotEmpty));
    if (moves == null || moves.isEmpty) return null;

    final players = json['players'];
    if (players is! Map) return null;
    final user = username.toLowerCase();
    bool isUser(Object? player) =>
        player is Map &&
        player['user'] is Map &&
        ((player['user'] as Map)['id'] == user ||
            ((player['user'] as Map)['name'] as String?)?.toLowerCase() == user);
    final Side mySide;
    if (isUser(players['white'])) {
      mySide = Side.white;
    } else if (isUser(players['black'])) {
      mySide = Side.black;
    } else {
      return null;
    }
    final opponent = players[mySide.opposite.name];
    final winner = json['winner'];
    final playedMs = json['lastMoveAt'] ?? json['createdAt'];
    final opening = json['opening'];
    return OnlineGame(
      moves: moves,
      mySide: mySide,
      opponent: _playerName(opponent),
      opponentRating: opponent is Map && opponent['rating'] is num
          ? (opponent['rating'] as num).toInt()
          : null,
      outcome: winner == null
          ? GameOutcome.drawn
          : winner == mySide.name
          ? GameOutcome.won
          : GameOutcome.lost,
      speed: _capitalized(json['speed'] as String? ?? ''),
      playedAt: playedMs is num
          ? DateTime.fromMillisecondsSinceEpoch(playedMs.toInt())
          : DateTime.now(),
      opening: opening is Map ? opening['name'] as String? : null,
    );
  }

  static String _playerName(Object? player) {
    if (player is! Map) return 'Anonymous';
    if (player['user'] case {'name': final String name}) return name;
    if (player['aiLevel'] case final num level) return 'Stockfish level $level';
    return 'Anonymous';
  }
}

/// The user's games on chess.com, from its public API.
///
/// Chess.com lists games by month, so this reads the latest months until it
/// has enough games, at most three months back.
class ChessComSource implements GameSource {
  ChessComSource(this._client);

  final http.Client _client;

  @override
  String get name => 'Chess.com';

  @override
  String get host => 'chess.com';

  static const _monthsToSearch = 3;

  @override
  Future<List<OnlineGame>> recentGames(String username, {int max = 20}) async {
    final user = checkUsername(username).toLowerCase();
    final archives = await _getJson(
      Uri.https('api.chess.com', '/pub/player/$user/games/archives'),
      username: user,
    );
    final months = [
      if (archives is Map && archives['archives'] is List)
        for (final link in (archives['archives'] as List).whereType<String>())
          if (Uri.tryParse(link) case final url?)
            // Only follow links to Chess.com's own API.
            if (url.scheme == 'https' && url.host == 'api.chess.com') url,
    ];

    final games = <OnlineGame>[];
    for (final url in months.reversed.take(_monthsToSearch)) {
      final data = await _getJson(url, username: user);
      final list = data is Map && data['games'] is List ? data['games'] as List : const [];
      final candidates = [
        for (final g in list)
          if (g is Map && g['rules'] == 'chess' && g['end_time'] is num) g,
      ]..sort((a, b) => (b['end_time'] as num).compareTo(a['end_time'] as num));
      for (final g in candidates) {
        if (_readGame(g, user) case final game?) {
          games.add(game);
          if (games.length == max) return games;
        }
      }
    }
    return games;
  }

  Future<Object?> _getJson(Uri url, {required String username}) async {
    final body = await _fetch(_client, url, site: name, username: username);
    try {
      // A busy player's month can be several megabytes; decode it off the UI thread.
      return body.length > 200000 ? await compute(jsonDecode, body) : jsonDecode(body);
    } on FormatException {
      throw const GameSourceException("Chess.com sent something the app couldn't read.");
    }
  }

  static OnlineGame? _readGame(Map game, String user) {
    final white = game['white'];
    final black = game['black'];
    if (white is! Map || black is! Map) return null;
    final Side mySide;
    if ((white['username'] as String?)?.toLowerCase() == user) {
      mySide = Side.white;
    } else if ((black['username'] as String?)?.toLowerCase() == user) {
      mySide = Side.black;
    } else {
      return null;
    }
    final pgn = game['pgn'];
    if (pgn is! String) return null;
    final PgnGameInfo read;
    try {
      read = readPgn(pgn).first;
    } on PgnImportException {
      return null;
    }

    final me = mySide == Side.white ? white : black;
    final them = mySide == Side.white ? black : white;
    return OnlineGame(
      moves: read.moves,
      startFen: read.startFen,
      mySide: mySide,
      opponent: them['username'] as String? ?? 'Anonymous',
      opponentRating: them['rating'] is num ? (them['rating'] as num).toInt() : null,
      outcome: me['result'] == 'win'
          ? GameOutcome.won
          : them['result'] == 'win'
          ? GameOutcome.lost
          : GameOutcome.drawn,
      speed: _capitalized(game['time_class'] as String? ?? ''),
      playedAt: DateTime.fromMillisecondsSinceEpoch((game['end_time'] as num).toInt() * 1000),
    );
  }
}
