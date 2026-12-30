// Test-only Flutter entry point. No commands or test switches in the product.
import 'dart:io';
import 'dart:convert';
import 'package:fairway/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final dir = await getTemporaryDirectory();
    for (final name in [...app.clips.take(5), 'hundred']) {
      final file = File('${dir.path}/$name.mp4');
      final bytes = await rootBundle.load('assets/$name.mp4');
      await file.writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
      final many = name == 'hundred';
      for (var i = 0; i < (many ? 1 : 6); i++) {
        final timer = Stopwatch()..start();
        final m = (await app.bridge.invokeMapMethod<String, dynamic>(
          many ? 'session' : 'analyze',
          file.path,
        ))!;
        final shots = app.splitShots(m.remove('rows') as List);
        timer.stop();
        final starts = shots.map((s) => s.first.us).toList();
        debugPrint(
          'FAIRWAY_METRIC ${jsonEncode({'scene': name, 'ms': timer.elapsedMicroseconds / 1000, 'frames': m['frames'], 'starts': starts})}',
        );
        if (!many && (shots.length != 1 || m['frames'] != 108))
          throw StateError('bad $name');
        if (many &&
            (shots.length != 100 ||
                m['frames'] != 5400 ||
                List.generate(
                  100,
                  (j) => (starts[j] - j * 1800000 - 1166667).abs(),
                ).any((e) => e > 110000)))
          throw StateError('bad sequence');
      }
      await file.delete();
    }
    debugPrint('FAIRWAY_DONE');
  } catch (e) {
    debugPrint('FAIRWAY_FAIL $e');
  }
  app.main();
}
