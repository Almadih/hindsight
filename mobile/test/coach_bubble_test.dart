import 'package:flutter_test/flutter_test.dart';
import 'package:hindsight/widgets/coach_bubble.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a new note opens at the top, the same note keeps its offset', (tester) async {
    Future<void> show(String text) => tester.pumpWidget(MaterialApp(
          home: Scaffold(body: SizedBox(height: 100, child: CoachBubble(fill: true, text: text))),
        ));
    double offset() => tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;

    final first = 'first ' * 200;
    await show(first);
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -80));
    await tester.pumpAndSettle();
    final scrolled = offset();
    expect(scrolled, greaterThan(0));

    await show(first);
    expect(offset(), scrolled);

    await show('second ' * 200);
    expect(offset(), 0);
  });
}
