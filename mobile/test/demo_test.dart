import 'package:flutter_test/flutter_test.dart';
import 'package:hindsight/demo.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('bundled demo report is a complete review of the Opera Game', () async {
    final r = await loadDemoReport();
    expect(r.hash, 'e20fde34875947dbe44bc7d9ea6b1342faba1bf846db154fea57a59c2a762a0f');
    expect(r.opening, isNotNull);
    expect(r.opening, isNot(matches(RegExp(r'^[A-E]\d\d '))));
    expect(r.moves.length, 33);
    expect(r.moves.last.san, 'Rd8#');
    expect(r.headers['White'], 'Paul Morphy');
    expect(r.accuracy.values.every((a) => a != null), isTrue);
  });
}
