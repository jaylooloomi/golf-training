import 'package:fairway/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:io';

void main() {
  test('multi-shot boundaries and horizontal observations stay separate', () {
    final shots = splitShots([
      [100, 0.4, 0.8, 1, 1],
      [200, 0.35, 0.65, 2, 1],
      [2000000, 0.5, 0.8, 200, 2],
    ]);
    expect(shots.length, 2);
    expect(dx(shots.first), closeTo(-5, 1e-8));
    expect(dx(shots.last), isNull);
    expect(splitShots([]), isEmpty);
    expect(window(1000000, 2000000), (start: 0, end: 2000000));
    expect(window(6000000, 20000000), (start: 3000000, end: 11000000));
  });
  test('manual carry averages exclude missing data and other clubs', () {
    expect(
      averageCarry([
        {'club': 'D', 'carryYd': 180},
        {'club': 'D'},
        {'club': '7I', 'carryYd': 140},
        {'club': 'D', 'carryYd': 220},
      ], 'D'),
      200,
    );
  });
  test('still air model uses user values, finite carry, apex and descent', () {
    for (final angle in [1.0, 14.0, 65.0]) {
      final f = simulate(55, angle);
      expect(f.carry, isPositive);
      expect(f.apex, isPositive);
      expect(f.descent, inInclusiveRange(0, 90));
    }
  });
  test('export safely quotes names and keeps negatives numeric', () {
    final data = csv([
      {'device': '=123', 'dxPct': -4, 'hits': 0},
    ]);
    expect(data, contains("'=123"));
    expect(data, contains('"-4"'));
  });
  test('metadata replacement and corrupted file recovery', () async {
    final dir = await Directory.systemTemp.createTemp();
    final f = File('${dir.path}/shot.mp4');
    try {
      await persist(f, {'actual': 1});
      await persist(f, {'actual': 0});
      expect((await readMeta(f))!['actual'], 0);
      await metadata(f).writeAsString('{');
      expect(await readMeta(f), isNull);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
