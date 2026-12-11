import 'package:flutter/material.dart';
import '../core/session.dart';
import '../core/shared.dart';
import '../core/theme.dart';
import '../core/ui.dart';

/// Admin Dashboard (`/dashboard`) — Live `/analytics/overview` + quick actions.
class AdminDashboardView extends StatefulWidget {
  final SessionStore session;
  const AdminDashboardView({super.key, required this.session});

  @override
  State<AdminDashboardView> createState() => _AdminDashboardViewState();
}

class _AdminDashboardViewState extends State<AdminDashboardView> {
  Map<String, dynamic>? _overview;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.session.api.get('/analytics/overview');
      if (res is Map) _overview = Map<String, dynamic>.from(res);
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final c = MgColors.of(context);
    final fees = _overview?['fees'] is Map ? Map<String, dynamic>.from(_overview!['fees'] as Map) : null;
    final trendRaw = (_overview?['attendanceTrend'] as List?) ?? const [];
    final trend = trendRaw
        .map((e) => (
              label: (e as Map)['date']?.toString() ?? '',
              value: ((e['pct'] as num?) ?? 0).toDouble(),
            ))
        .toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          PageHeader(
            title: 'Good day, ${s.userName.split(' ').first}',
            subtitle: '${s.tenantName} · ${s.activeCampus} · ${s.activeYear}',
            actions: [
              OutlinedButton.icon(
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 17),
                label: const Text('Admissions'),
                onPressed: () => s.navigate('/admissions'),
              ),
              FilledButton.icon(
                icon: const Icon(Icons.checklist_rtl_outlined, size: 17),
                label: Text('Action centre (${_overview?['pendingApprovals'] ?? 0})'),
                onPressed: () => s.navigate('/workflow'),
              ),
            ],
          ),
          if (_error != null) ...[
            ErrorBanner(_error!, onRetry: _load),
            const SizedBox(height: 12),
          ],
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            KpiGrid(children: [
              KpiTile(
                label: 'Active students',
                value: '${_overview?['students'] ?? '—'}',
                sub: 'Open applications: ${_overview?['openApplications'] ?? 0}',
                icon: Icons.school_outlined,
                onTap: () => s.navigate('/students'),
              ),
              KpiTile(
                label: 'Attendance today',
                value: _overview?['attendanceTodayPct'] != null ? '${_overview!['attendanceTodayPct']}%' : 'Unmarked',
                sub: 'Tap to mark or inspect',
                icon: Icons.fact_check_outlined,
                tone: 'success',
                onTap: () => s.navigate('/attendance'),
              ),
              KpiTile(
                label: 'Fee collected',
                value: fees != null ? formatInr(fees['collectedPaise'] as num?) : '—',
                sub: fees != null
                    ? 'Due: ${formatInr(fees['outstandingPaise'] as num?)} (${fees['collectedPct'] ?? 0}%)'
                    : 'View finance',
                icon: Icons.currency_rupee,
                tone: 'info',
                onTap: () => s.navigate('/finance'),
              ),
              KpiTile(
                label: 'Staff & approvals',
                value: '${_overview?['staff'] ?? '—'} staff',
                sub: '${_overview?['pendingApprovals'] ?? 0} approvals · ${_overview?['upcomingExams'] ?? 0} exams',
                icon: Icons.work_outline,
                tone: 'warning',
                onTap: () => s.navigate('/hr'),
              ),
            ]),
            const SizedBox(height: 16),
            LayoutBuilder(builder: (context, box) {
              final wide = box.maxWidth > 760;
              final attendanceCard = MgCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('14-Day Attendance Trend', style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                    const SizedBox(height: 4),
                    Text('Amber bars indicate days below 90% threshold', style: TextStyle(fontSize: 12, color: c.muted)),
                    const SizedBox(height: 14),
                    trend.isEmpty
                        ? Text('No recent attendance records yet.', style: TextStyle(color: c.muted))
                        : SimpleTrendSparkline(points: trend),
                  ],
                ),
              );
              final feeCard = MgCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Fee Collection Snapshot', style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                    const SizedBox(height: 12),
                    if (fees == null)
                      Text('Finance metrics require fees permission.', style: TextStyle(color: c.muted))
                    else
                      SimpleBarChart(
                        formatValue: (v) => formatInr(v),
                        items: [
                          (label: 'Billed', value: ((fees['billedPaise'] as num?) ?? 0).toDouble()),
                          (label: 'Collected', value: ((fees['collectedPaise'] as num?) ?? 0).toDouble()),
                          (label: 'Outstanding', value: ((fees['outstandingPaise'] as num?) ?? 0).toDouble()),
                        ],
                      ),
                  ],
                ),
              );
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: attendanceCard),
                    const SizedBox(width: 14),
                    Expanded(flex: 2, child: feeCard),
                  ],
                );
              }
              return Column(children: [attendanceCard, const SizedBox(height: 14), feeCard]);
            }),
            const SizedBox(height: 16),
            MgCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Quick Workspace Shortcuts', style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ('/students', 'Student directory', Icons.school_outlined),
                      ('/attendance', 'Mark attendance', Icons.fact_check_outlined),
                      ('/exams', 'Exams & marks', Icons.assignment_outlined),
                      ('/learning', 'LMS courses', Icons.cast_for_education_outlined),
                      ('/communication', 'Post notice', Icons.campaign_outlined),
                      ('/reports', 'Analytics reports', Icons.bar_chart_outlined),
                      ('/ai', 'Ask Mindgeek AI', Icons.auto_awesome_outlined),
                    ]
                        .map((item) => ActionChip(
                              avatar: Icon(item.$3, size: 16),
                              label: Text(item.$2),
                              onPressed: () => s.navigate(item.$1),
                            ))
                        .toList(),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Teacher Dashboard (`/teacher`) — Today's schedule, courses, student leave approvals, syllabus & substitute.
class TeacherDashboardView extends StatefulWidget {
  final SessionStore session;
  const TeacherDashboardView({super.key, required this.session});

  @override
  State<TeacherDashboardView> createState() => _TeacherDashboardViewState();
}

class _TeacherDashboardViewState extends State<TeacherDashboardView> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _periods = [];
  List<Map<String, dynamic>> _todayClasses = [];
  List<Map<String, dynamic>> _courses = [];
  List<Map<String, dynamic>> _studentLeaves = [];
  List<Map<String, dynamic>> _balances = [];
  int _unreadThreads = 0;
  final List<String> _subRequests = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = widget.session.api;
    final weekday = DateTime.now().weekday; // 1=Mon .. 7=Sun
    try {
      final results = await Future.wait([
        api.get('/periods').catchError((_) => const []),
        api.get('/timetable/me').catchError((_) => const []),
        api.get('/courses').catchError((_) => const []),
        api.get('/student-leave').catchError((_) => const []),
        api.get('/threads').catchError((_) => const []),
        api.get('/me/employee').catchError((_) => null),
      ]);
      _periods = _toList(results[0]);
      final tt = _toList(results[1]);
      final targetDay = weekday <= 6 ? weekday : 1;
      _todayClasses = tt.where((e) => e['day'] == targetDay).toList()
        ..sort((a, b) => ((a['period'] as num?) ?? 0).compareTo((b['period'] as num?) ?? 0));
      _courses = _toList(results[2]);
      _studentLeaves = _toList(results[3]).where((l) => l['status'] == 'pending').toList();
      _unreadThreads = _toList(results[4]).where((t) => ((t['unread'] as num?) ?? 0) > 0).length;
      if (results[5] is Map) {
        _balances = _toList((results[5] as Map)['balances']);
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openSubSheet() {
    final dateCtrl = TextEditingController(text: todayIso());
    final periodsCtrl = TextEditingController(text: 'Period 2, Period 4');
    final reasonCtrl = TextEditingController();
    showFormSheet<void>(
      context,
      title: 'Request substitute teacher',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: dateCtrl, decoration: const InputDecoration(labelText: 'Date (YYYY-MM-DD)')),
          const SizedBox(height: 12),
          TextField(controller: periodsCtrl, decoration: const InputDecoration(labelText: 'Periods')),
          const SizedBox(height: 12),
          TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Reason / handover note')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              setState(() => _subRequests.add('${dateCtrl.text} (${periodsCtrl.text})'));
              Navigator.pop(ctx);
              showToast(context, 'Substitute request logged for coordinator');
            },
            child: const Text('Submit request'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final c = MgColors.of(context);
    final toGrade = _courses.fold<int>(0, (a, b) => a + (((b['toGrade'] as num?) ?? 0).toInt()));
    final leaveRem = _balances.fold<int>(0, (a, b) => a + (((b['remaining'] as num?) ?? 0).toInt()));

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          PageHeader(
            title: 'My day · ${s.userName}',
            subtitle: '${s.tenantName} · ${todayIso()}',
            actions: [
              OutlinedButton.icon(
                icon: const Icon(Icons.swap_horiz, size: 17),
                label: const Text('Request substitute'),
                onPressed: _openSubSheet,
              ),
              FilledButton.icon(
                icon: const Icon(Icons.fact_check_outlined, size: 17),
                label: const Text('Mark attendance'),
                onPressed: () => s.navigate('/attendance'),
              ),
            ],
          ),
          if (_error != null) ErrorBanner(_error!, onRetry: _load),
          if (_loading)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else ...[
            KpiGrid(children: [
              KpiTile(
                label: "Today's classes",
                value: '${_todayClasses.length}',
                sub: 'View full timetable',
                icon: Icons.schedule_outlined,
                onTap: () => s.navigate('/timetable'),
              ),
              KpiTile(
                label: 'Submissions to grade',
                value: '$toGrade',
                sub: '${_courses.length} active courses',
                icon: Icons.cast_for_education_outlined,
                tone: toGrade > 0 ? 'warning' : 'success',
                onTap: () => s.navigate('/learning'),
              ),
              KpiTile(
                label: 'Unread messages',
                value: '$_unreadThreads',
                sub: 'Parent & staff threads',
                icon: Icons.forum_outlined,
                tone: 'info',
                onTap: () => s.navigate('/communication'),
              ),
              KpiTile(
                label: 'Leave remaining',
                value: '$leaveRem days',
                sub: _subRequests.isEmpty ? 'My leave & payslips' : '${_subRequests.length} substitute req',
                icon: Icons.account_balance_wallet_outlined,
                onTap: () => s.navigate('/me'),
              ),
            ]),
            const SizedBox(height: 16),
            MgCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Today's Teaching Schedule", style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                  const SizedBox(height: 10),
                  if (_todayClasses.isEmpty)
                    Text('No periods scheduled for today.', style: TextStyle(color: c.muted))
                  else
                    ..._todayClasses.map((slot) {
                      final pIdx = slot['period'];
                      final pMeta = _periods.firstWhere((p) => p['index'] == pIdx, orElse: () => const {});
                      final time = pMeta.isNotEmpty ? '${pMeta['startsAt']}–${pMeta['endsAt']}' : 'Period $pIdx';
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: StatusBadge('P$pIdx', tone: 'primary'),
                        title: Text('${slot['subjectName'] ?? slot['subjectCode']} · Class ${slot['sectionLabel'] ?? ''}'),
                        subtitle: Text(time),
                        trailing: TextButton(
                          onPressed: () => s.navigate('/learning'),
                          child: const Text('Classroom'),
                        ),
                      );
                    }),
                ],
              ),
            ),
            const SizedBox(height: 16),
            MgCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Pending Student Leave Requests (${_studentLeaves.length})',
                      style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                  const SizedBox(height: 8),
                  if (_studentLeaves.isEmpty)
                    Text('All student leave requests are up to date.', style: TextStyle(color: c.muted))
                  else
                    ..._studentLeaves.map((l) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('${l['studentName']} (${l['sectionLabel']})'),
                          subtitle: Text('${l['from']} to ${l['to']} · ${l['reason']}'),
                          trailing: Wrap(
                            spacing: 6,
                            children: [
                              OutlinedButton(
                                onPressed: () => _decideStudentLeave(l['id'].toString(), false),
                                child: const Text('Decline'),
                              ),
                              FilledButton(
                                onPressed: () => _decideStudentLeave(l['id'].toString(), true),
                                child: const Text('Approve'),
                              ),
                            ],
                          ),
                        )),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _decideStudentLeave(String id, bool approve) async {
    try {
      await widget.session.api.post('/student-leave/$id/decide', body: {'approve': approve});
      showToast(context, approve ? 'Student leave approved' : 'Student leave declined');
      _load();
    } catch (e) {
      showToast(context, e.toString(), error: true);
    }
  }
}

/// Parent Dashboard (`/parent`) — Child switcher, attendance, fees + Pay now, results, homework, student leave & PTM.
class ParentDashboardView extends StatefulWidget {
  final SessionStore session;
  const ParentDashboardView({super.key, required this.session});

  @override
  State<ParentDashboardView> createState() => _ParentDashboardViewState();
}

class _ParentDashboardViewState extends State<ParentDashboardView> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _children = [];
  String? _childId;
  Map<String, dynamic>? _attendance;
  List<Map<String, dynamic>> _results = [];
  List<Map<String, dynamic>> _invoices = [];
  List<Map<String, dynamic>> _assignments = [];
  List<Map<String, dynamic>> _announcements = [];
  List<Map<String, dynamic>> _leaves = [];
  String? _bookedPtmSlot;

  @override
  void initState() {
    super.initState();
    _loadChildren();
  }

  Future<void> _loadChildren() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.session.api.get('/students');
      _children = _toList(page is Map ? page['items'] : const []);
      if (_children.isNotEmpty) {
        _childId ??= _children.first['id'].toString();
        await _loadChildData(_childId!);
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadChildData(String studentId) async {
    final api = widget.session.api;
    final res = await Future.wait([
      api.get('/students/$studentId/attendance').catchError((_) => null),
      api.get('/students/$studentId/results').catchError((_) => const []),
      api.get('/fees/invoices', query: {'studentId': studentId}).catchError((_) => const []),
      api.get('/students/$studentId/assignments').catchError((_) => const []),
      api.get('/announcements').catchError((_) => const []),
      api.get('/student-leave').catchError((_) => const []),
    ]);
    _attendance = res[0] is Map ? Map<String, dynamic>.from(res[0] as Map) : null;
    _results = _toList(res[1]);
    _invoices = _toList(res[2]);
    _assignments = _toList(res[3]);
    _announcements = _toList(res[4]);
    _leaves = _toList(res[5]).where((l) => l['studentId'] == studentId).toList();
  }

  void _openLeaveRequest() {
    if (_childId == null) return;
    final fromCtrl = TextEditingController(text: todayIso());
    final toCtrl = TextEditingController(text: todayIso());
    final reasonCtrl = TextEditingController();
    showFormSheet<void>(
      context,
      title: 'Notify absence / request student leave',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: fromCtrl,
            readOnly: true,
            decoration: const InputDecoration(labelText: 'From date', suffixIcon: Icon(Icons.calendar_today, size: 17)),
            onTap: () async {
              final d = await pickDateIso(ctx, fromCtrl.text);
              if (d != null) fromCtrl.text = d;
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: toCtrl,
            readOnly: true,
            decoration: const InputDecoration(labelText: 'To date', suffixIcon: Icon(Icons.calendar_today, size: 17)),
            onTap: () async {
              final d = await pickDateIso(ctx, toCtrl.text);
              if (d != null) toCtrl.text = d;
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: reasonCtrl,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Reason (3–500 chars)'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                await widget.session.api.post('/student-leave', body: {
                  'studentId': _childId,
                  'from': fromCtrl.text,
                  'to': toCtrl.text,
                  'reason': reasonCtrl.text.trim(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                showToast(context, 'Leave request sent to class teacher');
                _loadChildren();
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: const Text('Submit leave notice'),
          ),
        ],
      ),
    );
  }

  void _openPtmSheet() {
    const slots = ['09:00 AM', '09:30 AM', '10:15 AM', '11:00 AM', '02:00 PM'];
    showFormSheet<void>(
      context,
      title: 'Book Parent-Teacher Meeting (PTM)',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Select a 15-minute slot with the class teacher this Saturday:'),
          const SizedBox(height: 12),
          ...slots.map((slot) => ListTile(
                title: Text(slot),
                trailing: _bookedPtmSlot == slot
                    ? const StatusBadge('Booked', tone: 'success')
                    : OutlinedButton(
                        onPressed: () {
                          setState(() => _bookedPtmSlot = slot);
                          Navigator.pop(ctx);
                          showToast(context, 'PTM booked for $slot');
                        },
                        child: const Text('Book'),
                      ),
              )),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final c = MgColors.of(context);
    final dueInvoices = _invoices.where((i) => ((i['balancePaise'] as num?) ?? 0) > 0 && i['status'] != 'cancelled').toList();
    final totalDue = dueInvoices.fold<int>(0, (a, b) => a + ((b['balancePaise'] as num?) ?? 0).round());
    final latestResult = _results.isNotEmpty ? _results.first : null;

    return RefreshIndicator(
      onRefresh: _loadChildren,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          PageHeader(
            title: 'Parent Home',
            subtitle: s.tenantName,
            actions: [
              OutlinedButton.icon(
                icon: const Icon(Icons.event_available_outlined, size: 17),
                label: Text(_bookedPtmSlot != null ? 'PTM: $_bookedPtmSlot' : 'Book PTM'),
                onPressed: _openPtmSheet,
              ),
              FilledButton.icon(
                icon: const Icon(Icons.sick_outlined, size: 17),
                label: const Text('Request leave'),
                onPressed: _openLeaveRequest,
              ),
            ],
          ),
          if (_children.length > 1) ...[
            Wrap(
              spacing: 8,
              children: _children.map((ch) {
                final id = ch['id'].toString();
                return ChoiceChip(
                  label: Text('${ch['name']} (${(ch['section'] as Map?)?['label'] ?? ''})'),
                  selected: _childId == id,
                  onSelected: (_) async {
                    setState(() {
                      _childId = id;
                      _loading = true;
                    });
                    await _loadChildData(id);
                    if (mounted) setState(() => _loading = false);
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
          ],
          if (_error != null) ErrorBanner(_error!, onRetry: _loadChildren),
          if (_loading)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else if (_children.isEmpty)
            const EmptyState(title: 'No linked student records', subtitle: 'Ask the school office to link your guardian account.')
          else ...[
            KpiGrid(children: [
              KpiTile(
                label: 'Attendance',
                value: _attendance?['pct'] != null ? '${_attendance!['pct']}%' : '—',
                sub: '${_attendance?['present'] ?? 0}/${_attendance?['days'] ?? 0} days present',
                icon: Icons.fact_check_outlined,
                tone: 'success',
                onTap: () => s.navigate('/students/$_childId'),
              ),
              KpiTile(
                label: 'Latest exam',
                value: latestResult != null ? '${latestResult['totalPct'] ?? '—'}% (${latestResult['grade'] ?? '-'})' : 'No results',
                sub: latestResult?['examName']?.toString() ?? 'Published exams appear here',
                icon: Icons.emoji_events_outlined,
                onTap: () => s.navigate('/students/$_childId'),
              ),
              KpiTile(
                label: 'Fees due',
                value: formatInr(totalDue),
                sub: '${dueInvoices.length} open invoice(s)',
                icon: Icons.currency_rupee,
                tone: totalDue > 0 ? 'warning' : 'success',
                onTap: () => s.navigate('/finance'),
              ),
              KpiTile(
                label: 'Assignments',
                value: '${_assignments.length}',
                sub: 'Tap to view classroom',
                icon: Icons.cast_for_education_outlined,
                tone: 'info',
                onTap: () => s.navigate('/learning'),
              ),
            ]),
            if (dueInvoices.isNotEmpty) ...[
              const SizedBox(height: 16),
              MgCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Open Fee Invoices', style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                    const SizedBox(height: 8),
                    ...dueInvoices.map((inv) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('${inv['label']} · ${inv['number']}'),
                          subtitle: Text('Due ${inv['dueOn']} · Balance ${formatInr(inv['balancePaise'] as num?)}'),
                          trailing: FilledButton(
                            onPressed: () async {
                              try {
                                await s.api.post('/fees/invoices/${inv['id']}/simulate-online-payment');
                                showToast(context, 'Online UPI payment completed!');
                                _loadChildren();
                              } catch (e) {
                                showToast(context, e.toString(), error: true);
                              }
                            },
                            child: const Text('Pay now'),
                          ),
                        )),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            MgCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Recent Announcements & Leave Notices', style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                  const SizedBox(height: 8),
                  ..._announcements.take(3).map((a) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.campaign_outlined, color: c.primary),
                        title: Text(a['title']?.toString() ?? ''),
                        subtitle: Text(a['body']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
                      )),
                  if (_leaves.isNotEmpty) ...[
                    const Divider(),
                    ..._leaves.take(3).map((l) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('Leave: ${l['from']} → ${l['to']}'),
                          subtitle: Text(l['reason']?.toString() ?? ''),
                          trailing: StatusBadge(l['status']?.toString() ?? 'pending'),
                        )),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Student Dashboard (`/student`) — Today's timetable, assignments, exam grades, attendance & study planner.
class StudentDashboardView extends StatefulWidget {
  final SessionStore session;
  const StudentDashboardView({super.key, required this.session});

  @override
  State<StudentDashboardView> createState() => _StudentDashboardViewState();
}

class _StudentDashboardViewState extends State<StudentDashboardView> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _student;
  Map<String, dynamic>? _attendance;
  List<Map<String, dynamic>> _todayClasses = [];
  List<Map<String, dynamic>> _assignments = [];
  List<Map<String, dynamic>> _results = [];
  List<Map<String, dynamic>> _upcomingExams = [];
  final List<({String title, bool done})> _todos = [
    (title: 'Revise quadratic equations chapter', done: false),
    (title: 'Complete lab observation notebook', done: true),
  ];
  final _todoCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _todoCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = widget.session.api;
    try {
      final page = await api.get('/students');
      final items = _toList(page is Map ? page['items'] : const []);
      if (items.isNotEmpty) {
        _student = items.first;
        final sid = _student!['id'].toString();
        final secId = (_student!['section'] as Map?)?['id']?.toString();
        final weekday = DateTime.now().weekday <= 6 ? DateTime.now().weekday : 1;
        final res = await Future.wait([
          api.get('/students/$sid/attendance').catchError((_) => null),
          api.get('/students/$sid/assignments').catchError((_) => const []),
          api.get('/students/$sid/results').catchError((_) => const []),
          api.get('/students/$sid/upcoming-exams').catchError((_) => const []),
          secId != null ? api.get('/timetable/sections/$secId').catchError((_) => const []) : Future.value(const []),
        ]);
        _attendance = res[0] is Map ? Map<String, dynamic>.from(res[0] as Map) : null;
        _assignments = _toList(res[1]);
        _results = _toList(res[2]);
        _upcomingExams = _toList(res[3]);
        _todayClasses = _toList(res[4]).where((e) => e['day'] == weekday).toList()
          ..sort((a, b) => ((a['period'] as num?) ?? 0).compareTo((b['period'] as num?) ?? 0));
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final c = MgColors.of(context);
    final openHw = _assignments.where((a) {
      final st = (a['mine'] as Map?)?['status'];
      return st == null || st == 'missing';
    }).toList();
    final latest = _results.isNotEmpty ? _results.first : null;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          PageHeader(
            title: 'Welcome, ${s.userName.split(' ').first}',
            subtitle: _student != null
                ? 'Class ${(_student!['section'] as Map?)?['label'] ?? '-'} · Roll ${_student!['rollNo'] ?? '-'}'
                : s.tenantName,
            actions: [
              FilledButton.icon(
                icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                label: const Text('Ask AI Tutor'),
                onPressed: () => s.navigate('/ai'),
              ),
            ],
          ),
          if (_error != null) ErrorBanner(_error!, onRetry: _load),
          if (_loading)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else ...[
            KpiGrid(children: [
              KpiTile(
                label: 'Attendance',
                value: _attendance?['pct'] != null ? '${_attendance!['pct']}%' : '—',
                sub: '${_attendance?['present'] ?? 0} days present',
                icon: Icons.fact_check_outlined,
                tone: 'success',
              ),
              KpiTile(
                label: 'Due homework',
                value: '${openHw.length}',
                sub: '${_assignments.length} total assignments',
                icon: Icons.assignment_late_outlined,
                tone: openHw.isNotEmpty ? 'warning' : 'success',
                onTap: () => s.navigate('/learning'),
              ),
              KpiTile(
                label: 'Latest result',
                value: latest != null ? '${latest['grade'] ?? '-'} (${latest['totalPct'] ?? '-'}%)' : '—',
                sub: latest?['examName']?.toString() ?? 'No published exam yet',
                icon: Icons.workspace_premium_outlined,
              ),
              KpiTile(
                label: 'Upcoming papers',
                value: '${_upcomingExams.length}',
                sub: _upcomingExams.isNotEmpty ? '${_upcomingExams.first['subjectName']} next' : 'All clear',
                icon: Icons.event_note_outlined,
                tone: 'info',
              ),
            ]),
            const SizedBox(height: 16),
            MgCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Today's Classes", style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                  const SizedBox(height: 8),
                  if (_todayClasses.isEmpty)
                    Text('No classes scheduled today.', style: TextStyle(color: c.muted))
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _todayClasses
                          .map((cl) => Chip(
                                avatar: CircleAvatar(
                                  backgroundColor: c.primarySoft,
                                  child: Text('${cl['period']}', style: TextStyle(fontSize: 11, color: c.primaryFill)),
                                ),
                                label: Text('${cl['subjectName'] ?? cl['subjectCode']}'),
                              ))
                          .toList(),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            MgCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Study Planner', style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _todoCtrl,
                          decoration: const InputDecoration(hintText: 'Add a study goal...'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () {
                          if (_todoCtrl.text.trim().isNotEmpty) {
                            setState(() {
                              _todos.insert(0, (title: _todoCtrl.text.trim(), done: false));
                              _todoCtrl.clear();
                            });
                          }
                        },
                        child: const Text('Add'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ..._todos.asMap().entries.map((entry) => CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: entry.value.done,
                        title: Text(
                          entry.value.title,
                          style: TextStyle(
                            decoration: entry.value.done ? TextDecoration.lineThrough : null,
                          ),
                        ),
                        secondary: IconButton(
                          icon: const Icon(Icons.close, size: 17),
                          onPressed: () => setState(() => _todos.removeAt(entry.key)),
                        ),
                        onChanged: (v) => setState(() {
                          _todos[entry.key] = (title: entry.value.title, done: v == true);
                        }),
                      )),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

List<Map<String, dynamic>> _toList(dynamic raw) {
  if (raw is List) {
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }
  return const [];
}
