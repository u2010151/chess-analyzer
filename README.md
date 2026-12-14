# Chess Analyzer

A chess analyzer for iOS and Android. Enter the moves of a game for both
sides on an interactive board, or set up any position, and the app suggests
your next move and names the opening. Game Review labels every move of a game
from Best to Blunder, and games can be imported from PGN, Lichess or
Chess.com. All analysis runs on the device with Stockfish; the app goes online
only to fetch games from Lichess or Chess.com.

## Development

```bash
flutter pub get
flutter test
flutter build ios --simulator   # iOS Simulator build
```

The opening names in `assets/openings.tsv` are built from Lichess's list. To
update them, download `a.tsv` to `e.tsv` from
[lichess-org/chess-openings](https://github.com/lichess-org/chess-openings)
into an empty folder, then run:

```bash
dart run tool/build_openings.dart <that folder>
```

## Release checklist

- [x] Publish this source code at https://github.com/u2010151/chess-analyzer
      (required by the GPL; `sourceCodeUrl` in `lib/app_info.dart` links there).
- [ ] Replace the placeholder app icon in `assets/icon/` if you have a designed one,
      then run `dart run flutter_launcher_icons`.
- [ ] Test a release build on a real iPhone.

## Licence

Copyright (C) 2026 the Chess Analyzer authors.

This program is free software: you can redistribute it and/or modify it under
the terms of the GNU General Public License as published by the Free Software
Foundation, either version 3 of the License, or (at your option) any later
version. See [LICENSE](LICENSE).

## Credits

- [Stockfish](https://stockfishchess.org) 19 chess engine,
  Copyright (C) 2004-2026 The Stockfish developers, GPL-3.0.
- [chessground](https://github.com/lichess-org/flutter-chessground) and
  [dartchess](https://github.com/lichess-org/dartchess) from lichess.org, GPL-3.0.
- Merida piece set by Armando Hernández Marroquín.
- Opening names from
  [lichess-org/chess-openings](https://github.com/lichess-org/chess-openings),
  public domain (CC0).
