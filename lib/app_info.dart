/// App-wide facts shown on the About screen.
library;

const appName = 'Chess Analyzer';

/// Public link to this app's source code.
///
/// Required before release: the app includes GPL-3.0 code (Stockfish,
/// chessground, dartchess), so its own source must be published and linked
/// from inside the app. Set this to the public repository URL.
const sourceCodeUrl = 'https://github.com/u2010151/chess-analyzer';

/// How the app names itself to Lichess and Chess.com when fetching games.
/// Both sites require apps to identify themselves and may refuse requests
/// that don't.
const httpUserAgent = 'ChessAnalyzer/1.0';
