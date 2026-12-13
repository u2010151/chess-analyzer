import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'app_info.dart';
import 'game/game_store.dart';
import 'ui/analyzer_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The Stockfish package ships the GPL text but not Stockfish's own notice,
  // so add it to the in-app licence list.
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(
      ['Stockfish'],
      'Stockfish, a UCI chess playing engine derived from Glaurung 2.1\n'
      'Copyright (C) 2004-2026 The Stockfish developers (see AUTHORS file)\n\n'
      'Stockfish is free software: you can redistribute it and/or modify it under '
      'the terms of the GNU General Public License as published by the Free '
      'Software Foundation, either version 3 of the License, or (at your option) '
      'any later version.\n\nhttps://stockfishchess.org',
    );
  });
  // Continue the game from last time before the first frame, so the board
  // never flashes the starting position.
  final store = GameStore();
  final saved = await store.load();
  runApp(ChessAnalyzerApp(store: store, saved: saved));
}

class ChessAnalyzerApp extends StatelessWidget {
  const ChessAnalyzerApp({super.key, this.store, this.saved});

  final GameStore? store;
  final SavedGame? saved;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF15781B)),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF15781B),
          brightness: Brightness.dark,
        ),
      ),
      home: AnalyzerPage(store: store, saved: saved),
    );
  }
}
