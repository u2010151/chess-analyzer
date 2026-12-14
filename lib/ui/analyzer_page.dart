import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/engine_service.dart';
import '../engine/uci.dart';
import '../game/game_controller.dart';
import '../game/game_store.dart';
import '../openings/opening_book.dart';
import '../review/game_review.dart';
import 'about_page.dart';
import 'editor_page.dart';
import 'import_page.dart';
import 'review_page.dart';

const _suggestionArrow = Color(0xCC15781B);

class AnalyzerPage extends StatefulWidget {
  const AnalyzerPage({super.key, this.store, this.saved, this.onReady});

  /// Where the game is saved after every change. Null means it is not saved.
  final GameStore? store;

  /// The game to continue, as saved the last time the app ran.
  final SavedGame? saved;

  /// Called once, when the engine has started (or failed to), so the launch
  /// screen can step aside.
  final VoidCallback? onReady;

  @override
  State<AnalyzerPage> createState() => _AnalyzerPageState();
}

class _AnalyzerPageState extends State<AnalyzerPage> {
  final game = GameController();
  final engine = EngineService();
  late final ChessboardController board;
  Side orientation = Side.white;

  /// The last Game Review, kept while the game stays the same so it opens
  /// again at once.
  GameReview? _review;

  /// Opening names, once loaded.
  OpeningBook? _openings;

  /// The opening of the game up to the move on screen.
  Opening? _opening;

  @override
  void initState() {
    super.initState();
    if (widget.saved case final saved?) {
      game.restore(saved.moves, cursor: saved.cursor, startFen: saved.startFen);
      game.mySide = saved.mySide;
      orientation = saved.orientation;
    }
    board = ChessboardController(game: _gameData());
    game.addListener(_onGameChanged);
    engine.status.addListener(_onEngineStatus);
    engine.start();
    _analyzeCurrent();
    _loadOpenings();
  }

  Future<void> _loadOpenings() async {
    try {
      final text = await rootBundle.loadString(openingsAsset, cache: false);
      final openings = OpeningBook.parse(text);
      if (!mounted) return;
      setState(() {
        _openings = openings;
        _opening = openings.of(game.positions, game.cursor);
      });
    } catch (e) {
      // The app works without opening names.
      debugPrint('Opening names could not be loaded: $e');
    }
  }

  @override
  void dispose() {
    game.removeListener(_onGameChanged);
    engine.status.removeListener(_onEngineStatus);
    _review?.dispose();
    game.dispose();
    board.dispose();
    engine.dispose();
    super.dispose();
  }

  GameData _gameData() {
    final pos = game.position;
    return GameData(
      fen: pos.fen,
      lastMove: game.lastMove,
      playerSide: pos.isGameOver ? PlayerSide.none : PlayerSide.both,
      sideToMove: pos.turn,
      kingSquareInCheck: pos.isCheck ? pos.board.kingOf(pos.turn) : null,
      validMoves: makeLegalMoves(pos),
    );
  }

  void _onEngineStatus() {
    if (engine.status.value == EngineStatus.starting) return;
    engine.status.removeListener(_onEngineStatus);
    widget.onReady?.call();
  }

  void _onGameChanged() {
    _opening = _openings?.of(game.positions, game.cursor);
    board.updatePosition(_gameData(), resetPremove: true);
    _analyzeCurrent();
    setState(() {});
    _save();
  }

  void _save() {
    widget.store?.save(SavedGame(
      moves: game.movesUci,
      cursor: game.cursor,
      mySide: game.mySide,
      orientation: orientation,
      startFen: game.startFen,
    ));
  }

  void _analyzeCurrent() {
    final pos = game.position;
    engine.analyze(pos.isGameOver ? null : pos.fen);
  }

  void _newGame() {
    game.reset();
  }

  Future<void> _openReview() async {
    final previous = _review;
    final GameReview review;
    if (previous != null && previous.isFor(game.start, game.movesUci)) {
      review = previous;
    } else {
      previous?.dispose();
      review = _review = GameReview(
        positions: game.positions,
        moves: game.moves,
        evaluate: (fen) => engine.evaluate(
          fen,
          depth: reviewDepth,
          maxTime: reviewMoveTime,
          threads: burstThreads,
        ),
      );
    }
    final ply = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => ReviewPage(
          review: review,
          mySide: game.mySide,
          orientation: orientation,
          opening: _openings?.of(review.positions),
        ),
      ),
    );
    if (!mounted) return;
    // The review paused live analysis.
    if (ply != null && ply != game.cursor) {
      game.goTo(ply); // analyses the new position
    } else {
      _analyzeCurrent();
    }
  }

  /// Brings in a game from PGN, Lichess or Chess.com and opens it in Game
  /// Review.
  Future<void> _importGame() async {
    final imported = await Navigator.of(context).push<ImportResult>(
      MaterialPageRoute(
        builder: (_) => ImportPage(mySide: game.mySide, replacesGame: game.moves.isNotEmpty),
      ),
    );
    if (imported == null || !mounted) return;
    orientation = imported.mySide;
    game.mySide = imported.mySide;
    // Shows the final position, analyses it and saves the game.
    game.restore(imported.moves, cursor: imported.moves.length, startFen: imported.startFen);
    await _openReview();
  }

  /// Opens the board editor on the position on screen, and starts a new game
  /// from the position set up there.
  Future<void> _setUpPosition() async {
    final position = await Navigator.of(context).push<Position>(
      MaterialPageRoute(
        builder: (_) => EditorPage(
          initial: game.position,
          orientation: orientation,
          replacesGame: game.moves.isNotEmpty,
        ),
      ),
    );
    if (position == null || !mounted) return;
    // The app suggests moves for the side to move, with the board turned
    // towards it.
    orientation = position.turn;
    game.mySide = position.turn;
    game.setUp(position); // shows, analyses and saves it
  }

  void _chooseSide(Side side) {
    setState(() => orientation = side);
    game.setMySide(side);
    _save(); // also when only the board direction changed
  }

  void _flipBoard() {
    setState(() => orientation = orientation.opposite);
    _save();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chess Analyzer'),
        actions: [
          IconButton(
            tooltip: 'Review game',
            icon: const Icon(Icons.query_stats),
            onPressed: game.moves.isEmpty ? null : _openReview,
          ),
          IconButton(
            tooltip: 'Flip board',
            icon: const Icon(Icons.swap_vert),
            onPressed: _flipBoard,
          ),
          PopupMenuButton<String>(
            onSelected: (v) => switch (v) {
              'review' => _openReview(),
              'new' => _newGame(),
              'import' => _importGame(),
              'setup' => _setUpPosition(),
              'white' => _chooseSide(Side.white),
              'black' => _chooseSide(Side.black),
              'about' => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const AboutPage()),
                ),
              _ => null,
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'review',
                enabled: game.moves.isNotEmpty,
                child: const Text('Review game'),
              ),
              const PopupMenuItem(value: 'new', child: Text('New game')),
              const PopupMenuItem(value: 'import', child: Text('Import game')),
              const PopupMenuItem(value: 'setup', child: Text('Set up position')),
              const PopupMenuDivider(),
              CheckedPopupMenuItem(
                value: 'white',
                checked: game.mySide == Side.white,
                child: const Text('I play White'),
              ),
              CheckedPopupMenuItem(
                value: 'black',
                checked: game.mySide == Side.black,
                child: const Text('I play Black'),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(value: 'about', child: Text('About & licences')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final boardSize = math.min(constraints.maxWidth, constraints.maxHeight * 0.58);
            return ValueListenableBuilder<Analysis?>(
              valueListenable: engine.analysis,
              builder: (context, analysis, _) {
                final pos = game.position;
                final current = analysis != null && analysis.fen == pos.fen ? analysis : null;
                final best = current?.lines.firstOrNull;
                final showArrow = best != null && game.isMyTurn && !pos.isGameOver;
                final bestMove = showArrow ? Move.parse(best.pv.first) : null;
                return Column(
                  children: [
                    _EvalBar(line: best, turn: pos.turn, width: boardSize),
                    Chessboard(
                      size: boardSize,
                      controller: board,
                      orientation: orientation,
                      settings: const ChessboardSettings(
                        colorScheme: ChessboardColorScheme.green,
                        pieceAssets: PieceSet.meridaAssets,
                      ),
                      onMove: (move, {viaDragAndDrop}) => game.play(move),
                      shapes: {
                        if (bestMove case NormalMove(:final from, :final to))
                          Arrow(color: _suggestionArrow, orig: from, dest: to),
                      },
                    ),
                    Expanded(
                      child: _AnalysisPanel(
                        game: game,
                        analysis: current,
                        engineStatus: engine.status,
                        onReview: _openReview,
                      ),
                    ),
                    if (_opening case final opening?) _OpeningName(opening: opening),
                    _MoveList(game: game, onImport: _importGame),
                    _NavBar(game: game),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// Score of [line] from White's point of view, as text and as a 0..1 share.
({String text, double white}) _whiteEval(EngineLine line, Side turn) {
  final sign = turn == Side.white ? 1 : -1;
  if (line.mate != null) {
    final m = line.mate! * sign;
    return (text: m > 0 ? '#$m' : '-#${-m}', white: m > 0 ? 1.0 : 0.0);
  }
  final cp = line.cp! * sign;
  final white = 1 / (1 + math.exp(-0.004 * cp));
  final pawns = cp / 100;
  return (text: '${pawns > 0 ? '+' : ''}${pawns.toStringAsFixed(2)}', white: white);
}

class _EvalBar extends StatelessWidget {
  const _EvalBar({required this.line, required this.turn, required this.width});

  final EngineLine? line;
  final Side turn;
  final double width;

  @override
  Widget build(BuildContext context) {
    final eval = line == null ? null : _whiteEval(line!, turn);
    final share = eval?.white ?? 0.5;
    return SizedBox(
      width: width,
      height: 20,
      child: Stack(
        children: [
          Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: width * share,
                color: const Color(0xFFF0F0F0),
              ),
              Expanded(child: Container(color: const Color(0xFF404040))),
            ],
          ),
          if (eval != null)
            Positioned.fill(
              child: Align(
                alignment: share >= 0.5 ? Alignment.centerLeft : Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    eval.text,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: share >= 0.5 ? Colors.black87 : Colors.white,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AnalysisPanel extends StatelessWidget {
  const _AnalysisPanel({
    required this.game,
    required this.analysis,
    required this.engineStatus,
    required this.onReview,
  });

  final GameController game;
  final Analysis? analysis;
  final ValueNotifier<EngineStatus> engineStatus;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pos = game.position;

    if (pos.isGameOver) {
      final text = pos.isCheckmate
          ? 'Checkmate. ${pos.turn == Side.white ? 'Black' : 'White'} wins.'
          : pos.isStalemate
              ? 'Stalemate. The game is a draw.'
              : 'Draw by insufficient material.';
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onReview,
              icon: const Icon(Icons.query_stats),
              label: const Text('Review game'),
            ),
          ],
        ),
      );
    }

    return ValueListenableBuilder<EngineStatus>(
      valueListenable: engineStatus,
      builder: (context, status, _) {
        if (status == EngineStatus.error) {
          return const Center(child: Text('The chess engine could not start.'));
        }
        final lines = analysis?.lines ?? const [];
        final best = lines.firstOrNull;
        final bestSan = best == null ? null : pvToSan(pos, best.pv, max: 1).firstOrNull;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          children: [
            if (game.isMyTurn) ...[
              Text('Your move', style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      bestSan == null ? 'Thinking…' : 'Best: $bestSan',
                      style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (best != null)
                    FilledButton.tonal(
                      onPressed: () => game.playUci(best.pv.first),
                      child: const Text('Play it'),
                    ),
                ],
              ),
            ] else ...[
              Text("Opponent's move", style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              Text(
                "Play your opponent's reply on the board.",
                style: theme.textTheme.titleMedium,
              ),
            ],
            const SizedBox(height: 8),
            Text(
              analysis == null || lines.isEmpty
                  ? 'Analysing…'
                  : 'Depth ${analysis!.depth}${analysis!.finished ? '' : ' · analysing…'}',
              style: theme.textTheme.bodySmall,
            ),
            const Divider(),
            for (final line in lines)
              _LineTile(
                line: line,
                pos: pos,
                onTap: () => game.playUci(line.pv.first),
              ),
          ],
        );
      },
    );
  }
}

class _LineTile extends StatelessWidget {
  const _LineTile({required this.line, required this.pos, required this.onTap});

  final EngineLine line;
  final Position pos;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final eval = _whiteEval(line, pos.turn);
    final sans = pvToSan(pos, line.pv, max: 8);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 56,
              child: Text(eval.text, style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            Expanded(child: Text(formatLine(pos, sans), maxLines: 2, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
    );
  }
}

/// The name of the opening the game is in, such as "C50 Italian Game".
class _OpeningName extends StatelessWidget {
  const _OpeningName({required this.opening});

  final Opening opening;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Row(
        children: [
          Text(
            opening.eco,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              opening.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _MoveList extends StatefulWidget {
  const _MoveList({required this.game, required this.onImport});

  final GameController game;

  /// Opens Import game; offered while the board is empty.
  final VoidCallback onImport;

  @override
  State<_MoveList> createState() => _MoveListState();
}

class _MoveListState extends State<_MoveList> {
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(covariant _MoveList oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients && widget.game.cursor == widget.game.moves.length) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final moves = game.moves;
    final positions = game.positions;
    final theme = Theme.of(context);
    if (moves.isEmpty) {
      return SizedBox(
        height: 40,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('Make the first move, or'),
            TextButton(onPressed: widget.onImport, child: const Text('Import a game')),
          ],
        ),
      );
    }
    return SizedBox(
      height: 40,
      child: ListView.builder(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        itemCount: moves.length,
        itemBuilder: (context, i) {
          final ply = i + 1;
          final selected = ply == game.cursor;
          // Numbered before White's moves, and before the first move when a
          // set-up position has Black to move.
          final before = positions[i];
          final label = before.turn == Side.white
              ? '${before.fullmoves}. ${moves[i].san}'
              : i == 0
              ? '${before.fullmoves}… ${moves[i].san}'
              : moves[i].san;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            child: ChoiceChip(
              label: Text(label),
              selected: selected,
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              labelStyle: theme.textTheme.bodyMedium,
              onSelected: (_) => game.goTo(ply),
            ),
          );
        },
      ),
    );
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar({required this.game});

  final GameController game;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        IconButton(
          tooltip: 'Start',
          icon: const Icon(Icons.first_page),
          onPressed: game.canGoBack ? () => game.goTo(0) : null,
        ),
        IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.chevron_left),
          onPressed: game.canGoBack ? game.back : null,
        ),
        IconButton(
          tooltip: 'Forward',
          icon: const Icon(Icons.chevron_right),
          onPressed: game.canGoForward ? game.forward : null,
        ),
        IconButton(
          tooltip: 'Latest',
          icon: const Icon(Icons.last_page),
          onPressed: game.canGoForward ? () => game.goTo(game.moves.length) : null,
        ),
      ],
    );
  }
}
