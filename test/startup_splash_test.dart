import 'dart:async';

import 'package:chess_analyzer/ui/startup_splash.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final splash = find.byKey(StartupSplash.overlayKey);

  /// Pumps the launch screen over a stand-in app; [onBuilt] receives its
  /// ready callback. The first frame counts as shown unless [firstFrame] says
  /// otherwise.
  Future<void> pumpSplash(
    WidgetTester tester,
    void Function(VoidCallback onReady) onBuilt, {
    Future<void>? firstFrame,
  }) {
    return tester.pumpWidget(MaterialApp(
      home: StartupSplash(
        firstFrame: firstFrame ?? Future.value(),
        builder: (context, onReady) {
          onBuilt(onReady);
          return const Scaffold(body: Center(child: Text('board')));
        },
      ),
    ));
  }

  testWidgets('stays until the app is ready, then fades away', (tester) async {
    late VoidCallback ready;
    await pumpSplash(tester, (onReady) => ready = onReady);

    // The app is built underneath from the start, covered by the splash.
    expect(find.text('board'), findsOneWidget);
    expect(splash, findsOneWidget);
    expect(find.text('Chess Analyzer'), findsOneWidget);
    expect(find.text('board').hitTestable(), findsNothing);

    // Not ready yet: the splash waits and shows a progress bar.
    await tester.pump(const Duration(seconds: 2));
    expect(splash, findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    ready();
    await tester.pumpAndSettle();
    expect(splash, findsNothing);
    expect(find.text('board').hitTestable(), findsOneWidget);
  });

  testWidgets('plays its intro even when the app is ready at once', (tester) async {
    await pumpSplash(tester, (onReady) => onReady()); // ready while building

    await tester.pump(const Duration(milliseconds: 300));
    expect(splash, findsOneWidget);

    await tester.pump(const Duration(milliseconds: 500)); // past the minimum
    await tester.pumpAndSettle();
    expect(splash, findsNothing);
  });

  testWidgets('starts its intro, and its minimum time, once the first frame is on screen',
      (tester) async {
    final shown = Completer<void>();
    await pumpSplash(tester, (onReady) => onReady(), firstFrame: shown.future);

    // The app is ready, but the first frame is not on screen yet.
    await tester.pump(const Duration(seconds: 1));
    expect(splash, findsOneWidget);

    shown.complete();
    await tester.pump(const Duration(milliseconds: 600));
    expect(splash, findsOneWidget); // the intro plays in full
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(splash, findsNothing);
  });

  testWidgets('steps aside after the longest wait if the app never reports', (tester) async {
    await pumpSplash(tester, (_) {});

    await tester.pump(const Duration(seconds: 4));
    expect(splash, findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(splash, findsNothing);
    expect(find.text('board').hitTestable(), findsOneWidget);
  });
}
