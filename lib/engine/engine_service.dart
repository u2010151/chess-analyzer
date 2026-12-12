import 'dart:async';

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

/// Runs Stockfish on the device and analyses one position at a time.
///
/// Call [analyze] whenever the position changes; any search still running is
/// stopped first, and only output for the latest position is published.
class EngineService {
  EngineService({this.multiPv = 3, this.depth = 20, this.maxTime = const Duration(seconds: 10)});

  final int multiPv;
  final int depth;
  final Duration maxTime;

  final ValueNotifier<EngineStatus> status = ValueNotifier(EngineStatus.starting);
  final ValueNotifier<Analysis?> analysis = ValueNotifier(null);

  Stockfish? _engine;
  StreamSubscription<String>? _sub;

  String? _searchingFen; // fen of the search the engine is running
  bool _stopRequested = false; // `stop` sent, waiting for its `bestmove`
  String? _pendingFen; // fen to search once the current search has stopped
  final Map<int, EngineLine> _lines = {};

  Future<void> start() async {
    try {
      final engine = await Stockfish.create();
      _engine = engine;
      _sub = engine.stdout.listen(_onLine);
      engine.stdin = 'setoption name MultiPV value $multiPv';
      engine.stdin = 'isready';
      status.value = EngineStatus.ready;
      if (_pendingFen != null) {
        final fen = _pendingFen!;
        _pendingFen = null;
        _startSearch(fen);
      }
    } catch (e) {
      debugPrint('Stockfish failed to start: $e');
      status.value = EngineStatus.error;
    }
  }

  /// Analyse [fen]. Pass null to stop analysing (e.g. the game is over).
  void analyze(String? fen) {
    final engine = _engine;
    if (engine == null || status.value != EngineStatus.ready) {
      _pendingFen = fen;
      return;
    }
    if (_searchingFen != null) {
      // Wait for the current search's `bestmove` before starting the next one.
      _pendingFen = fen;
      if (!_stopRequested) {
        _stopRequested = true;
        engine.stdin = 'stop';
      }
      return;
    }
    if (fen == null) {
      analysis.value = null;
      return;
    }
    _startSearch(fen);
  }

  void _startSearch(String fen) {
    final engine = _engine!;
    _searchingFen = fen;
    _lines.clear();
    analysis.value = Analysis(fen: fen, lines: const [], finished: false);
    engine.stdin = 'position fen $fen';
    engine.stdin = 'go depth $depth movetime ${maxTime.inMilliseconds}';
  }

  void _onLine(String line) {
    final fen = _searchingFen;
    if (fen == null) return;

    if (parseBestMove(line) != null) {
      _searchingFen = null;
      if (_stopRequested) {
        _stopRequested = false;
        final next = _pendingFen;
        _pendingFen = null;
        if (next != null) {
          _startSearch(next);
        } else {
          analysis.value = null;
        }
      } else {
        _publish(fen, finished: true);
      }
      return;
    }

    if (_stopRequested) return; // output of a search we already stopped
    final info = parseInfoLine(line);
    if (info == null) return;
    // A new depth starts: drop lower-ranked lines from the previous depth.
    if (info.multipv == 1) {
      _lines.removeWhere((_, l) => l.depth < info.depth);
    }
    _lines[info.multipv] = info;
    _publish(fen, finished: false);
  }

  void _publish(String fen, {required bool finished}) {
    final lines = _lines.values.toList()..sort((a, b) => a.multipv.compareTo(b.multipv));
    analysis.value = Analysis(fen: fen, lines: lines, finished: finished);
  }

  Future<void> dispose() async {
    await _sub?.cancel();
    await _engine?.dispose();
    status.dispose();
    analysis.dispose();
  }
}
