import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const _boardSettings = ChessboardSettings(
  colorScheme: ChessboardColorScheme.green,
  pieceAssets: PieceSet.meridaAssets,
);

/// What touching the board does.
enum _Tool {
  /// Drag pieces around, or off the board to remove them.
  move,

  /// Tap or swipe over squares to put the chosen piece on them.
  place,

  /// Tap or swipe over pieces to remove them.
  erase,
}

const _castlingSides = [
  (Side.white, CastlingSide.king),
  (Side.white, CastlingSide.queen),
  (Side.black, CastlingSide.king),
  (Side.black, CastlingSide.queen),
];

/// Where the rook stands while castling with it is still allowed.
Square _rookHome(Side side, CastlingSide castlingSide) => switch ((side, castlingSide)) {
  (Side.white, CastlingSide.king) => Square.h1,
  (Side.white, CastlingSide.queen) => Square.a1,
  (Side.black, CastlingSide.king) => Square.h8,
  (Side.black, CastlingSide.queen) => Square.a8,
};

String _sideName(Side side) => side == Side.white ? 'White' : 'Black';

/// "white knight".
String _pieceName(Piece piece) => '${_sideName(piece.color).toLowerCase()} ${piece.role.name}';

/// Sets up a position to analyse, such as one from a book, a puzzle or a game
/// played elsewhere: put pieces on the board, then choose who is to move and
/// whether castling is still allowed.
///
/// Pops with the position when the user wants to analyse it.
class EditorPage extends StatefulWidget {
  const EditorPage({
    super.key,
    required this.initial,
    this.orientation = Side.white,
    this.replacesGame = false,
  });

  /// The position to start from: the one on the main board.
  final Position initial;

  /// Which way up the board is at first.
  final Side orientation;

  /// Whether the game on the main board has moves, so the user is asked
  /// before it is replaced.
  final bool replacesGame;

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  late Pieces _pieces;
  late Side _turn;
  late Side _orientation = widget.orientation;

  /// Whether the user allows each castling. It counts only while the king
  /// and that rook are on their starting squares.
  final _castling = <(Side, CastlingSide), bool>{};

  /// Kept from the position the editor opened with, until anything changes.
  Square? _epSquare;

  /// The move number the game continues from.
  int _fullmoves = 1;

  _Tool _tool = _Tool.move;

  /// The piece [_Tool.place] puts down.
  Piece _piece = Piece.whitePawn;

  @override
  void initState() {
    super.initState();
    final pos = widget.initial;
    _load(
      board: pos.board,
      turn: pos.turn,
      castles: (side, cs) => pos.castles.rookOf(side, cs) == _rookHome(side, cs),
      epSquare: pos.epSquare,
      fullmoves: pos.fullmoves,
    );
    // The pieces below the board share the board's images.
    final assets = _boardSettings.pieceAssets;
    if (!ChessgroundImages.instance.isAllLoaded(assets)) {
      final dpr = WidgetsBinding.instance.platformDispatcher.implicitView?.devicePixelRatio;
      ChessgroundImages.instance.loadAll(assets, devicePixelRatio: dpr).then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  void _load({
    required Board board,
    required Side turn,
    required bool Function(Side, CastlingSide) castles,
    Square? epSquare,
    int fullmoves = 1,
  }) {
    _pieces = readFen(board.fen);
    _turn = turn;
    for (final (side, cs) in _castlingSides) {
      _castling[(side, cs)] = castles(side, cs);
    }
    _epSquare = epSquare;
    _fullmoves = fullmoves;
  }

  void _startingPosition() => setState(() {
    _load(board: Board.standard, turn: Side.white, castles: (_, _) => true);
  });

  void _clearBoard() => setState(() {
    _load(board: Board.empty, turn: _turn, castles: (_, _) => false);
  });

  /// Whether the king and the rook are where castling needs them.
  bool _canCastle(Side side, CastlingSide cs) =>
      _pieces[side == Side.white ? Square.e1 : Square.e8] == Piece(color: side, role: Role.king) &&
      _pieces[_rookHome(side, cs)] == Piece(color: side, role: Role.rook);

  String get _fen {
    final castling = StringBuffer();
    for (final (side, cs) in _castlingSides) {
      if (_castling[(side, cs)]! && _canCastle(side, cs)) {
        final letter = cs == CastlingSide.king ? 'k' : 'q';
        castling.write(side == Side.white ? letter.toUpperCase() : letter);
      }
    }
    return '${writeFen(_pieces)} ${_turn == Side.white ? 'w' : 'b'} '
        '${castling.isEmpty ? '-' : castling} ${_epSquare?.name ?? '-'} 0 $_fullmoves';
  }

  /// The position set up, or why it cannot be analysed.
  ({Position? position, String? problem}) _check() {
    if (_pieces.isEmpty) return (position: null, problem: 'Put some pieces on the board.');
    for (final side in Side.values) {
      final pieces = _pieces.values.where((p) => p.color == side).toList();
      final kings = pieces.where((p) => p.role == Role.king).length;
      final name = _sideName(side);
      final String? problem = switch (kings) {
        0 => 'Put a ${name.toLowerCase()} king on the board.',
        > 1 => '$name can only have one king.',
        _ when pieces.length > 16 => '$name has more than 16 pieces.',
        _ when pieces.where((p) => p.role == Role.pawn).length > 8 => '$name has more than 8 pawns.',
        _ => null,
      };
      if (problem != null) return (position: null, problem: problem);
    }
    try {
      return (position: Chess.fromSetup(Setup.parseFen(_fen)), problem: null);
    } on PositionSetupException catch (e) {
      final waiting = _sideName(_turn.opposite);
      return (
        position: null,
        problem: switch (e.cause) {
          IllegalSetupCause.oppositeCheck =>
            "$waiting's king is in check, so it must be $waiting to move.",
          IllegalSetupCause.pawnsOnBackrank => "Pawns can't stand on the first or last rank.",
          IllegalSetupCause.impossibleCheck =>
            "${_sideName(_turn)}'s king is in check in a way that can't happen in a game.",
          _ => "This position can't happen in a game.",
        },
      );
    }
  }

  void _edit(void Function(Pieces pieces) change) {
    final next = Map.of(_pieces);
    change(next);
    setState(() {
      _pieces = next;
      _epSquare = null;
    });
  }

  /// Puts [piece] on [square]. A side has one king, so a king moves there.
  void _put(Pieces pieces, Square square, Piece piece) {
    if (piece.role == Role.king) pieces.removeWhere((_, p) => p == piece);
    pieces[square] = piece;
  }

  void _onEditedSquare(Square square) {
    switch (_tool) {
      case _Tool.place when _pieces[square] != _piece:
        _edit((pieces) => _put(pieces, square, _piece));
      case _Tool.erase when _pieces.containsKey(square):
        _edit((pieces) => pieces.remove(square));
      default:
        break;
    }
  }

  void _onDroppedPiece(Square? origin, Square destination, Piece piece) {
    _edit((pieces) {
      if (origin != null) pieces.remove(origin);
      _put(pieces, destination, piece);
    });
  }

  Future<void> _enterFen() async {
    final setup = await showDialog<Setup>(context: context, builder: (_) => const _FenDialog());
    if (setup == null || !mounted) return;
    setState(() {
      _load(
        board: setup.board,
        turn: setup.turn,
        castles: (side, cs) => setup.castlingRights.has(_rookHome(side, cs)),
        epSquare: setup.epSquare,
        fullmoves: setup.fullmoves,
      );
    });
  }

  void _copyFen() {
    Clipboard.setData(ClipboardData(text: _fen));
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('FEN copied')));
  }

  Future<void> _analyse(Position position) async {
    if (widget.replacesGame) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Replace the current game?'),
          content: const Text('The moves on the board will be replaced by this position.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Replace'),
            ),
          ],
        ),
      );
      if (replace != true || !mounted) return;
    }
    Navigator.of(context).pop(position);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (:position, :problem) = _check();
    final castlings = [for (final (side, cs) in _castlingSides) if (_canCastle(side, cs)) (side, cs)];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Set up position'),
        actions: [
          IconButton(
            tooltip: 'Flip board',
            icon: const Icon(Icons.swap_vert),
            onPressed: () => setState(() => _orientation = _orientation.opposite),
          ),
          PopupMenuButton<String>(
            onSelected: (v) => switch (v) {
              'enter' => _enterFen(),
              'copy' => _copyFen(),
              _ => null,
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'enter', child: Text('Enter FEN')),
              PopupMenuItem(value: 'copy', child: Text('Copy FEN')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final boardSize = math.min(constraints.maxWidth, constraints.maxHeight * 0.47);
            return Column(
              children: [
                ChessboardEditor(
                  size: boardSize,
                  orientation: _orientation,
                  pieces: _pieces,
                  settings: _boardSettings,
                  pointerMode: _tool == _Tool.move ? EditorPointerMode.drag : EditorPointerMode.edit,
                  onEditedSquare: _onEditedSquare,
                  onDroppedPiece: _onDroppedPiece,
                  onDiscardedPiece: (square) => _edit((pieces) => pieces.remove(square)),
                ),
                // Outside the scrolling part, so dragging a piece from here
                // never scrolls the page.
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: _Palette(
                    width: math.min(boardSize, constraints.maxWidth - 16),
                    squareSize: boardSize / 8,
                    tool: _tool,
                    piece: _piece,
                    onTool: (tool) => setState(() => _tool = tool),
                    onPiece: (piece) => setState(() {
                      _tool = _Tool.place;
                      _piece = piece;
                    }),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    children: [
                      Text(
                        switch (_tool) {
                          _Tool.move => 'Drag pieces to move them, or off the board to remove them.',
                          _Tool.place => 'Tap squares to put a ${_pieceName(_piece)} on them.',
                          _Tool.erase => 'Tap pieces to remove them.',
                        },
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        children: [
                          TextButton.icon(
                            onPressed: _startingPosition,
                            icon: const Icon(Icons.restart_alt),
                            label: const Text('Starting position'),
                          ),
                          TextButton.icon(
                            onPressed: _clearBoard,
                            icon: const Icon(Icons.clear_all),
                            label: const Text('Clear board'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      SegmentedButton<Side>(
                        segments: const [
                          ButtonSegment(value: Side.white, label: Text('White to move')),
                          ButtonSegment(value: Side.black, label: Text('Black to move')),
                        ],
                        selected: {_turn},
                        showSelectedIcon: false,
                        onSelectionChanged: (sides) => setState(() {
                          _turn = sides.first;
                          _epSquare = null;
                        }),
                      ),
                      if (castlings.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('Castling allowed:', style: theme.textTheme.labelLarge),
                            for (final (side, cs) in castlings)
                              FilterChip(
                                label: Text(
                                  '${_sideName(side)} ${cs == CastlingSide.king ? 'O-O' : 'O-O-O'}',
                                ),
                                selected: _castling[(side, cs)]!,
                                onSelected: (allowed) =>
                                    setState(() => _castling[(side, cs)] = allowed),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                // Part of the page rather than a bar below it, so the message
                // coming and going never changes the board's size.
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (problem != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            problem,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: position == null ? null : () => _analyse(position),
                          child: const Text('Analyse'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The tools and the pieces to put on the board: tap one to choose it, or
/// drag a piece straight onto a square.
class _Palette extends StatelessWidget {
  const _Palette({
    required this.width,
    required this.squareSize,
    required this.tool,
    required this.piece,
    required this.onTool,
    required this.onPiece,
  });

  final double width;

  /// The size of a square on the board, for the piece being dragged.
  final double squareSize;
  final _Tool tool;
  final Piece piece;
  final ValueChanged<_Tool> onTool;
  final ValueChanged<Piece> onPiece;

  static const _roles = [Role.king, Role.queen, Role.rook, Role.bishop, Role.knight, Role.pawn];

  @override
  Widget build(BuildContext context) {
    final cell = math.min(56.0, width / 7);
    Widget row(_Tool rowTool, IconData icon, String label, Side side) => Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _Cell(
          size: cell,
          selected: tool == rowTool,
          label: label,
          onTap: () => onTool(rowTool),
          child: Icon(icon, size: cell * 0.55),
        ),
        for (final role in _roles)
          _pieceCell(Piece(color: side, role: role), cell),
      ],
    );
    return Column(
      children: [
        row(_Tool.move, Icons.open_with, 'Move pieces', Side.white),
        row(_Tool.erase, Icons.delete_outline, 'Remove pieces', Side.black),
      ],
    );
  }

  Widget _pieceCell(Piece p, double cell) {
    final image = PieceWidget(piece: p, size: cell - 8, pieceAssets: _boardSettings.pieceAssets);
    return Draggable<Piece>(
      data: p,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: PieceDragFeedback(
        piece: p,
        squareSize: squareSize,
        pieceAssets: _boardSettings.pieceAssets,
      ),
      child: _Cell(
        key: ValueKey('palette-${_pieceName(p).replaceAll(' ', '-')}'),
        size: cell,
        selected: tool == _Tool.place && piece == p,
        label: _pieceName(p),
        onTap: () => onPiece(p),
        child: image,
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    super.key,
    required this.size,
    required this.selected,
    required this.label,
    required this.onTap,
    required this.child,
  });

  final double size;
  final bool selected;
  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: label,
      button: true,
      selected: selected,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? colors.secondaryContainer : null,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: selected ? colors.primary : Colors.transparent, width: 2),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Asks for a FEN, the one-line text that describes a position.
class _FenDialog extends StatefulWidget {
  const _FenDialog();

  @override
  State<_FenDialog> createState() => _FenDialogState();
}

class _FenDialogState extends State<_FenDialog> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _load() {
    final fen = _text.text.trim();
    if (fen.isEmpty) {
      setState(() => _error = 'Type or paste a FEN first.');
      return;
    }
    try {
      Navigator.pop(context, Setup.parseFen(fen));
    } on FenException {
      setState(() => _error = "That isn't a FEN.");
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Enter FEN'),
      content: TextField(
        controller: _text,
        autofocus: true,
        autocorrect: false,
        enableSuggestions: false,
        minLines: 1,
        maxLines: 3,
        decoration: InputDecoration(
          hintText: 'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1',
          hintMaxLines: 3,
          errorText: _error,
        ),
        onSubmitted: (_) => _load(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _load, child: const Text('Load')),
      ],
    );
  }
}
