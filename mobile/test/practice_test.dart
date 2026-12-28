import 'package:fairway/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main(){
 test('preserves timestamps and breaks across missing samples',(){
 final p=parse([[0,.51,.72],[8333,.52,.7],[60000,.54,.67]]);
 expect(connected(p[0],p[1]),isTrue);
 expect(connected(p[1],p[2]),isFalse);
 expect(p.last.p,const Offset(.54,.67));
 });
 testWidgets('language changes keep action positions',(tester)async{
 await tester.pumpWidget(const MaterialApp(home:Practice()));
 final icons=[Icons.videocam_outlined,Icons.file_open_outlined,Icons.science_outlined,Icons.history];
 List<Offset> positions()=>[for(final i in icons)tester.getCenter(find.byIcon(i))];
 final initial=positions();
 for(int i=0;i<4;i++){
 await tester.tap(find.text(['中文','EN','日本','한국'][i]));
 await tester.pumpAndSettle();
 await tester.tap(find.text(['English','日本語','한국어','繁體中文'][i]));
 await tester.pumpAndSettle();
 expect(positions(),initial);
 expect(find.text(strings[(i+1)%4][0]),findsOneWidget);
 }
 });
}
