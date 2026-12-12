import 'package:chess_analyzer/ui/about_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('About page credits Stockfish and shows the GPL notice', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AboutPage()));
    expect(find.text('Stockfish 19'), findsOneWidget);
    expect(find.textContaining('GNU General Public License'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Open-source licences'), 200);
    expect(find.text('Open-source licences'), findsOneWidget);
  });
}
