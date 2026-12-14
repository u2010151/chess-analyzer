import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../game/game_controller.dart';
import '../openings/opening_book.dart';
import '../review/game_review.dart';

/// The engine's better move on the board: the same green as the main
/// screen's suggestion.
const _betterMoveArrow = Color(0xCC15781B);

/// Background of each label's badge. The symbol on it is white.
Color labelColor(MoveLabel label) => switch (label) {
  MoveLabel.best => const Color(0xFF2E7D32),
  MoveLabel.excellent => const Color(0xFF558B2F),
  MoveLabel.good => const Color(0xFF00796B),
  MoveLabel.inaccuracy => const Color(0xFFB8860B),
  MoveLabel.mistake => const Color(0xFFE65100),
  MoveLabel.blunder => const Color(0xFFC62828),
};

/// Game Review: each side's accuracy, a graph of the winning chances, and every
/// move labelled, with the engine's better move where it had one.
///
/// Pops with a ply (a number of moves) when the user wants to explore that
/// position on the main board.
class ReviewPage extends StatefulWidget {
  const ReviewPage({
    super.key,
    required this.review,
    required this.mySide,
    required this.orientation,
    this.opening,
  });

  final GameReview review;

  /// The opening the game was played in, if it has a name.
  final Opening? opening;

  /// The side the user played. "Next mistake" goes through this side's moves.
  final Side mySide;

  final Side orientation;

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  late final ChessboardController board;
  int ply = 0;

  GameReview get review => widget.review;
  int get lastPly => review.moves.length;

  @override
  void initState() {
    super.initState();
    board = ChessboardController(game: _gameData());
    review.run();
    review.addListener(_onReview);
  }

  @override
  void dispose() {
    review.removeListener(_onReview);
    review.cancel();
    board.dispose();
    super.dispose();
  }

  void _onReview() => setState(() {});

  GameData _gameData() {
    final pos = review.positions[ply];
    return GameData(
      fen: pos.fen,
      lastMove: ply == 0 ? null : review.moves[ply - 1].move,
      playerSide: PlayerSide.none,
      sideToMove: pos.turn,
      kingSquareInCheck: pos.isCheck ? pos.board.kingOf(pos.turn) : null,
      validMoves: makeLegalMoves(pos),
    );
  }

  void _goTo(int target) {
    final next = target.clamp(0, lastPly);
    if (next == ply) return;
    setState(() => ply = next);
    board.updatePosition(_gameData());
  }

  /// The user's next inaccuracy, mistake or blunder after the move on screen.
  int? get _nextMistake {
    for (var p = ply + 1; p <= lastPly; p++) {
      final r = review.moveAt(p);
      if (r != null && r.side == widget.mySide && r.label.isError) return p;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final move = review.moveAt(ply);
    final nextMistake = _nextMistake;
    return Scaffold(
      appBar: AppBar(title: const Text('Game Review')),
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final boardSize = math.min(constraints.maxWidth, constraints.maxHeight * 0.55);
            return ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                // Always one item, so the board below keeps its place in the
                // list (and its state) when the progress bar goes away.
                _Status(review: review),
                _AccuracyRow(review: review, mySide: widget.mySide),
                _EvalGraph(review: review, ply: ply, onSelect: _goTo),
                Center(
                  key: const ValueKey('board'),
                  child: Chessboard(
                    size: boardSize,
                    controller: board,
                    orientation: widget.orientation,
                    settings: const ChessboardSettings(
                      colorScheme: ChessboardColorScheme.green,
                      pieceAssets: PieceSet.meridaAssets,
                    ),
                    shapes: {
                      if (move?.betterMove case final uci?)
                        if (Move.parse(uci) case NormalMove(:final from, :final to))
                          Arrow(color: _betterMoveArrow, orig: from, dest: to),
                    },
                    annotations: {
                      if (move != null)
                        _landing(review.positions[ply - 1], move.played.move): Annotation(
                          symbol: move.label.symbol,
                          color: labelColor(move.label),
                        ),
                    },
                  ),
                ),
                _MoveDetail(
                  review: review,
                  ply: ply,
                  mySide: widget.mySide,
                  opening: widget.opening,
                  onExplore: () => Navigator.of(context).pop(ply),
                ),
                _LabelTable(review: review, mySide: widget.mySide),
                _MoveText(review: review, ply: ply, onSelect: _goTo),
                const _HowItWorks(),
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Start',
                icon: const Icon(Icons.first_page),
                onPressed: ply > 0 ? () => _goTo(0) : null,
              ),
              IconButton(
                tooltip: 'Back',
                icon: const Icon(Icons.chevron_left),
                onPressed: ply > 0 ? () => _goTo(ply - 1) : null,
              ),
              IconButton(
                tooltip: 'Forward',
                icon: const Icon(Icons.chevron_right),
                onPressed: ply < lastPly ? () => _goTo(ply + 1) : null,
              ),
              IconButton(
                tooltip: 'End',
                icon: const Icon(Icons.last_page),
                onPressed: ply < lastPly ? () => _goTo(lastPly) : null,
              ),
              const Spacer(),
              FilledButton.tonal(
                onPressed: nextMistake == null ? null : () => _goTo(nextMistake),
                child: const Text('Next mistake'),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }
}

/// The square where the piece that made [move] ended up. Castling is stored
/// as the king taking its own rook, but the king lands on the g- or c-file.
Square _landing(Position before, Move move) {
  if (move case NormalMove(:final from, :final to)) {
    final piece = before.board.pieceAt(from);
    final target = before.board.pieceAt(to);
    if (piece?.role == Role.king && target?.role == Role.rook && target?.color == piece?.color) {
      return Square.fromCoords(to > from ? File.g : File.c, from.rank);
    }
  }
  return move.to;
}

/// How far the review has got, or why it stopped; nothing once it is done.
class _Status extends StatelessWidget {
  const _Status({required this.review});

  final GameReview review;

  @override
  Widget build(BuildContext context) {
    if (review.failed) return _Failed(onRetry: review.run);
    if (!review.isComplete) return _Progress(review: review);
    return const SizedBox.shrink();
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.review});

  final GameReview review;

  @override
  Widget build(BuildContext context) {
    final total = review.moves.length;
    final current = review.evaluated.clamp(1, math.max(1, total));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Reviewing move $current of $total…'),
          const SizedBox(height: 6),
          LinearProgressIndicator(value: review.evaluated / review.positions.length),
        ],
      ),
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      child: Row(
        children: [
          const Expanded(child: Text('Stockfish stopped before the review was finished.')),
          TextButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    );
  }
}

class _AccuracyRow extends StatelessWidget {
  const _AccuracyRow({required this.review, required this.mySide});

  final GameReview review;
  final Side mySide;

  @override
  Widget build(BuildContext context) {
    final accuracy = review.accuracy;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          for (final side in Side.values) ...[
            if (side == Side.black) const SizedBox(width: 12),
            Expanded(
              child: _AccuracyTile(
                side: side,
                isYou: side == mySide,
                done: review.isComplete,
                value: side == Side.white ? accuracy.white : accuracy.black,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AccuracyTile extends StatelessWidget {
  const _AccuracyTile({
    required this.side,
    required this.isYou,
    required this.done,
    required this.value,
  });

  final Side side;
  final bool isYou;
  final bool done;
  final double? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = side == Side.white ? 'White' : 'Black';
    final number = !done
        ? '…'
        : value == null
        ? '–'
        : '${value!.toStringAsFixed(1)}%';
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(isYou ? '$name · You' : name, style: theme.textTheme.labelMedium),
            Text(
              number,
              style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            Text('accuracy', style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// Inset of the graph's first and last points from its edges, so their dots
/// are not cut off.
const _graphInset = 4.0;

class _EvalGraph extends StatelessWidget {
  const _EvalGraph({required this.review, required this.ply, required this.onSelect});

  final GameReview review;
  final int ply;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final moves = review.moves.length;
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          void select(Offset at) {
            final share = (at.dx - _graphInset) / (width - 2 * _graphInset);
            onSelect((share * moves).round().clamp(0, moves));
          }

          return Semantics(
            label: 'Graph of the winning chances. Tap a point to go to that move.',
            child: GestureDetector(
              onTapDown: (d) => select(d.localPosition),
              onHorizontalDragStart: (d) => select(d.localPosition),
              onHorizontalDragUpdate: (d) => select(d.localPosition),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: CustomPaint(
                  size: Size(width, 72),
                  painter: _GraphPainter(
                    whiteWins: [for (var p = 0; p <= moves; p++) review.evalAt(p)?.whiteWin],
                    labels: [for (var p = 1; p <= moves; p++) review.moveAt(p)?.label],
                    ply: ply,
                    marker: colors.primary,
                    pending: colors.surfaceContainerHighest,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _GraphPainter extends CustomPainter {
  _GraphPainter({
    required this.whiteWins,
    required this.labels,
    required this.ply,
    required this.marker,
    required this.pending,
  });

  /// White's chances of winning in each position; null where the review has
  /// not got to yet.
  final List<double?> whiteWins;

  /// Each move's label; null where the review has not got to yet.
  final List<MoveLabel?> labels;

  final int ply;
  final Color marker;

  /// Background for the moves not reviewed yet.
  final Color pending;

  @override
  void paint(Canvas canvas, Size size) {
    final moves = whiteWins.length - 1;
    final span = size.width - 2 * _graphInset;
    double x(int p) => _graphInset + (moves == 0 ? 0 : p / moves * span);
    double y(double whiteWin) => size.height * (1 - whiteWin / 100);

    // Moves the review has not got to yet stay blank, so they cannot be
    // mistaken for Black winning.
    canvas.drawRect(Offset.zero & size, Paint()..color = pending);

    var last = -1;
    while (last < moves && whiteWins[last + 1] != null) {
      last++;
    }
    if (last >= 0) {
      final end = last == moves ? size.width : x(last);
      // Black's share on top, White's filled up from the bottom.
      canvas.drawRect(
        Rect.fromLTRB(0, 0, end, size.height),
        Paint()..color = const Color(0xFF404040),
      );
      final path = Path()
        ..moveTo(0, size.height)
        ..lineTo(0, y(whiteWins[0]!));
      for (var p = 0; p <= last; p++) {
        path.lineTo(x(p), y(whiteWins[p]!));
      }
      path
        ..lineTo(end, y(whiteWins[last]!))
        ..lineTo(end, size.height)
        ..close();
      canvas.drawPath(path, Paint()..color = const Color(0xFFF0F0F0));
    }

    // Even chances.
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      Paint()
        ..color = const Color(0x80808080)
        ..strokeWidth = 1,
    );

    // Inaccuracies, mistakes and blunders.
    for (var p = 1; p <= last; p++) {
      final label = labels[p - 1];
      if (label == null || !label.isError) continue;
      canvas.drawCircle(Offset(x(p), y(whiteWins[p]!)), 3.5, Paint()..color = labelColor(label));
    }

    // The move on screen.
    canvas.drawLine(
      Offset(x(ply), 0),
      Offset(x(ply), size.height),
      Paint()
        ..color = marker
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_GraphPainter oldDelegate) => true;
}

class _LabelBadge extends StatelessWidget {
  const _LabelBadge({required this.label, this.withTitle = false});

  final MoveLabel label;
  final bool withTitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: labelColor(label), borderRadius: BorderRadius.circular(10)),
      child: Text(
        withTitle ? '${label.symbol} ${label.title}' : label.symbol,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
      ),
    );
  }
}

class _MoveDetail extends StatelessWidget {
  const _MoveDetail({
    required this.review,
    required this.ply,
    required this.mySide,
    required this.onExplore,
    this.opening,
  });

  final GameReview review;
  final int ply;
  final Side mySide;
  final VoidCallback onExplore;
  final Opening? opening;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final List<Widget> children;
    if (ply == 0) {
      children = [
        if (opening case final opening?) ...[
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${opening.eco} ',
                  style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.bold),
                ),
                TextSpan(text: opening.name),
              ],
            ),
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
        ],
        Text(_summary()),
      ];
    } else {
      final before = review.positions[ply - 1];
      final played = review.moves[ply - 1];
      final r = review.moveAt(ply);
      final number = '${before.fullmoves}${before.turn == Side.white ? '.' : '…'}';
      children = [
        Row(
          children: [
            Text(
              '$number ${played.san}',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(width: 8),
            if (r != null) _LabelBadge(label: r.label, withTitle: true),
            const Spacer(),
            Text(before.turn == mySide ? 'You' : 'Opponent', style: theme.textTheme.labelMedium),
          ],
        ),
        const SizedBox(height: 4),
        if (r == null)
          const Text('Stockfish has not reached this move yet.')
        else ...[
          Text(_verdict(r, before)),
          const SizedBox(height: 2),
          Text(
            "${r.side == Side.white ? 'White' : 'Black'}'s winning chances: "
            '${r.winBefore.round()}% → ${r.winAfter.round()}% '
            '(${r.before.text} → ${r.after.text})',
            style: small,
          ),
          if (r.betterMove != null)
            Text(
              'Engine line: ${formatLine(before, pvToSan(before, r.before.pv, max: 6))}',
              style: small,
            ),
        ],
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(onPressed: onExplore, child: const Text('Explore on board')),
        ),
      ];
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }

  String _summary() {
    if (!review.isComplete) {
      return 'Stockfish is checking every move. You can already look at the '
          'ones it has finished.';
    }
    final mine = review.countsFor(mySide);
    final errors = mine.entries.where((e) => e.key.isError).fold(0, (n, e) => n + e.value);
    return errors == 0
        ? 'No inaccuracies, mistakes or blunders by you. Well played!'
        : 'Tap Next mistake to go to your first inaccuracy, mistake or blunder.';
  }

  String _verdict(MoveReview r, Position before) {
    final uci = r.betterMove;
    final better = uci == null ? null : pvToSan(before, [uci], max: 1).firstOrNull;
    if (r.label == MoveLabel.best) return "The engine's top choice.";
    if (better == null) return 'There was a better move.';
    return switch (r.label) {
      MoveLabel.excellent => "Almost as good as $better, the engine's choice.",
      MoveLabel.good => 'Good, but $better was better.',
      _ => 'Better was $better.',
    };
  }
}

class _LabelTable extends StatelessWidget {
  const _LabelTable({required this.review, required this.mySide});

  final GameReview review;
  final Side mySide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final counts = {for (final side in Side.values) side: review.countsFor(side)};
    String header(Side side) =>
        '${side == Side.white ? 'White' : 'Black'}${side == mySide ? ' (you)' : ''}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Table(
        columnWidths: const {
          0: FlexColumnWidth(),
          1: FixedColumnWidth(96),
          2: FixedColumnWidth(96),
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            children: [
              const SizedBox(),
              for (final side in Side.values)
                Text(header(side), textAlign: TextAlign.center, style: theme.textTheme.labelLarge),
            ],
          ),
          for (final label in MoveLabel.values)
            TableRow(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 32,
                        child: Center(child: _LabelBadge(label: label)),
                      ),
                      const SizedBox(width: 8),
                      Text(label.title),
                    ],
                  ),
                ),
                for (final side in Side.values)
                  Text('${counts[side]![label]}', textAlign: TextAlign.center),
              ],
            ),
        ],
      ),
    );
  }
}

/// The whole game as text, each move tappable, with ?!, ? and ?? marked.
class _MoveText extends StatelessWidget {
  const _MoveText({required this.review, required this.ply, required this.onSelect});

  final GameReview review;
  final int ply;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
      child: Wrap(
        spacing: 2,
        runSpacing: 2,
        children: [
          for (var p = 1; p <= review.moves.length; p++)
            InkWell(
              onTap: () => onSelect(p),
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: p == ply
                    ? BoxDecoration(
                        color: theme.colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(6),
                      )
                    : null,
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: _number(p) + review.moves[p - 1].san),
                      if (review.moveAt(p)?.label case final label? when label.isError)
                        TextSpan(
                          text: label.symbol,
                          style: TextStyle(color: labelColor(label), fontWeight: FontWeight.bold),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// "12. " before White's moves, and "12… " before the first move when a
  /// set-up position has Black to move.
  String _number(int p) {
    final before = review.positions[p - 1];
    if (before.turn == Side.white) return '${before.fullmoves}. ';
    return p == 1 ? '${before.fullmoves}… ' : '';
  }
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Text(
        'How it works: Stockfish looks at every position of the game. A move that '
        "lowers the player's winning chances by 5% or more is an inaccuracy, by "
        "10% a mistake and by 15% a blunder. The engine's own choice is Best. "
        'Accuracy is worked out the way Lichess does it.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}
