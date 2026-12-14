import 'dart:convert';

import 'package:dartchess/dartchess.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the app remembers between launches: the game entered so far, the
/// move on screen, the side the user plays and which way up the board is.
class SavedGame {
  const SavedGame({
    required this.moves,
    required this.cursor,
    required this.mySide,
    required this.orientation,
    this.startFen,
  });

  /// The moves in UCI notation, from the starting position.
  final List<String> moves;

  /// The position the game starts from as FEN, if it was set up on the board
  /// editor. Null for the usual starting position, and in saves from before
  /// the board editor.
  final String? startFen;

  /// How many of [moves] are played on screen.
  final int cursor;
  final Side mySide;
  final Side orientation;

  Map<String, Object> toJson() => {
    'moves': moves,
    'cursor': cursor,
    'mySide': mySide.name,
    'orientation': orientation.name,
    'startFen': ?startFen,
  };

  /// Reads what [toJson] wrote. Returns null if [json] is not a saved game.
  static SavedGame? fromJson(Object? json) {
    if (json is! Map) return null;
    final moves = json['moves'];
    final cursor = json['cursor'];
    final mySide = _side(json['mySide']);
    final orientation = _side(json['orientation']);
    if (moves is! List ||
        cursor is! int ||
        mySide == null ||
        orientation == null) {
      return null;
    }
    final startFen = json['startFen'];
    return SavedGame(
      moves: moves.whereType<String>().toList(),
      cursor: cursor,
      mySide: mySide,
      orientation: orientation,
      startFen: startFen is String ? startFen : null,
    );
  }

  static Side? _side(Object? name) => switch (name) {
    'white' => Side.white,
    'black' => Side.black,
    _ => null,
  };
}

/// Keeps the current game in the app's private storage on the device, so it
/// survives the app being closed or restarted. Nothing leaves the device.
class GameStore {
  static const _key = 'game.v1';

  /// The saved game, or null if there is none or it cannot be read.
  Future<SavedGame?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      return raw == null ? null : SavedGame.fromJson(jsonDecode(raw));
    } catch (_) {
      return null; // A damaged save should never stop the app from opening.
    }
  }

  Future<void> save(SavedGame game) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(game.toJson()));
    } catch (_) {
      // Saving is a convenience; analysis keeps working without it.
    }
  }
}
