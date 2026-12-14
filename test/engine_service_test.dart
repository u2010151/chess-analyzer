import 'dart:async';

import 'package:chess_analyzer/engine/engine_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stands in for Stockfish: records the commands it is sent and prints the
/// lines a test gives it.
class FakeEngine implements UciEngine {
  final sent = <String>[];
  final _stdout = StreamController<String>.broadcast(sync: true);
  bool disposed = false;

  @override
  Stream<String> get stdout => _stdout.stream;

  @override
  void send(String command) => sent.add(command);

  void say(String line) => _stdout.add(line);

  /// The engine exits on its own.
  Future<void> exit() => _stdout.close();

  @override
  Future<void> dispose() async {
    disposed = true;
    if (!_stdout.isClosed) await _stdout.close();
  }
}

const startFen = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';
const afterE4 = 'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1';

const reviewTime = Duration(milliseconds: 600);

Future<(EngineService, FakeEngine)> started() async {
  final engine = FakeEngine();
  final service = EngineService(startEngine: () async => engine);
  await service.start();
  return (service, engine);
}

void main() {
  test('live analysis publishes lines as they come, then the final result', () async {
    final (service, engine) = await started();
    service.analyze(startFen);
    expect(engine.sent, [
      'setoption name MultiPV value 3',
      'position fen $startFen',
      'go depth 20 movetime 10000',
    ]);

    engine.say('info depth 12 multipv 1 score cp 25 nodes 9000 pv e2e4 e7e5');
    expect(service.analysis.value!.lines.single.pv, ['e2e4', 'e7e5']);
    expect(service.analysis.value!.finished, isFalse);

    engine.say('bestmove e2e4 ponder e7e5');
    expect(service.analysis.value!.finished, isTrue);
    expect(service.analysis.value!.fen, startFen);
  });

  test('evaluate stops live analysis, searches with its own settings, and '
      'analyze brings the live settings back', () async {
    final (service, engine) = await started();
    service.analyze(startFen);
    engine.sent.clear();

    final result = service.evaluate(afterE4, depth: 16, maxTime: reviewTime, threads: 3);
    expect(engine.sent, ['stop']);

    engine.say('bestmove e2e4'); // the live search has stopped
    expect(engine.sent, [
      'stop',
      'setoption name MultiPV value 1',
      'setoption name Threads value 3',
      'position fen $afterE4',
      'go depth 16 movetime 600',
    ]);
    expect(service.analysis.value, isNull);

    engine.say('info depth 15 multipv 1 score cp -30 pv e7e5');
    engine.say('info depth 16 multipv 1 score cp -40 pv e7e5 g1f3');
    engine.say('bestmove e7e5');
    final line = await result;
    expect(line!.cp, -40);
    expect(line.depth, 16);
    expect(line.pv, ['e7e5', 'g1f3']);
    expect(service.analysis.value, isNull, reason: 'evaluations are not live analysis');

    engine.sent.clear();
    service.analyze(startFen);
    expect(engine.sent, [
      'setoption name MultiPV value 3',
      'setoption name Threads value 1',
      'position fen $startFen',
      'go depth 20 movetime 10000',
    ]);
  });

  test('an evaluation interrupted by live analysis gives no line', () async {
    final (service, engine) = await started();
    final result = service.evaluate(afterE4, depth: 16, maxTime: reviewTime);
    engine.say('info depth 5 multipv 1 score cp 10 pv e7e5');

    service.analyze(startFen);
    expect(engine.sent.last, 'stop');
    engine.say('bestmove e7e5');

    expect(await result, isNull);
    expect(engine.sent.last, 'go depth 20 movetime 10000');
  });

  test('an evaluation asked for while the engine starts runs once it is ready', () async {
    final engine = FakeEngine();
    final ready = Completer<UciEngine>();
    final service = EngineService(startEngine: () => ready.future);
    final starting = service.start();
    final result = service.evaluate(afterE4, depth: 16, maxTime: reviewTime);

    ready.complete(engine);
    await starting;
    expect(engine.sent.last, 'go depth 16 movetime 600');

    engine.say('info depth 16 multipv 1 score mate 2 pv d8h4 g2g3 h4g3');
    engine.say('bestmove d8h4');
    expect((await result)!.mate, 2);
  });

  test('without an engine, evaluations give no line', () async {
    final failing = Completer<UciEngine>();
    final service = EngineService(startEngine: () => failing.future);
    final starting = service.start();
    final waiting = service.evaluate(afterE4, depth: 16, maxTime: reviewTime);

    failing.completeError(StateError('no engine'));
    await starting;
    expect(service.status.value, EngineStatus.error);
    expect(await waiting, isNull);
    expect(await service.evaluate(afterE4, depth: 16, maxTime: reviewTime), isNull);
  });

  test('if the engine exits, the waiting evaluation gives no line', () async {
    final (service, engine) = await started();
    final result = service.evaluate(afterE4, depth: 16, maxTime: reviewTime);
    await engine.exit();
    expect(await result, isNull);
    expect(service.status.value, EngineStatus.error);
  });

  test('dispose answers a waiting evaluation and stops the engine', () async {
    final (service, engine) = await started();
    final result = service.evaluate(afterE4, depth: 16, maxTime: reviewTime);
    await service.dispose();
    expect(await result, isNull);
    expect(engine.disposed, isTrue);
  });
}
