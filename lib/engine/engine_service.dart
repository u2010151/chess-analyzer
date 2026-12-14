import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:multistockfish/multistockfish.dart';

import 'uci.dart';

/// The engine's current view of one position.
class Analysis {
  const Analysis({required this.fen, required this.lines, required this.finished});

  final String fen;

  /// Best lines, sorted by rank (best first).
  final List<EngineLine> lines;

  /// True once the search reached its depth/time limit.
  final bool finished;

  int get depth => lines.isEmpty ? 0 : lines.first.depth;
}

enum EngineStatus { starting, ready, error }

/// A running UCI chess engine: Stockfish in the app, a stand-in in tests.
abstract interface class UciEngine {
  /// The lines the engine prints.
  Stream<String> get stdout;

  /// Sends one command to the engine.
  void send(String command);

  Future<void> dispose();
}

Future<UciEngine> _startStockfish() async => _Stockfish(await Stockfish.create());

class _Stockfish implements UciEngine {
  _Stockfish(this._engine);

  final Stockfish _engine;

  @override
  Stream<String> get stdout => _engine.stdout;

  @override
  void send(String command) => _engine.stdin = command;

  @override
  Future<void> dispose() => _engine.dispose();
}

/// Threads for a burst of searches such as Game Review: every core but one,
/// which stays free for the screen, and at most 4.
int get burstThreads => (Platform.numberOfProcessors - 1).clamp(1, 4);

/// One search: a position and how hard to look at it.
class _Search {
  _Search(
    this.fen, {
    required this.multiPv,
    required this.threads,
    required this.depth,
    required this.maxTime,
    this.result,
  });

  final String fen;
  final int multiPv;
  final int threads;
  final int depth;
  final Duration maxTime;

  /// Receives the best line of an [EngineService.evaluate] search. Null for
  /// live analysis, which publishes to [EngineService.analysis] instead.
  final Completer<EngineLine?>? result;

  /// The latest line of each rank.
  final Map<int, EngineLine> lines = {};

  List<EngineLine> get sortedLines =>
      lines.values.toList()..sort((a, b) => a.multipv.compareTo(b.multipv));
}

/// Runs Stockfish on the device, one search at a time.
///
/// Live analysis: call [analyze] whenever the position on screen changes. Any
/// search still running is stopped first, and only output for the latest
/// position is published to [analysis].
///
/// Game Review: [evaluate] searches one position with its own limits and
/// returns the best line. It stops live analysis, which stays stopped until
/// [analyze] is called again.
class EngineService {
  EngineService({
    this.multiPv = 3,
    this.depth = 20,
    this.maxTime = const Duration(seconds: 10),
    Future<UciEngine> Function()? startEngine,
  }) : _startEngine = startEngine ?? _startStockfish;

  /// Lines, depth and time limit of live analysis.
  final int multiPv;
  final int depth;
  final Duration maxTime;

  final Future<UciEngine> Function() _startEngine;

  final ValueNotifier<EngineStatus> status = ValueNotifier(EngineStatus.starting);
  final ValueNotifier<Analysis?> analysis = ValueNotifier(null);

  UciEngine? _engine;
  StreamSubscription<String>? _sub;
  bool _disposed = false;

  _Search? _running; // the search the engine is running
  bool _stopRequested = false; // `stop` sent to [_running], waiting for its `bestmove`
  _Search? _next; // what to search once the engine is free (null: nothing)

  // Options as currently set in the engine; Stockfish's defaults at first.
  int _engineMultiPv = 1;
  int _engineThreads = 1;

  Future<void> start() async {
    try {
      final engine = await _startEngine();
      if (_disposed) {
        await engine.dispose();
        return;
      }
      _engine = engine;
      _sub = engine.stdout.listen(_onLine, onDone: _onEngineGone);
      status.value = EngineStatus.ready;
      if (_next != null) _startNext();
    } catch (e) {
      debugPrint('Stockfish failed to start: $e');
      _fail();
    }
  }

  /// Analyse [fen] live. Pass null to stop analysing (e.g. the game is over).
  void analyze(String? fen) {
    _schedule(fen == null
        ? null
        : _Search(fen, multiPv: multiPv, threads: 1, depth: depth, maxTime: maxTime));
  }

  /// Searches [fen] once, to [depth] or for at most [maxTime], and returns the
  /// engine's best line.
  ///
  /// Stops live analysis, which stays stopped until [analyze] is called again.
  /// Completes with null if another request interrupts the search, or if the
  /// engine is not running.
  Future<EngineLine?> evaluate(
    String fen, {
    required int depth,
    required Duration maxTime,
    int threads = 1,
  }) {
    if (_disposed || status.value == EngineStatus.error) return Future.value();
    final search = _Search(
      fen,
      multiPv: 1,
      threads: threads,
      depth: depth,
      maxTime: maxTime,
      result: Completer(),
    );
    _schedule(search);
    return search.result!.future;
  }

  void _schedule(_Search? search) {
    if (_disposed) return;
    _next?.result?.complete(); // a request that had not started yet is dropped
    _next = search;
    if (_engine == null || status.value != EngineStatus.ready) return; // starts once ready
    if (_running == null) {
      _startNext();
    } else if (!_stopRequested) {
      // Wait for the current search's `bestmove` before starting the next one.
      _stopRequested = true;
      _send('stop');
    }
  }

  void _startNext() {
    final search = _next;
    _next = null;
    if (search == null) {
      analysis.value = null;
      return;
    }
    _running = search;
    analysis.value =
        search.result == null ? Analysis(fen: search.fen, lines: const [], finished: false) : null;
    if (search.multiPv != _engineMultiPv) {
      _engineMultiPv = search.multiPv;
      _send('setoption name MultiPV value ${search.multiPv}');
    }
    if (search.threads != _engineThreads) {
      _engineThreads = search.threads;
      _send('setoption name Threads value ${search.threads}');
    }
    _send('position fen ${search.fen}');
    _send('go depth ${search.depth} movetime ${search.maxTime.inMilliseconds}');
  }

  void _onLine(String line) {
    final search = _running;
    if (search == null) return;

    if (parseBestMove(line) != null) {
      _running = null;
      final stopped = _stopRequested;
      _stopRequested = false;
      if (search.result case final result?) {
        result.complete(stopped ? null : search.sortedLines.firstOrNull);
      } else if (!stopped) {
        _publish(search, finished: true);
      }
      if (stopped) _startNext();
      return;
    }

    if (_stopRequested) return; // output of a search we already stopped
    final info = parseInfoLine(line);
    if (info == null) return;
    // A new depth starts: drop lower-ranked lines from the previous depth.
    if (info.multipv == 1) {
      search.lines.removeWhere((_, l) => l.depth < info.depth);
    }
    search.lines[info.multipv] = info;
    if (search.result == null) _publish(search, finished: false);
  }

  void _publish(_Search search, {required bool finished}) {
    analysis.value = Analysis(fen: search.fen, lines: search.sortedLines, finished: finished);
  }

  void _send(String command) {
    final engine = _engine;
    if (engine == null || status.value != EngineStatus.ready) return;
    try {
      engine.send(command);
    } catch (e) {
      debugPrint('Stockfish stopped working: $e');
      _fail();
    }
  }

  void _onEngineGone() {
    if (_disposed) return;
    debugPrint('Stockfish exited.');
    _fail();
  }

  /// The engine could not start, or stopped working: answer every waiting
  /// request and report the error.
  void _fail() {
    if (_disposed) return;
    _running?.result?.complete();
    _next?.result?.complete();
    _running = null;
    _next = null;
    _stopRequested = false;
    analysis.value = null;
    status.value = EngineStatus.error;
  }

  Future<void> dispose() async {
    _disposed = true;
    _running?.result?.complete();
    _next?.result?.complete();
    _running = null;
    _next = null;
    await _sub?.cancel();
    await _engine?.dispose();
    status.dispose();
    analysis.dispose();
  }
}
