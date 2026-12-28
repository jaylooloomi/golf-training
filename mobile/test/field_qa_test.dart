import 'package:fairway/main.dart';
import 'package:flutter/material.dart';
import "package:flutter/services.dart";
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('specific and localized clip failures', () {
    for (final locale in strings) {
      expect(locale.length, 32);
      expect(
        [
          for (final code in ['length', 'portrait', 'multiple', 'video'])
            locale[clipError(PlatformException(code: code))],
        ].toSet().length,
        4,
      );
    }
  });
  testWidgets("offer both gallery and document sources", (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Practice()));
    await tester.tap(find.text("匯入"));
    await tester.pumpAndSettle();
    expect(find.text("相簿"), findsOneWidget);
    expect(find.text("檔案"), findsOneWidget);
    await tester.tapAt(const Offset(12, 12));
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
  for (final size in [
    const Size(320, 640),
    const Size(360, 800),
    const Size(412, 915),
  ]) {
    testWidgets('four locales and six choices at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: Practice()));
      final icons = [
        Icons.videocam_outlined,
        Icons.file_open_outlined,
        Icons.science_outlined,
        Icons.history,
      ];
      List<Offset> positions() => [
        for (final i in icons) tester.getCenter(find.byIcon(i)),
      ];
      final base = positions();
      for (int i = 0; i < 4; i++) {
        expect(positions(), base);
        await tester.tap(find.byIcon(Icons.science_outlined));
        await tester.pumpAndSettle();
        for (int j = 9; j <= 14; j++)
          expect(find.text(strings[i][j]), findsOneWidget);
        await tester.tapAt(const Offset(10, 20));
        await tester.pumpAndSettle();
        await tester.tap(find.text(['中文', 'EN', '日本', '한국'][i]));
        await tester.pumpAndSettle();
        await tester.tap(find.text(['English', '日本語', '한국어', '繁體中文'][i]));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }
  testWidgets('audio menu lists five tracks, ambience and mute', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: Practice()));
    await tester.tap(find.byIcon(Icons.volume_off_outlined));
    await tester.pumpAndSettle();
    for (final t in [
      '靜音',
      '環境音',
      for (final a in 'ABCDE'.split('')) '音樂  $a',
    ]) {
      expect(find.text(t), findsOneWidget);
    }
  });
}
