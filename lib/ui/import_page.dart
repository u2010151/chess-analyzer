import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../import/game_sources.dart';
import '../import/pgn_import.dart';
import '../import/remembered_names.dart';

/// What the import page hands back: the moves to load and the side the user
/// played.
class ImportResult {
  const ImportResult({required this.moves, required this.mySide, this.startFen});

  /// The moves in UCI notation, from the starting position.
  final List<String> moves;
  final Side mySide;

  /// The position the game starts from as FEN, if it was set up. Null for
  /// the usual starting position.
  final String? startFen;
}

typedef _OnImport = Future<void> Function(List<String> moves, Side mySide, String? startFen);

/// Brings in a game to review: pasted as PGN, or picked from the user's recent
/// games on Lichess or Chess.com.
class ImportPage extends StatefulWidget {
  const ImportPage({super.key, required this.mySide, required this.replacesGame, this.sources});

  /// The side the user plays now: the starting choice for a pasted game.
  final Side mySide;

  /// Whether there is a game on the board, so the user is asked before it is
  /// replaced.
  final bool replacesGame;

  /// Where games can be fetched from: Lichess and Chess.com, unless a test
  /// passes others.
  final List<GameSource>? sources;

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  http.Client? _client;
  late final List<GameSource> _sources;

  @override
  void initState() {
    super.initState();
    if (widget.sources case final sources?) {
      _sources = sources;
    } else {
      final client = _client = http.Client();
      _sources = [LichessSource(client), ChessComSource(client)];
    }
  }

  @override
  void dispose() {
    _client?.close();
    super.dispose();
  }

  Future<void> _import(List<String> moves, Side mySide, String? startFen) async {
    if (widget.replacesGame) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Replace the current game?'),
          content: const Text('The game on the board will be replaced by the one you import.'),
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
    Navigator.of(context).pop(ImportResult(moves: moves, mySide: mySide, startFen: startFen));
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 1 + _sources.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Import game'),
          bottom: TabBar(
            tabs: [
              const Tab(text: 'PGN'),
              for (final source in _sources) Tab(text: source.name),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: TabBarView(
            children: [
              _PgnTab(mySide: widget.mySide, sites: _sources, onImport: _import),
              for (final source in _sources) _SiteTab(source: source, onImport: _import),
            ],
          ),
        ),
      ),
    );
  }
}

class _PgnTab extends StatefulWidget {
  const _PgnTab({required this.mySide, required this.sites, required this.onImport});

  final Side mySide;
  final List<GameSource> sites;
  final _OnImport onImport;

  @override
  State<_PgnTab> createState() => _PgnTabState();
}

class _PgnTabState extends State<_PgnTab> with AutomaticKeepAliveClientMixin {
  final _text = TextEditingController();
  late Side _side = widget.mySide;
  String? _error;

  /// The usernames the user has looked up, to tell which side they played in
  /// a pasted game.
  final _myNames = <String>{};

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    for (final site in widget.sites) {
      RememberedNames.load(site.name).then((name) {
        if (name != null) _myNames.add(name.toLowerCase());
      });
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _onChanged() {
    final tags = RegExp(r'\[(White|Black)\s+"([^"]*)"\]').allMatches(_text.text);
    final white = tags.where((m) => m[1] == 'White').firstOrNull?[2];
    final black = tags.where((m) => m[1] == 'Black').firstOrNull?[2];
    setState(() {
      _error = null;
      _side = _sideOf(white: white, black: black) ?? _side;
    });
  }

  /// The side the user played, if one of the players has their username.
  Side? _sideOf({String? white, String? black}) {
    if (white != null && _myNames.contains(white.toLowerCase())) return Side.white;
    if (black != null && _myNames.contains(black.toLowerCase())) return Side.black;
    return null;
  }

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (text == null || !mounted) return;
    _text.text = text;
    _onChanged();
  }

  Future<void> _read() async {
    FocusScope.of(context).unfocus();
    final List<PgnGameInfo> games;
    try {
      games = readPgn(_text.text);
    } on PgnImportException catch (e) {
      setState(() => _error = e.message);
      return;
    }
    if (games.length == 1) {
      await widget.onImport(games.single.moves, _side, games.single.startFen);
      return;
    }
    final chosen = await showModalBottomSheet<PgnGameInfo>(
      context: context,
      showDragHandle: true,
      builder: (context) => _GameChoice(games: games),
    );
    if (chosen == null || !mounted) return;
    await widget.onImport(
      chosen.moves,
      _sideOf(white: chosen.white, black: chosen.black) ?? _side,
      chosen.startFen,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Paste a game in PGN, the format chess sites and apps use to share games.'),
        const SizedBox(height: 12),
        TextField(
          controller: _text,
          minLines: 5,
          maxLines: 10,
          keyboardType: TextInputType.multiline,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (_) => _onChanged(),
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            hintText: '1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 …',
            errorText: _error,
            errorMaxLines: 4,
          ),
        ),
        Row(
          children: [
            TextButton.icon(
              onPressed: _paste,
              icon: const Icon(Icons.content_paste),
              label: const Text('Paste'),
            ),
            if (_text.text.isNotEmpty)
              TextButton(
                onPressed: () {
                  _text.clear();
                  _onChanged();
                },
                child: const Text('Clear'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text('You played', style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        SegmentedButton<Side>(
          segments: const [
            ButtonSegment(value: Side.white, label: Text('White')),
            ButtonSegment(value: Side.black, label: Text('Black')),
          ],
          selected: {_side},
          showSelectedIcon: false,
          onSelectionChanged: (selected) => setState(() => _side = selected.single),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _read, child: const Text('Import')),
      ],
    );
  }
}

/// A sheet listing the games of a PGN that holds several; returns the one
/// tapped.
class _GameChoice extends StatelessWidget {
  const _GameChoice({required this.games});

  final List<PgnGameInfo> games;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'This PGN has ${games.length} games. Pick one:',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final game in games)
                  ListTile(
                    title: Text('${game.white ?? 'White'} – ${game.black ?? 'Black'}'),
                    subtitle: Text(
                      [
                        if (game.result case final result?) result.replaceAll('1/2', '½'),
                        ?game.date,
                        _movesText(game.moves.length),
                      ].join(' · '),
                    ),
                    onTap: () => Navigator.pop(context, game),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SiteTab extends StatefulWidget {
  const _SiteTab({required this.source, required this.onImport});

  final GameSource source;
  final _OnImport onImport;

  @override
  State<_SiteTab> createState() => _SiteTabState();
}

class _SiteTabState extends State<_SiteTab> with AutomaticKeepAliveClientMixin {
  final _name = TextEditingController();
  bool _loading = false;
  String? _error;
  List<OnlineGame>? _games;
  String _searched = '';

  /// Counts searches, so the answer to an earlier one is ignored.
  int _search = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    RememberedNames.load(widget.source.name).then((name) {
      if (name != null && mounted && _name.text.isEmpty) _name.text = name;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    FocusScope.of(context).unfocus();
    final search = ++_search;
    setState(() {
      _loading = true;
      _error = null;
      _games = null;
    });
    String? error;
    List<OnlineGame>? games;
    String name = '';
    try {
      name = checkUsername(_name.text);
      games = await widget.source.recentGames(name);
      RememberedNames.save(widget.source.name, name);
    } on GameSourceException catch (e) {
      error = e.message;
    } catch (e) {
      debugPrint('${widget.source.name}: $e');
      error = 'Something went wrong. Try again.';
    }
    if (!mounted || search != _search) return;
    setState(() {
      _loading = false;
      _error = error;
      _games = games;
      _searched = name;
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final source = widget.source;
    final games = _games;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Pick one of your recent finished games on ${source.name}.'),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _name,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _find(),
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  labelText: '${source.name} username',
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: _loading ? null : _find, child: const Text('Find games')),
          ],
        ),
        const SizedBox(height: 8),
        Text('Only the username is sent, to ${source.host}.', style: theme.textTheme.bodySmall),
        const SizedBox(height: 16),
        if (_loading)
          Column(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 12),
              Text('Getting games from ${source.name}…'),
            ],
          )
        else if (_error case final error?)
          Text(error, style: TextStyle(color: theme.colorScheme.error))
        else if (games != null && games.isEmpty)
          Text('No finished games of standard chess found for "$_searched".')
        else if (games != null)
          for (final game in games)
            _GameTile(
              game: game,
              onTap: () => widget.onImport(game.moves, game.mySide, game.startFen),
            ),
      ],
    );
  }
}

class _GameTile extends StatelessWidget {
  const _GameTile({required this.game, required this.onTap});

  final OnlineGame game;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rating = game.opponentRating == null ? '' : ' (${game.opponentRating})';
    final details = [
      game.speed,
      'as ${game.mySide == Side.white ? 'White' : 'Black'}',
      _dateText(game.playedAt, DateTime.now()),
      _movesText(game.moves.length),
    ].where((part) => part.isNotEmpty).join(' · ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: _OutcomeBadge(game.outcome),
      title: Text('vs ${game.opponent}$rating'),
      subtitle: Text(game.opening == null ? details : '$details\n${game.opening}'),
      isThreeLine: game.opening != null,
      onTap: onTap,
    );
  }
}

class _OutcomeBadge extends StatelessWidget {
  const _OutcomeBadge(this.outcome);

  final GameOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final (text, color) = switch (outcome) {
      GameOutcome.won => ('Won', const Color(0xFF2E7D32)),
      GameOutcome.lost => ('Lost', const Color(0xFFC62828)),
      GameOutcome.drawn => ('Draw', const Color(0xFF616161)),
    };
    return Container(
      width: 52,
      padding: const EdgeInsets.symmetric(vertical: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
      child: Text(
        text,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
      ),
    );
  }
}

String _movesText(int plies) {
  final moves = (plies + 1) ~/ 2;
  return moves == 1 ? '1 move' : '$moves moves';
}

const _monthNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
];

/// "Today", "Yesterday", "12 Dec", or "12 Dec 2025" for another year.
String _dateText(DateTime when, DateTime now) {
  final day = DateTime(when.year, when.month, when.day);
  final today = DateTime(now.year, now.month, now.day);
  final days = (today.difference(day).inHours / 24).round(); // days can be 23 or 25 hours
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  final text = '${when.day} ${_monthNames[when.month - 1]}';
  return when.year == now.year ? text : '$text ${when.year}';
}
