import 'package:flutter/material.dart';

import 'app_state.dart';
import 'db.dart';
import 'perms.dart';
import 'store.dart';
import 'util.dart';
import '../widgets.dart';

// ====================================================================== record types
const tUnit = 'unit'; // branch / department: the scope a person is assigned to
const tReport = 'report';
const tVersion = 'version';
const tSchedule = 'schedule';
const tMetric = 'metric';
const tSegment = 'segment';
const tConsol = 'consol';
const tAudit = 'audit';
const tSettings = 'settings';
const entityTypes = {tUnit, tReport, tVersion, tSchedule, tMetric, tSegment, tConsol, tAudit, tSettings};
/// Types where the newest write simply wins (no conflict dialog).
const lastWriterWinsTypes = {tAudit, tSettings};
/// Types that must reach a new device before the records that refer to them.
const syncFirstTypes = {tUnit, tReport, tMetric, tSegment, tConsol};

// ====================================================================== field model
enum FT { text, multiline, number, money, date, time, choice, ref, multiref, flag, phone, email }

class Fld {
  final String key, label;
  final FT t;
  final List<String> opts;
  final String? ref; // record type this field points to
  final bool req;
  final String? hint;
  final String? def;
  const Fld(this.key, this.label, this.t, {this.opts = const [], this.ref, this.req = false, this.hint, this.def});
}

/// A one-tap workflow button on a record (Approve, Resolve, Check out ...): sets fields and saves.
class RecAction {
  final String label;
  final IconData icon;
  final Set<String>? roles; // null = anyone who may edit the record
  final bool Function(Rec) visible;
  final Map<String, dynamic> Function(Rec) apply;
  final String? confirm;
  const RecAction(this.label, this.icon, this.visible, this.apply, {this.roles, this.confirm});
}

/// Records of another type that point to this one (replies of a ticket, movements of an item ...), shown on the detail screen.
class ChildDef {
  final String type, refKey, label;
  const ChildDef(this.type, this.refKey, this.label);
}

typedef SpecBefore = Future<Map<String, dynamic>?> Function(Map<String, dynamic> data, Rec? existing);
typedef SpecAfter = Future<void> Function(Rec rec);

/// 0 = none, 1 = fine (green), 2 = soon (orange), 3 = overdue / expired (light red).
Color? alertTint(int level) => switch (level) { 3 => const Color(0xFFFFDADA), 2 => const Color(0xFFFFE8CC), 1 => const Color(0xFFDDF3E1), _ => null };
Color alertColor(int level) => switch (level) { 3 => const Color(0xFFE5484D), 2 => const Color(0xFFF08A24), _ => const Color(0xFF2EA66B) };

class Spec {
  final String type, title, plural;
  final IconData icon;
  final Color color;
  final List<Fld> fields;
  final String Function(Rec) titleOf;
  final String Function(Rec) subtitleOf;
  final String? statusKey; // field shown as a coloured chip
  final String? numberPrefix; // e.g. 'TKT' -> TKT-2026-001 in field `no`
  final String? dateKey; // used to sort
  final bool descending;
  final int Function(Rec)? alert; // colour coding of a row (see alertTint)
  final List<RecAction> actions;
  final List<ChildDef> children;
  final SpecBefore? beforeSave;
  final SpecAfter? afterSave;
  final int? alertRecent; // the Alerts screen only lists records of the last N days (history types)
  final String? privType; // (not used by the generated apps)
  final List<Fld> privFields;
  const Spec({
    required this.type, required this.title, required this.plural, required this.icon, required this.color, required this.fields,
    required this.titleOf, required this.subtitleOf, this.statusKey, this.numberPrefix, this.dateKey, this.descending = false,
    this.alert, this.actions = const [], this.children = const [], this.beforeSave, this.afterSave, this.alertRecent, this.privType, this.privFields = const [],
  });

  Fld? field(String k) {
    for (final f in [...fields, ...privFields]) {
      if (f.key == k) return f;
    }
    return null;
  }
}

String _s(Rec r, String k) => r.s(k);

/// 1234567.5 -> "12,34,567.50" (Indian digit grouping).
String money(num v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  var i = parts[0];
  if (i.length > 3) {
    final last3 = i.substring(i.length - 3);
    var rest = i.substring(0, i.length - 3);
    final g = <String>[];
    while (rest.length > 2) {
      g.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) g.insert(0, rest);
    i = '${g.join(',')},$last3';
  }
  return '${neg ? '-' : ''}$i.${parts[1]}';
}

/// Colour of a status chip.
Color statusColor(String s) {
  const green = {'Active', 'Approved', 'Completed', 'Resolved', 'Closed', 'Done', 'Present', 'Received', 'Valid', 'Delivered', 'Paid', 'Available', 'Verified', 'Passed', 'Fixed'};
  const orange = {'Pending', 'Planned', 'Requested', 'Submitted', 'New', 'Open', 'In progress', 'In Progress', 'On hold', 'On Hold', 'Assigned', 'Waiting', 'Late', 'Half day', 'Draft', 'Scheduled', 'Due soon', 'Low stock'};
  const red = {'Rejected', 'Cancelled', 'Inactive', 'Absent', 'Overdue', 'Expired', 'Breached', 'Urgent', 'Failed', 'Out of stock', 'Suspended'};
  if (green.contains(s)) return const Color(0xFF2E9E5B);
  if (orange.contains(s)) return const Color(0xFFE08A00);
  if (red.contains(s)) return const Color(0xFFD64545);
  return const Color(0xFF3F7FEA);
}

double num_(Rec r, String k) => double.tryParse(r.s(k)) ?? 0;
String _joinNonEmpty(Iterable<String> a, [String sep = ' · ']) => a.where((x) => x.trim().isNotEmpty).join(sep);
int daysTo(String? date) {
  final d = parseDate(date);
  return d == null ? 99999 : d.difference(today()).inDays;
}
/// Light red when the date has passed, orange when it is within [soon] days, green otherwise (0 when there is no date).
int dateAlert(String? date, [int soon = 10]) {
  if (date == null || date.isEmpty) return 0;
  final n = daysTo(date);
  return n < 0 ? 3 : (n <= soon ? 2 : 1);
}

// ====================================================================== choices
const reportKind = ['Profit and loss', 'Balance sheet', 'Cash flow', 'Schedule', 'MIS pack', 'Consolidation'];
const reportStatus = ['Draft', 'In review', 'Approved', 'Issued'];
const scheduleChannel = ['E-mail', 'WhatsApp', 'Share link', 'Print'];
const scheduleStatus = ['Scheduled', 'Sent'];

final specUnit = Spec(
  type: tUnit, title: 'Branch', plural: 'Branches', icon: Icons.apartment_rounded, color: const Color(0xFF8B6CF0),
  fields: const [
    Fld('name', 'Name', FT.text, req: true),
    Fld('code', 'Code', FT.text),
    Fld('address', 'Address / location', FT.multiline),
    Fld('head', 'Head / in-charge', FT.text),
  ],
  titleOf: (r) => _s(r, 'name'), subtitleOf: (r) => _joinNonEmpty([_s(r, 'code'), _s(r, 'head')]),
);

final specReport = Spec(
  type: tReport, title: 'Report', plural: 'Reports and release', icon: Icons.people_alt_rounded, color: const Color(0xFF2F6AE0),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('kind', 'Kind', FT.choice, opts: reportKind, def: 'Profit and loss'),
    Fld('period', 'Period', FT.text, req: true),
    Fld('comparative', 'Comparative', FT.text),
    Fld('filter', 'Branch / cost centre filter', FT.text),
    Fld('dueDate', 'Due date', FT.date),
    Fld('preparedBy', 'Prepared by', FT.text),
    Fld('link', 'Link', FT.text),
    Fld('status', 'Status', FT.choice, opts: reportStatus, def: 'Draft'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('name'), r.s('period')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('kind'), fmtDate(r.s('dueDate')), r.s('status')]),
  statusKey: 'status',
  numberPrefix: 'RPT',
  dateKey: 'dueDate',
  descending: true,
  alert: (r) => reportAlert(r),
  beforeSave: reportBefore,
  actions: [
      RecAction('Submit for review', Icons.local_shipping_rounded, (r) => r.s('status') == 'Draft', (r) => {'status': 'In review'}, roles: {'org_admin', 'head', 'accountant'}, ),
      RecAction('Approve', Icons.thumb_up_alt_rounded, (r) => r.s('status') == 'In review', (r) => {'status': 'Approved'}, roles: {'org_admin', 'head'}, ),
      RecAction('Send back', Icons.undo_rounded, (r) => r.s('status') == 'In review', (r) => {'status': 'Draft'}, roles: {'org_admin', 'head'}, ),
      RecAction('Issue', Icons.task_alt, (r) => r.s('status') == 'Approved', (r) => {'status': 'Issued'}, roles: {'org_admin', 'head'}, confirm: 'Issue this report? It will be archived as signed off.', ),
    ],
  children: [ChildDef(tVersion, 'reportId', 'Version history'), ChildDef(tSchedule, 'reportId', 'Distribution')],
);

final specVersion = Spec(
  type: tVersion, title: 'Version', plural: 'Report archive', icon: Icons.receipt_long_rounded, color: const Color(0xFF2EA66B),
  fields: [
    Fld('reportId', 'Report', FT.ref, ref: tReport, req: true),
    Fld('versionNo', 'Version no', FT.number, req: true, def: '1'),
    Fld('versionDate', 'Version date', FT.date, req: true),
    Fld('signedBy', 'Signed by', FT.text),
    Fld('link', 'Link', FT.text),
    Fld('note', 'Note', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('reportName'), r.s('versionNo')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('versionDate')), r.s('signedBy')]),
  dateKey: 'versionDate',
  descending: true,
);

final specSchedule = Spec(
  type: tSchedule, title: 'Distribution', plural: 'Scheduling and distribution', icon: Icons.inventory_2_rounded, color: const Color(0xFFF08A24),
  fields: [
    Fld('reportId', 'Report', FT.ref, ref: tReport, req: true),
    Fld('sendOn', 'Send on', FT.date, req: true),
    Fld('recipients', 'Recipients', FT.text),
    Fld('channel', 'Channel', FT.choice, opts: scheduleChannel, def: 'E-mail'),
    Fld('status', 'Status', FT.choice, opts: scheduleStatus, def: 'Scheduled'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('reportName'), r.s('channel')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('sendOn')), r.s('recipients'), r.s('status')]),
  statusKey: 'status',
  dateKey: 'sendOn',
  descending: true,
  alert: (r) => scheduleAlert(r),
  actions: [
      RecAction('Mark sent', Icons.local_shipping_rounded, (r) => r.s('status') == 'Scheduled', (r) => {'status': 'Sent'}, roles: {'org_admin', 'head', 'accountant'}, ),
    ],
);

final specMetric = Spec(
  type: tMetric, title: 'Ratio / KPI', plural: 'Ratios and trend', icon: Icons.event_note_rounded, color: const Color(0xFF8B6CF0),
  fields: [
    Fld('period', 'Period', FT.text, req: true),
    Fld('name', 'Name', FT.text, req: true),
    Fld('actual', 'Actual', FT.money),
    Fld('budget', 'Budget', FT.money),
    Fld('previous', 'Previous', FT.money),
    Fld('variance', 'Variance', FT.money),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name'), r.s('period')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('period'), (r.s('actual').isEmpty ? '' : money(num_(r, 'actual'))), (r.s('variance').isEmpty ? '' : money(num_(r, 'variance')))]),
  beforeSave: metricBefore,
);

final specSegment = Spec(
  type: tSegment, title: 'Segment result', plural: 'Segment-wise results', icon: Icons.assignment_rounded, color: const Color(0xFFE5484D),
  fields: [
    Fld('period', 'Period', FT.text, req: true),
    Fld('segment', 'Segment', FT.text, req: true),
    Fld('revenue', 'Revenue', FT.money),
    Fld('cost', 'Cost', FT.money),
    Fld('result', 'Result', FT.money),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('segment'), r.s('period')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('period'), (r.s('revenue').isEmpty ? '' : money(num_(r, 'revenue'))), (r.s('result').isEmpty ? '' : money(num_(r, 'result')))]),
  beforeSave: segmentBefore,
);

final specConsol = Spec(
  type: tConsol, title: 'Consolidation line', plural: 'Consolidation', icon: Icons.payments_rounded, color: const Color(0xFF0EA5C6),
  fields: [
    Fld('period', 'Period', FT.text, req: true),
    Fld('entity', 'Branch / unit', FT.text, req: true),
    Fld('revenue', 'Revenue', FT.money),
    Fld('expense', 'Expense', FT.money),
    Fld('elimination', 'Inter-unit elimination', FT.money),
    Fld('net', 'Net', FT.money),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('entity'), r.s('period')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('period'), (r.s('revenue').isEmpty ? '' : money(num_(r, 'revenue'))), (r.s('net').isEmpty ? '' : money(num_(r, 'net')))]),
  beforeSave: consolBefore,
);

final Map<String, Spec> specs = {
  tUnit: specUnit,
  tReport: specReport,
  tVersion: specVersion,
  tSchedule: specSchedule,
  tMetric: specMetric,
  tSegment: specSegment,
  tConsol: specConsol,
};

/// Choices a person may pick (approvals can only be given by the right roles; the spreadsheet script refuses them from anyone else).
List<String> domainOptions(Spec spec, Fld f, Map<String, dynamic> v) {
  if (spec.type == tReport && f.key == 'status' && !Perms.hasAny({'org_admin', 'head'})) return [for (final o in f.opts) if (o != 'Approved') o];
  if (spec.type == tReport && f.key == 'status' && !Perms.hasAny({'org_admin', 'head'})) return [for (final o in f.opts) if (o != 'Issued') o];
  return f.opts;
}

/// Called when a field changes in a form (dependent choices).
void domainOnChange(Spec spec, String key, Map<String, dynamic> v) {
}

void _say(String m) {
  final c = navKey.currentContext;
  if (c != null) toast(c, m);
}

double _r2(double v) => double.parse(v.toStringAsFixed(2));

double _nv(dynamic v) => double.tryParse('${v ?? ''}') ?? 0;


int reportAlert(Rec r) {
  if ({'Approved', 'Issued'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('dueDate'), 5);
}

Future<Map<String, dynamic>?> reportBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if ('${d['preparedBy'] ?? ''}'.isEmpty) d['preparedBy'] = AppState.instance.userName;
  return d;
}

int scheduleAlert(Rec r) {
  if ({'Sent'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('sendOn'), 3);
}

Map<String, dynamic> _calcMetric(Map<String, dynamic> d) {
  d['variance'] = double.parse((_nv(d['actual'])-_nv(d['budget'])).toStringAsFixed(2));
  return d;
}

Future<Map<String, dynamic>?> metricBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  _calcMetric(d);
  return d;
}

Map<String, dynamic> _calcSegment(Map<String, dynamic> d) {
  d['result'] = double.parse((_nv(d['revenue'])-_nv(d['cost'])).toStringAsFixed(2));
  return d;
}

Future<Map<String, dynamic>?> segmentBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  _calcSegment(d);
  return d;
}

Map<String, dynamic> _calcConsol(Map<String, dynamic> d) {
  d['net'] = double.parse((_nv(d['revenue'])-_nv(d['expense'])-_nv(d['elimination'])).toStringAsFixed(2));
  return d;
}

Future<Map<String, dynamic>?> consolBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  _calcConsol(d);
  return d;
}