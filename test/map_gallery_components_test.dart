import 'package:campus_mobile_experimental/app_styles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final dark in [false,true]) {
    testWidgets('Render map feature lookup indicator ${dark ? 'dark' : 'light'}', (tester) async {
      await tester.binding.setSurfaceSize(const Size(36,36));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      // This is the same 24 px loading-location widget from EsriMap.build.
      await tester.pumpWidget(MaterialApp(theme:dark ? campusMobileDarkTheme : campusMobileLightTheme,
        home:Builder(builder:(context)=>Center(child:RepaintBoundary(key:const Key('indicator'),child:SizedBox(width:36,height:36,child:Padding(padding:const EdgeInsets.all(6),child:Container(
          width:24,height:24,decoration:BoxDecoration(color:Theme.of(context).scaffoldBackgroundColor,shape:BoxShape.circle,boxShadow:const [BoxShadow(color:Colors.black26,blurRadius:4,offset:Offset(0,2))]),padding:const EdgeInsets.all(4),child:CircularProgressIndicator(strokeWidth:2,color:dark ? Colors.white : Theme.of(context).primaryColor),
        ))))))));
      await tester.pump(const Duration(milliseconds:375));
      await expectLater(find.byKey(const Key('indicator')),matchesGoldenFile(Uri.file('C:/Users/leona/.codex/visualizations/2026/12/24/01a2a8f3-f865-7791-947d-411facb4138a/campus-map-states/indicator-${dark ? 'dark' : 'light'}.png')));
    });
  }
}
