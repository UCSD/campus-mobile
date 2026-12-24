import 'dart:convert';
import 'dart:io';
import 'package:flutter_driver/flutter_driver.dart';

Future<void> main() async {
  final out=Directory(r'C:\Users\leona\.codex\visualizations\2026\12\24\01a2a8f3-f865-7791-947d-411facb4138a\campus-map-states');
  final entries=jsonDecode(File('${out.path}/catalog.json').readAsStringSync()) as List;
  final driver=await FlutterDriver.connect();
  final failures=<Map<String,dynamic>>[];
  try {
    await driver.setTextEntryEmulation(enabled: false);
    await driver.runUnsynchronized(() async {
      for(var attempt=0;attempt<60;attempt++) {
        if(await driver.requestData(jsonEncode({'op':'ready'}))=='ready')break;
        await Future<void>.delayed(const Duration(milliseconds:500));
      }
      for(var i=0;i<entries.length;i++) {
        final e=entries[i] as Map<String,dynamic>;
        final options=e['options'] as Map<String,dynamic>;
        final id=e['id'] as String;
        if(File('${out.path}/screenshots/$id.png').existsSync())continue;
        try {
          final staged=await driver.requestData(jsonEncode(options),timeout:const Duration(seconds:20));
          if(staged!='staged')throw StateError(staged);
          await Future<void>.delayed(Duration(milliseconds:options['keyboard']==true?650:350));
          if(options['keyboard']==true && options['fallback']!=null) { await driver.tap(find.byType('TextField')); await Future<void>.delayed(const Duration(milliseconds:650)); }
          if(options['sheetSize']!=null) {
            await driver.requestData(jsonEncode({'op':'extend','size':options['sheetSize'],'poi':options['poiLayer']!=null}));
            await Future<void>.delayed(const Duration(milliseconds:100));
          }
          switch(options['action']) {
            case 'history-expand':
              await driver.tap(find.text('Show More'));break;
            case 'category-scroll':
              await driver.scroll(find.byValueKey('category_list_panel'),0,-200,const Duration(milliseconds:150));break;
            case 'detail-scroll':
              await driver.scroll(find.byType('EsriMapDetailSlideOver'),0,-180,const Duration(milliseconds:150));break;
            case 'display-scroll':
              await driver.scroll(find.byType('EsriMapLayersPanel'),-150,0,const Duration(milliseconds:150));break;
            case 'fallback-search':
              await driver.tap(find.byTooltip('Search'));break;
            case 'fallback-open':
              await driver.tap(find.text('Geisel Library'));break;
          }
          await Future<void>.delayed(const Duration(milliseconds:200));
          final path='${out.path}/screenshots/$id.png';
          // Include the Android keyboard in the states that actually focus an input.
          if(options['keyboard']==true) {
            final adb=r'C:\Users\leona\AppData\Local\Android\Sdk\platform-tools\adb.exe';
            final cap=await Process.run(adb,['-s','emulator-5554','shell','screencap','-p','/data/local/tmp/map-gallery.png']);
            if(cap.exitCode!=0)throw StateError(cap.stderr.toString());
            final pull=await Process.run(adb,['-s','emulator-5554','pull','/data/local/tmp/map-gallery.png',path]);
            if(pull.exitCode!=0)throw StateError(pull.stderr.toString());
          } else {
            File(path).writeAsBytesSync(await driver.screenshot());
          }
          print('GALLERY ${i+1}/${entries.length} $id');
        } catch(error) {
          failures.add({'id':id,'error':error.toString()});
          print('GALLERY_ERROR $id $error');
        }
      }
    });
  } finally {
    File('${out.path}/capture-errors.json').writeAsStringSync(jsonEncode(failures));
    await driver.close();
  }
  if(failures.isNotEmpty)exitCode=1;
}
