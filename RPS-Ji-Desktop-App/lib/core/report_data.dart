import 'db.dart';
import 'store.dart';
import 'util.dart';

class ReportTable {
  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final List<String> notes;
  ReportTable(this.title, this.headers, this.rows, {this.notes = const []});
}

class DateRange {
  final DateTime from, to; // inclusive
  const DateRange(this.from, this.to);
  bool has(String? s) {
    final d = parseDate(s);
    return d != null && !d.isBefore(from) && !d.isAfter(to);
  }

  String get label => '${fmtDate(dateStr(from))} to ${fmtDate(dateStr(to))}';
}

String _n(num v) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(1);
String d(Rec x, String k) => x.s(k).isEmpty ? '' : fmtDate(x.s(k));

/// The reports of the requirements document. Every figure is calculated from the recorded data, not typed in.
const reportNames = ['Reports and release', 'Reports and release by status', 'Overdue reports and release', 'Report archive', 'Scheduling and distribution', 'Scheduling and distribution by status', 'Overdue scheduling and distribution', 'Ratios and trend', 'Ratios and trend by name', 'Segment-wise results', 'Segment-wise results by segment', 'Consolidation', 'Consolidation by period'];

Future<ReportTable> buildReport(String name, DateRange r) async {
  switch (name) {
    case 'Reports and release':
      final rows = [for (final x in await Store.sorted(tReport)) if (r.has(x.s('dueDate'))) [x.s('no'), x.s('name'), x.s('kind'), x.s('period'), x.s('comparative'), x.s('filter'), d(x, 'dueDate')]];
      return ReportTable(name, ['No', 'Name', 'Kind', 'Period', 'Comparative', 'Branch / cost centre filter', 'Due date'], rows, notes: []);
    case 'Reports and release by status':
      final rs = [for (final x in await Store.list(tReport)) if (r.has(x.s('dueDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue reports and release':
      final rows = [for (final x in await Store.sorted(tReport)) if (r.has(x.s('dueDate')) && (reportAlert(x) == 3)) [x.s('no'), x.s('name'), x.s('kind'), x.s('period'), x.s('comparative'), x.s('filter'), d(x, 'dueDate')]];
      return ReportTable(name, ['No', 'Name', 'Kind', 'Period', 'Comparative', 'Branch / cost centre filter', 'Due date'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Report archive':
      final rows = [for (final x in await Store.sorted(tVersion)) if (r.has(x.s('versionDate'))) [x.s('reportName'), x.s('versionNo'), d(x, 'versionDate'), x.s('signedBy'), x.s('link'), x.s('note')]];
      return ReportTable(name, ['Report', 'Version no', 'Version date', 'Signed by', 'Link', 'Note'], rows, notes: []);
    case 'Scheduling and distribution':
      final rows = [for (final x in await Store.sorted(tSchedule)) if (r.has(x.s('sendOn'))) [x.s('reportName'), d(x, 'sendOn'), x.s('recipients'), x.s('channel'), x.s('status')]];
      return ReportTable(name, ['Report', 'Send on', 'Recipients', 'Channel', 'Status'], rows, notes: []);
    case 'Scheduling and distribution by status':
      final rs = [for (final x in await Store.list(tSchedule)) if (r.has(x.s('sendOn'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue scheduling and distribution':
      final rows = [for (final x in await Store.sorted(tSchedule)) if (r.has(x.s('sendOn')) && (scheduleAlert(x) == 3)) [x.s('reportName'), d(x, 'sendOn'), x.s('recipients'), x.s('channel'), x.s('status')]];
      return ReportTable(name, ['Report', 'Send on', 'Recipients', 'Channel', 'Status'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Ratios and trend':
      final rows = [for (final x in await Store.sorted(tMetric)) if (true) [x.s('period'), x.s('name'), x.s('actual'), x.s('budget'), x.s('previous'), x.s('variance')]];
      return ReportTable(name, ['Period', 'Name', 'Actual', 'Budget', 'Previous', 'Variance'], rows, notes: []);
    case 'Ratios and trend by name':
      final rs = [for (final x in await Store.list(tMetric)) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('name').isEmpty ? '(none)' : x.s('name'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('actual')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Name', 'Count', 'Actual'], rows, notes: [r.label]);
    case 'Segment-wise results':
      final rows = [for (final x in await Store.sorted(tSegment)) if (true) [x.s('period'), x.s('segment'), x.s('revenue'), x.s('cost'), x.s('result')]];
      return ReportTable(name, ['Period', 'Segment', 'Revenue', 'Cost', 'Result'], rows, notes: []);
    case 'Segment-wise results by segment':
      final rs = [for (final x in await Store.list(tSegment)) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('segment').isEmpty ? '(none)' : x.s('segment'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('result')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Segment', 'Count', 'Result'], rows, notes: [r.label]);
    case 'Consolidation':
      final rows = [for (final x in await Store.sorted(tConsol)) if (true) [x.s('period'), x.s('entity'), x.s('revenue'), x.s('expense'), x.s('elimination'), x.s('net')]];
      return ReportTable(name, ['Period', 'Branch / unit', 'Revenue', 'Expense', 'Inter-unit elimination', 'Net'], rows, notes: []);
    case 'Consolidation by period':
      final rs = [for (final x in await Store.list(tConsol)) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('period').isEmpty ? '(none)' : x.s('period'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('net')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Period', 'Count', 'Net'], rows, notes: [r.label]);
  }
  return ReportTable(name, ['Report'], const [], notes: ['Unknown report']);
}
