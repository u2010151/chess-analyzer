# App Store listing: Chess Analyzer 1.0

Text to paste into App Store Connect. Each field is in its own box so it can be
copied as-is.

Links used below:

- Source code: https://github.com/u2010151/chess-analyzer (also set in `lib/app_info.dart`)
- Support: https://github.com/u2010151/chess-analyzer/issues
- Privacy policy: https://github.com/u2010151/chess-analyzer/blob/main/docs/privacy-policy.md

Keep the App Store text about iPhone only. Apple rejects listings that mention
other platforms such as Android.

## App Information

### Name (max 30 characters)

```text
Chess Analyzer
```

App names must be unique on the App Store, and "Chess Analyzer" may be taken.
Alternatives that fit: `Chess Analyzer: Next Move`, `Next Move: Chess Analyzer`,
`Best Move: Chess Analyzer`.

### Subtitle (max 30 characters)

```text
Find your best next move
```

### Category

- Primary: **Games**, with subcategories **Board** and **Strategy**, where people
  look for chess apps
- Secondary: **Education**

### Content rights

Choose **Yes**, the app contains third-party content, and **Yes**, you have the
rights to use it. The app includes open-source software and artwork (Stockfish,
chessground, dartchess and the Merida piece set) used under their GPL licences,
and Lichess's list of opening names, which is in the public domain (CC0).

### Age rating

Answer **No** or **None** to every question. The app has no violence, mature
themes, gambling, contests, user-generated content, messaging, advertising or
web access. Expected rating: **4+**.

## Version 1.0

### Promotional text (max 170 characters)

```text
Get Stockfish's suggested next move for any game, then review it: every move labelled from Best to Blunder, with each side's accuracy. No account, works offline.
```

### Description (max 4,000 characters)

```text
Chess Analyzer suggests what to play next, and reviews your games move by move.

Enter your move and your opponent's reply on the board, and the app analyzes the new position and recommends your next move. You control both sides, so you can follow a game you're replaying, look back over a game you've played, or explore how a position might develop.

HOW IT WORKS
• Choose whether you play White or Black.
• Move the pieces for both sides by tapping or dragging.
• On your turn, a green arrow shows the recommended move, with a one-tap "Play it" button.
• See the top three candidate lines, each with its evaluation.
• The evaluation bar shows who stands better at a glance.

GAME REVIEW
• Review the whole game in one tap: Stockfish checks every move.
• Each move is labelled Best, Excellent, Good, Inaccuracy, Mistake or Blunder.
• See each side's accuracy and a graph of how the game swung.
• Jump straight to your mistakes and see the better move, with the engine's line.

IMPORT YOUR GAMES
• Paste a game in PGN, the format chess sites and apps use to share games.
• Or enter your Lichess or Chess.com username and pick one of your recent finished games.
• The imported game opens straight in Game Review.

SET UP ANY POSITION
• Put pieces on the board to analyse a position from a book, a puzzle or a game played elsewhere.
• Choose who is to move and whether castling is still allowed, or enter a FEN.

EXPLORE AND REVIEW
• Step back and forward through the moves of the game.
• See the name of the opening you're in, from more than 3,800 named openings.
• Go back to any move and try something different. The app analyzes the new line straight away.
• Tap a candidate line to play its first move.
• Flip the board whenever you like.
• Close the app and pick up the game where you left off.

POWERED BY STOCKFISH
The analysis comes from Stockfish 19, one of the strongest chess engines in the world, running directly on your iPhone.

PRIVATE AND OFFLINE
• Analysis and Game Review work without an internet connection. Only importing from Lichess or Chess.com goes online.
• No account, no sign-up, no ads, no tracking.
• Your games stay on your device.

OPEN SOURCE
Chess Analyzer is open-source software released under the GNU General Public License v3. Source code: https://github.com/u2010151/chess-analyzer

FAIR PLAY
Chess Analyzer is for studying and reviewing games. Using it during a game you are playing breaks the fair-play rules of chess sites, clubs and tournaments. Only finished games can be fetched from Lichess and Chess.com.

Chess Analyzer is not affiliated with Lichess or Chess.com.
```

### Keywords (max 100 characters)

```text
best,move,next,engine,analysis,analyse,evaluation,position,board,opening,review,study,offline,pgn
```

Words in the app name ("chess", "analyzer") are already searchable, so they
are not repeated. "Stockfish", "Lichess" and "Chess.com" are left out on
purpose: Apple rejects keywords that use other products' names. The
description may still say what powers the app and where games can be imported
from.

### Support URL

```text
https://github.com/u2010151/chess-analyzer/issues
```

### Copyright

```text
2026 Mudassar
```

### App Review Information

Sign-in required: **No**.

Notes:

```text
No account or sign-in is needed. On first launch the board opens at the starting position with White to move, and a green arrow shows the suggested move. Tap a white piece and then a destination square to move it, then do the same with a black piece to enter the opponent's reply; a new suggestion appears for White. Use the ⋯ menu to switch to "I play Black", start a new game, set up any position, or open About & licences. After a few moves, tap the chart icon at the top (Review game): Stockfish checks every move, labels it from Best to Blunder and shows each side's accuracy. All analysis runs on the device with the open-source Stockfish engine (GPL-3.0). The app remembers the current game when it is closed. The only feature that uses the internet is Import game (⋯ menu): paste any PGN, or open the Lichess tab and enter a public username such as thibault, or the Chess.com tab with MagnusCarlsen, then tap a game. It opens straight in Game Review. Only finished games are listed.
```

## App Privacy

- Privacy policy URL: https://github.com/u2010151/chess-analyzer/blob/main/docs/privacy-policy.md
- "Do you or your third-party partners collect data from this app?": **No**.
  The App Store will show **Data Not Collected**. Import game sends a username
  straight to Lichess or Chess.com, only when the user asks, to fetch that
  player's public games. The developer never receives it, and neither site has
  code in the app, so by Apple's definitions nothing is collected. Recheck this
  answer if the app ever sends data to a server of its own.
- Google Play's Data safety form counts data the app sends off the device even
  to another company's service, unless an exemption applies. The username is
  sent only at the user's request, to fetch public games; check Google's
  current Data safety help on user-initiated transfers before answering. If you
  declare it: Personal info → User IDs, collected but not shared, optional,
  for App functionality.
- Tracking: **No**.

## Also needed in App Store Connect

- **Screenshots** for the 6.9-inch iPhone display (1320 × 2868 pixels): at
  least 1 and up to 10. Four are ready in `docs/screenshots/app-store/`
  (taken on the iPhone 17 Pro Max simulator, no transparency), in upload order:
  1. `01-best-move.png`: Italian Game, Stockfish suggests c3
  2. `02-finds-mate.png`: Stockfish spots Qxf7# (mate in 1)
  3. `03-play-black.png`: playing Black in the Sicilian, board flipped
  4. `04-dark-mode.png`: Queen's Gambit in dark mode
- **Export compliance** is already answered in the app (`ITSAppUsesNonExemptEncryption = NO`),
  so App Store Connect won't ask.
