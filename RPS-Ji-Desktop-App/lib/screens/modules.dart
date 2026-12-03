import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/perms.dart';
import '../core/store.dart';
import '../core/util.dart';
import '../ui.dart';
import 'forms.dart';
import 'notifications_screen.dart';
import 'reports_screen.dart';
import 'users_screen.dart';
import 'backup_screen.dart';


/// One module of the app (a tile on the phone dashboard, an entry in the Windows sidebar).
class Module {
  final IconData icon;
  final String label;
  final Color color;
  final bool Function() visible;
  final Widget Function() build;
  final bool badge; // pending-approval badge
  const Module(this.icon, this.label, this.color, this.visible, this.build, {this.badge = false});
}

List<Module> allModules() => [
      Module(Icons.people_alt_rounded, 'Reports and release', const Color(0xFF2F6AE0), () => Perms.canRead(tReport), () => EntityListScreen(spec: specReport)),
      Module(Icons.receipt_long_rounded, 'Report archive', const Color(0xFF2EA66B), () => Perms.canRead(tVersion), () => EntityListScreen(spec: specVersion, prefill: {'versionDate': dateStr(today())})),
      Module(Icons.inventory_2_rounded, 'Scheduling and distribution', const Color(0xFFF08A24), () => Perms.canRead(tSchedule), () => EntityListScreen(spec: specSchedule, prefill: {'sendOn': dateStr(today())})),
      Module(Icons.event_note_rounded, 'Ratios and trend', const Color(0xFF8B6CF0), () => Perms.canRead(tMetric), () => EntityListScreen(spec: specMetric)),
      Module(Icons.assignment_rounded, 'Segment-wise results', const Color(0xFFE5484D), () => Perms.canRead(tSegment), () => EntityListScreen(spec: specSegment)),
      Module(Icons.payments_rounded, 'Consolidation', const Color(0xFF0EA5C6), () => Perms.canRead(tConsol), () => EntityListScreen(spec: specConsol)),

      Module(Icons.apartment_rounded, 'Branches', const Color(0xFF8B6CF0), () => Perms.canRead(tUnit), () => EntityListScreen(spec: specUnit)),
      Module(Icons.notifications_active_rounded, 'Alerts', accentViolet, () => true, () => const NotificationsScreen()),
      Module(Icons.insights_rounded, 'Reports', accentSky, () => Perms.reports, () => const ReportsScreen()),
      Module(Icons.manage_accounts_rounded, 'Users', accentViolet, () => AppState.instance.isAdmin, () => const UsersScreen()),
      Module(Icons.how_to_reg_rounded, 'Approvals', accentPink, () => AppState.instance.isAdmin, () => const UsersScreen(), badge: true),
      Module(Icons.backup_rounded, 'Backup', accentGreen, () => true, () => const BackupScreen()),
    ];

List<Module> visibleModules() => [for (final m in allModules()) if (m.visible()) m];

/// "+" shortcuts. Only what this person's roles may add.
List<(IconData, String, Color, Widget Function())> quickAddItems() => [
      if (Perms.canWrite(tReport)) (Icons.people_alt_rounded, 'Add report', const Color(0xFF2F6AE0), () => EntityEditScreen(spec: specReport)),
      if (Perms.canWrite(tVersion)) (Icons.receipt_long_rounded, 'Add version', const Color(0xFF2EA66B), () => EntityEditScreen(spec: specVersion, prefill: {'versionDate': dateStr(today())})),
      if (Perms.canWrite(tSchedule)) (Icons.inventory_2_rounded, 'Add distribution', const Color(0xFFF08A24), () => EntityEditScreen(spec: specSchedule, prefill: {'sendOn': dateStr(today())})),
      if (Perms.canWrite(tMetric)) (Icons.event_note_rounded, 'Add ratio / KPI', const Color(0xFF8B6CF0), () => EntityEditScreen(spec: specMetric)),
      if (Perms.canWrite(tSegment)) (Icons.assignment_rounded, 'Add segment result', const Color(0xFFE5484D), () => EntityEditScreen(spec: specSegment)),
      if (Perms.canWrite(tConsol)) (Icons.payments_rounded, 'Add consolidation line', const Color(0xFF0EA5C6), () => EntityEditScreen(spec: specConsol)),

    ];
