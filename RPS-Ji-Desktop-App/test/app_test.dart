import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rps_ji/core/app_state.dart';
import 'package:rps_ji/core/db.dart';
import 'package:rps_ji/core/report_data.dart';
import 'package:rps_ji/core/store.dart';
import 'package:rps_ji/core/util.dart';
import 'package:rps_ji/screens/dashboard.dart';
import 'package:rps_ji/screens/forms.dart';
import 'package:rps_ji/screens/notifications_screen.dart';
import 'package:rps_ji/screens/reports_screen.dart';
import 'package:rps_ji/ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final ids = <String, String>{};
final samples = <String, Map<String, dynamic>>{
    tReport: {"name": "Sample name", "kind": "Profit and loss", "period": "Sample period", "comparative": "Sample comparative", "filter": "Sample branch / cost centre filter", "dueDate": "2026-12-05", "preparedBy": "Sample prepared by", "link": "Sample link", "status": "Draft"},
    tVersion: {"versionNo": "1", "versionDate": "2026-11-25", "signedBy": "Sample signed by", "link": "Sample link", "note": "Sample note"},
    tSchedule: {"sendOn": "2026-12-05", "recipients": "Sample recipients", "channel": "E-mail", "status": "Scheduled"},
    tMetric: {"period": "Sample period", "name": "Sample name", "actual": "100", "budget": "100", "previous": "100", "variance": "100"},
    tSegment: {"period": "Sample period", "segment": "Sample segment", "revenue": "100", "cost": "100", "result": "100"},
    tConsol: {"period": "Sample period", "entity": "Sample branch / unit", "revenue": "100", "expense": "100", "elimination": "100", "net": "100"},
};

Future<void> show(WidgetTester t, Widget w, {Size size = const Size(420, 900)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  await t.runAsync(() async {
    await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), builder: (c, child) => SkyBackground(child: child!), home: KeyedSubtree(key: UniqueKey(), child: w)));
    for (var i = 0; i < 3; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 100));
    }
  });
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('ji_test');
    await databaseFactory.setDatabasesPath(dir.path);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (call) async => dir.path);
    final a = AppState.instance;
    a.session = {'mobile': '9000000001', 'name': 'Admin One', 'role': 'admin', 'status': 'approved', 'orgId': 'org1', 'local': true};
    a.org = {'id': 'org1', 'name': 'Grace Org', 'code': 'ABCDEFGH'};
    final u = await Store.save(tUnit, data: {'name': 'Main branch'});
    ids[tUnit] = u.id;
    for (final e in samples.entries) {
      final d = {...e.value};
      if (specs[e.key]!.field('unitId') != null) d['unitId'] = u.id;
      ids[e.key] = (await Store.save(e.key, data: d)).id;
    }
  });

  testWidgets('dashboard on a phone and on a wide window', (t) async {
    await show(t, Scaffold(body: DashboardBody(open: (_) {})));
    expect(find.text('At a Glance'), findsOneWidget);
    await show(t, Scaffold(body: DashboardBody(open: (_) {}, showTools: false)), size: const Size(1280, 800));
    expect(find.text('At a Glance'), findsOneWidget);
  });

  testWidgets('every list, detail and form renders', (t) async {
    for (final spec in specs.values) {
      await show(t, EntityListScreen(spec: spec));
      expect(find.byType(RecordRow), findsWidgets, reason: spec.plural);
      await show(t, EntityDetailScreen(id: ids[spec.type]!, spec: spec));
      expect(find.text(spec.title), findsWidgets, reason: spec.title);
      await show(t, EntityEditScreen(spec: spec, id: ids[spec.type]));
      expect(find.byType(TextFormField), findsWidgets, reason: spec.title);
    }
  });

  testWidgets('alerts and reports', (t) async {
    await show(t, const NotificationsScreen());
    await show(t, const ReportsScreen());
    for (final n in reportNames) {
      final r = await t.runAsync(() => buildReport(n, DateRange(DateTime(2000), DateTime(2100))));
      expect(r!.headers, isNotEmpty, reason: n);
    }
  });
  test('report: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tReport]!);
    final d = await reportBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('metric: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tMetric]!);
    final d = await metricBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('segment: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tSegment]!);
    final d = await segmentBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('consol: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tConsol]!);
    final d = await consolBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
}
