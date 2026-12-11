import 'package:flutter/material.dart';
import '../core/nav.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import 'academics_timetable_screen.dart';
import 'attendance_exams_lms_screen.dart';
import 'dashboards_screen.dart';
import 'finance_hr_me_screen.dart';
import 'operations_screen.dart';
import 'students_admissions_screen.dart';
import 'workspace_admin_screen.dart';

class ShellScreen extends StatefulWidget {
  final SessionStore session;
  const ShellScreen({super.key, required this.session});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  final List<({String title, String time, bool unread})> _notifications = [
    (title: 'Term II fee collection crossed 82%', time: '12m ago', unread: true),
    (title: '3 student leave requests awaiting class teacher review', time: '1h ago', unread: true),
    (title: 'Grade X Mathematics marks sheet submitted', time: '3h ago', unread: false),
  ];

  void _openSearchCommand() {
    final s = widget.session;
    final qCtrl = TextEditingController();
    var results = <Map<String, dynamic>>[];
    final navItems = flatNavFor(s.role);

    showFormSheet<void>(
      context,
      title: 'Quick Search & Navigation',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: qCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Search students or jump to a module...',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) async {
                setModal(() {});
                if (v.trim().length >= 2 && s.can('students:view')) {
                  try {
                    final page = await s.api.get('/students', query: {'q': v.trim(), 'pageSize': 6});
                    if (page is Map && page['items'] is List) {
                      setModal(() {
                        results = (page['items'] as List)
                            .whereType<Map>()
                            .map((e) => Map<String, dynamic>.from(e))
                            .toList();
                      });
                    }
                  } catch (_) {}
                } else {
                  setModal(() => results = []);
                }
              },
            ),
            const SizedBox(height: 12),
            if (results.isNotEmpty) ...[
              const Text('Students', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ...results.map((st) => ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: Text('${st['name']} (${st['admissionNo']})'),
                    subtitle: Text('Class ${(st['section'] as Map?)?['label'] ?? '—'}'),
                    onTap: () {
                      Navigator.pop(ctx);
                      s.navigate('/students/${st['id']}');
                    },
                  )),
              const Divider(),
            ],
            const Text('Modules', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ...navItems
                .where((i) => qCtrl.text.trim().isEmpty || i.label.toLowerCase().contains(qCtrl.text.trim().toLowerCase()))
                .map((i) => ListTile(
                      leading: Icon(i.icon, size: 20),
                      title: Text(i.label),
                      onTap: () {
                        Navigator.pop(ctx);
                        s.navigate(i.path);
                      },
                    )),
          ],
        ),
      ),
    );
  }

  void _openNotifications() {
    showFormSheet<void>(
      context,
      title: 'Notifications',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  setState(() {
                    for (var i = 0; i < _notifications.length; i++) {
                      _notifications[i] = (
                        title: _notifications[i].title,
                        time: _notifications[i].time,
                        unread: false,
                      );
                    }
                  });
                  setModal(() {});
                },
                child: const Text('Mark all read'),
              ),
            ),
            ..._notifications.map((n) => ListTile(
                  leading: Icon(
                    n.unread ? Icons.notifications_active_outlined : Icons.notifications_none,
                    color: n.unread ? MgColors.of(ctx).primary : null,
                  ),
                  title: Text(n.title),
                  subtitle: Text(n.time),
                )),
          ],
        ),
      ),
    );
  }

  Widget _buildActivePage(SessionStore s) {
    final path = roleCanVisit(s.role, s.currentPath) ? s.currentPath : s.homePath;
    return switch (path) {
      '/dashboard' => AdminDashboardView(key: const ValueKey('dashboard'), session: s),
      '/teacher' => TeacherDashboardView(key: const ValueKey('teacher'), session: s),
      '/parent' => ParentDashboardView(key: const ValueKey('parent'), session: s),
      '/student' => StudentDashboardView(key: const ValueKey('student'), session: s),
      '/academics' => AcademicsView(key: const ValueKey('academics'), session: s),
      '/timetable' => TimetableView(key: const ValueKey('timetable'), session: s),
      '/students' => StudentsView(key: ValueKey('students-${s.selectedStudentId}'), session: s),
      '/admissions' => AdmissionsView(key: const ValueKey('admissions'), session: s),
      '/attendance' => AttendanceView(key: const ValueKey('attendance'), session: s),
      '/exams' => ExamsView(key: const ValueKey('exams'), session: s),
      '/learning' => LmsView(key: const ValueKey('learning'), session: s),
      '/finance' => FinanceView(key: const ValueKey('finance'), session: s),
      '/hr' => HrView(key: const ValueKey('hr'), session: s),
      '/me' => MeView(key: const ValueKey('me'), session: s),
      '/library' => LibraryView(key: const ValueKey('library'), session: s),
      '/transport' => TransportView(key: const ValueKey('transport'), session: s),
      '/hostel' => HostelView(key: const ValueKey('hostel'), session: s),
      '/inventory' => InventoryView(key: const ValueKey('inventory'), session: s),
      '/communication' => CommunicationView(key: const ValueKey('communication'), session: s),
      '/workflow' => WorkflowView(key: const ValueKey('workflow'), session: s),
      '/reports' => ReportsView(key: const ValueKey('reports'), session: s),
      '/events' => EventsView(key: const ValueKey('events'), session: s),
      '/ai' => AiView(key: const ValueKey('ai'), session: s),
      '/settings' => SettingsView(key: const ValueKey('settings'), session: s),
      '/saas' => SaasView(key: const ValueKey('saas'), session: s),
      _ => AdminDashboardView(session: s),
    };
  }

  Widget _buildSidebarContent(BuildContext context, {required bool closeOnTap}) {
    final s = widget.session;
    final c = MgColors.of(context);
    final groups = kRoleNav[s.role] ?? kRoleNav['admin']!;
    final activePath = roleCanVisit(s.role, s.currentPath) ? s.currentPath : s.homePath;

    return Container(
      color: c.surface,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: c.primaryFill,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      'M',
                      style: TextStyle(color: c.onPrimary, fontWeight: FontWeight.w800, fontSize: 17),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.tenantName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: c.text),
                        ),
                        Text(
                          s.roleTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: c.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (s.portals.length > 1)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                child: Wrap(
                  spacing: 6,
                  children: s.portals
                      .map((p) => ChoiceChip(
                            label: Text(SessionStore.titleFor(p), style: const TextStyle(fontSize: 11.5)),
                            selected: s.role == p,
                            onSelected: (_) {
                              s.switchRole(p);
                              if (closeOnTap) Navigator.pop(context);
                            },
                          ))
                      .toList(),
                ),
              ),
            const Divider(height: 12),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
                  for (final g in groups) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
                      child: Text(
                        g.label.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: c.subtle,
                        ),
                      ),
                    ),
                    ...g.items.map((item) {
                      final selected = activePath == item.path;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 1.5),
                        child: Material(
                          color: selected ? c.primarySoft : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              s.navigate(item.path);
                              if (closeOnTap) Navigator.pop(context);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                              child: Row(
                                children: [
                                  Icon(
                                    item.icon,
                                    size: 18,
                                    color: selected ? c.primaryFill : c.muted,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      item.label,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                        color: selected ? c.primaryFill : c.text,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              dense: true,
              leading: CircleAvatar(
                radius: 15,
                backgroundColor: c.primarySoft,
                child: Text(s.initials, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c.primaryFill)),
              ),
              title: Text(s.userName, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(s.userEmail, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
              trailing: IconButton(
                tooltip: 'Sign out',
                icon: const Icon(Icons.logout, size: 18),
                onPressed: () => s.logout(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final c = MgColors.of(context);
    final wide = MediaQuery.of(context).size.width >= 900;
    final unreadCount = _notifications.where((n) => n.unread).length;
    final flatItems = flatNavFor(s.role);
    final activePath = roleCanVisit(s.role, s.currentPath) ? s.currentPath : s.homePath;
    final activeTitle = flatItems.where((i) => i.path == activePath).firstOrNull?.label ?? 'Mindgeek';

    final topBar = AppBar(
      title: Text(activeTitle, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      actions: [
        if (!s.isPlatformAdmin && s.campuses.length > 1)
          PopupMenuButton<String>(
            tooltip: 'Switch campus',
            onSelected: s.selectCampus,
            itemBuilder: (_) => s.campuses
                .map((cp) => PopupMenuItem(
                      value: cp['name'].toString(),
                      child: Text(cp['name'].toString()),
                    ))
                .toList(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Chip(label: Text(s.activeCampus, style: const TextStyle(fontSize: 11.5))),
            ),
          ),
        if (!s.isPlatformAdmin && s.academicYears.isNotEmpty)
          PopupMenuButton<Map<String, dynamic>>(
            tooltip: 'Academic year',
            onSelected: (yr) => s.selectAcademicYear(yr['name'].toString(), yr['id']?.toString()),
            itemBuilder: (_) => s.academicYears
                .map((yr) => PopupMenuItem(
                      value: yr,
                      child: Text(yr['name'].toString()),
                    ))
                .toList(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Chip(label: Text(s.activeYear, style: const TextStyle(fontSize: 11.5))),
            ),
          ),
        IconButton(
          tooltip: 'Quick search',
          icon: const Icon(Icons.search),
          onPressed: _openSearchCommand,
        ),
        IconButton(
          tooltip: 'Notifications',
          icon: Badge(
            isLabelVisible: unreadCount > 0,
            label: Text('$unreadCount'),
            child: const Icon(Icons.notifications_outlined),
          ),
          onPressed: _openNotifications,
        ),
        IconButton(
          tooltip: 'Toggle dark mode',
          icon: Icon(
            Theme.of(context).brightness == Brightness.dark
                ? Icons.light_mode_outlined
                : Icons.dark_mode_outlined,
          ),
          onPressed: () {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            s.setThemeMode(isDark ? ThemeMode.light : ThemeMode.dark);
          },
        ),
        const SizedBox(width: 6),
      ],
    );

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            SizedBox(
              width: 248,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(right: BorderSide(color: c.border)),
                ),
                child: _buildSidebarContent(context, closeOnTap: false),
              ),
            ),
            Expanded(
              child: Scaffold(
                appBar: topBar,
                body: _buildActivePage(s),
              ),
            ),
          ],
        ),
      );
    }

    final bottomItems = flatItems.take(4).toList();
    final bottomIndex = bottomItems.indexWhere((i) => i.path == activePath);

    return Scaffold(
      appBar: topBar,
      drawer: Drawer(child: _buildSidebarContent(context, closeOnTap: true)),
      body: _buildActivePage(s),
      bottomNavigationBar: bottomItems.length >= 2
          ? NavigationBar(
              selectedIndex: bottomIndex >= 0 ? bottomIndex : 0,
              onDestinationSelected: (idx) => s.navigate(bottomItems[idx].path),
              destinations: bottomItems
                  .map((i) => NavigationDestination(icon: Icon(i.icon), label: i.label))
                  .toList(),
            )
          : null,
    );
  }
}
