import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Brand green of the launch screen. Must match `flutter_native_splash` in
/// pubspec.yaml, so the native launch screen hands over without a jump.
const splashColor = Color(0xFF15781B);

/// The knight on the launch screen (512 px, drawn at 128 points).
const splashLogo = AssetImage('assets/splash/knight.png');
const _logoSize = 128.0;

/// Builds the app behind the launch screen. Call [onReady] once it is ready
/// to be seen.
typedef StartupBuilder = Widget Function(BuildContext context, VoidCallback onReady);

/// Continues the native launch screen in Flutter while the app gets ready.
///
/// Its first frame looks exactly like the native launch screen (green, knight
/// in the centre). The knight then moves up and the app name fades in. Once
/// the app below is ready and [minDuration] has passed, the launch screen
/// fades away. The app is built from the start, so the chess engine is already
/// working while the launch screen shows.
class StartupSplash extends StatefulWidget {
  const StartupSplash({
    super.key,
    required this.builder,
    this.minDuration = const Duration(milliseconds: 700),
    this.maxWait = const Duration(seconds: 5),
    this.firstFrame,
  });

  final StartupBuilder builder;

  /// Shortest time the launch screen shows after its first frame appears, so
  /// its animation can finish.
  final Duration minDuration;

  /// Longest time it waits for the app; after that it steps aside anyway.
  final Duration maxWait;

  /// Completes once the first frame is on screen; the intro starts then.
  /// Defaults to [WidgetsBinding.waitUntilFirstFrameRasterized]. (The first
  /// frame can take a while to appear, and the native launch screen covers
  /// the app until it does, so an intro started earlier would play unseen.)
  final Future<void>? firstFrame;

  static const overlayKey = ValueKey('startup-splash');

  @override
  State<StartupSplash> createState() => _StartupSplashState();
}

class _StartupSplashState extends State<StartupSplash> with TickerProviderStateMixin {
  late final _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
  late final _exit = AnimationController(vsync: this, duration: const Duration(milliseconds: 320))
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) setState(() => _gone = true);
    });

  Timer? _minTimer;
  late final Timer _maxTimer;
  bool _introStarted = false;
  bool _ready = false;
  bool _minElapsed = false;
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    final shown = widget.firstFrame ?? WidgetsBinding.instance.waitUntilFirstFrameRasterized;
    // Should the engine never report the first frame, start anyway.
    shown.timeout(const Duration(seconds: 2), onTimeout: () {}).then((_) => _startIntro());
    _maxTimer = Timer(widget.maxWait, () {
      _minElapsed = true;
      _markReady();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // With reduced motion, show the finished layout instead of animating it.
    if (MediaQuery.disableAnimationsOf(context) && !_intro.isCompleted) _intro.value = 1;
  }

  void _startIntro() {
    if (!mounted || _introStarted) return;
    _introStarted = true;
    _intro.forward();
    _minTimer = Timer(widget.minDuration, () {
      _minElapsed = true;
      _maybeFinish();
    });
  }

  @override
  void dispose() {
    _minTimer?.cancel();
    _maxTimer.cancel();
    _intro.dispose();
    _exit.dispose();
    super.dispose();
  }

  void _onReady() {
    if (_ready) return;
    // The app may report it is ready while it is being built.
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _markReady());
    } else {
      _markReady();
    }
  }

  void _markReady() {
    if (!mounted || _ready) return;
    setState(() => _ready = true); // hides the progress bar
    _maybeFinish();
  }

  void _maybeFinish() {
    if (!mounted || !_ready || !_minElapsed || _exit.isAnimating || _gone) return;
    _maxTimer.cancel();
    _exit.forward();
    setState(() {}); // also stops the splash catching taps
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.builder(context, _onReady),
        if (!_gone)
          Positioned.fill(
            child: IgnorePointer(
              ignoring: _exit.isAnimating, // let taps through while it fades
              child: _SplashOverlay(
                key: StartupSplash.overlayKey,
                intro: _intro,
                exit: _exit,
                ready: _ready,
              ),
            ),
          ),
      ],
    );
  }
}

class _SplashOverlay extends StatelessWidget {
  const _SplashOverlay({
    super.key,
    required this.intro,
    required this.exit,
    required this.ready,
  });

  final Animation<double> intro;
  final Animation<double> exit;

  /// Whether the app below is ready. Until it is, a progress bar shows once the
  /// intro has finished.
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final title = textTheme.headlineSmall?.copyWith(
      color: Colors.white,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.2,
    );
    final tagline = textTheme.bodyMedium?.copyWith(color: Colors.white70);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light, // white status bar icons on the green
      child: AnimatedBuilder(
        animation: Listenable.merge([intro, exit]),
        builder: (context, _) {
          // Starts gently: iOS fades its own launch view out over the first
          // 0.2 s, and a knight already on the move would show twice.
          final moved = Curves.easeInOutCubic.transform(intro.value);
          final text = const Interval(0.3, 1, curve: Curves.easeOut).transform(intro.value);
          final leaving = Curves.easeIn.transform(exit.value);
          final showProgress = intro.isCompleted && !ready;
          return Opacity(
            opacity: 1 - leaving,
            child: ColoredBox(
              color: splashColor,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Starts exactly where the native launch screen draws it.
                  Transform.translate(
                    offset: Offset(0, -44 * moved),
                    child: Transform.scale(
                      scale: (1 - 0.08 * moved) * (1 + 0.1 * leaving),
                      child: const Image(
                        image: splashLogo,
                        width: _logoSize,
                        height: _logoSize,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                  // A fixed-height block under the knight, so nothing shifts
                  // when the progress bar appears.
                  Transform.translate(
                    offset: Offset(0, 94 + 12 * (1 - text)),
                    child: Opacity(
                      opacity: text,
                      child: SizedBox(
                        height: 100,
                        child: Column(
                          children: [
                            Text('Chess Analyzer', style: title),
                            const SizedBox(height: 4),
                            Text('Powered by Stockfish', style: tagline),
                            const SizedBox(height: 22),
                            AnimatedOpacity(
                              opacity: showProgress ? 1 : 0,
                              duration: const Duration(milliseconds: 200),
                              child: const SizedBox(
                                width: 120,
                                child: LinearProgressIndicator(
                                  minHeight: 3,
                                  color: Colors.white,
                                  backgroundColor: Colors.white24,
                                  borderRadius: BorderRadius.all(Radius.circular(2)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Decodes the knight before the first frame, so the native launch screen
/// hands over to [StartupSplash] without a frame missing the knight.
Future<void> precacheSplashLogo() {
  final done = Completer<void>();
  final stream = splashLogo.resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  void finish() {
    if (done.isCompleted) return;
    done.complete();
    stream.removeListener(listener);
  }

  listener = ImageStreamListener((_, _) => finish(), onError: (_, _) => finish());
  stream.addListener(listener);
  // Never hold up the start of the app for the picture.
  return done.future.timeout(const Duration(seconds: 2), onTimeout: () {});
}
