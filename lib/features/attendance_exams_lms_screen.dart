import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/session.dart';
import '../core/shared.dart';
import '../core/theme.dart';
import '../core/ui.dart';

/// Attendance (`/attendance`) — Mark Roll, Section Reports & Trend, Staff shortcut.
class AttendanceView extends StatefulWidget {
  final SessionStore session;
  const AttendanceView({super.key, required this.session});

  @override
  State<AttendanceView> createState() => _AttendanceViewState();
}

class _AttendanceViewState extends State<AttendanceView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _sections = [];
  String? _sectionId;
  String _date = todayIso();
  Map<String, dynamic>? _sheet;
  final Map<String, Map<String, String>> _drafts = {}; // "$secId|$date" -> {studentId: status}
  bool _notifyParents = true;

  String _from = DateTime.now().subtract(const Duration(days: 14)).toIso8601String().substring(0, 10);
  String _to = todayIso();
  bool _below90Only = false;
  List<Map<String, dynamic>> _summary = [];
  List<({String label, double value})> _trend = [];

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  String get _draftKey => '$_sectionId|$_date';

  Future<void> _init() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _sections = _list(await widget.session.api.get('/sections'));
      if (_sections.isNotEmpty) {
        _sectionId ??= _sections.first['id'].toString();
        await Future.wait([_loadSheet(), _loadReports()]);
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadSheet() async {
    if (_sectionId == null) return;
    final res = await widget.session.api.get('/attendance/sheet', query: {
      'sectionId': _sectionId,
      'date': _date,
    });
    if (res is Map) {
      _sheet = Map<String, dynamic>.from(res);
      if (!_drafts.containsKey(_draftKey)) {
        final map = <String, String>{};
        for (final r in _list(_sheet!['rows'])) {
          if (r['status'] != null) map[r['studentId'].toString()] = r['status'].toString();
        }
        _drafts[_draftKey] = map;
      }
    }
  }

  Future<void> _loadReports() async {
    final api = widget.session.api;
    final res = await Future.wait([
      api.get('/attendance/summary', query: {'from': _from, 'to': _to}).catchError((_) => const []),
      api
          .get('/attendance/trend', query: {
            'from': _from,
            'to': _to,
            if (widget.session.role == 'teacher') 'sectionId': _sectionId,
          })
          .catchError((_) => const []),
    ]);
    _summary = _list(res[0]);
    _trend = _list(res[1])
        .where((e) => e['pct'] != null)
        .map((e) => (label: e['date'].toString(), value: (e['pct'] as num).toDouble()))
        .toList();
  }

  Future<void> _saveSheet() async {
    if (_sectionId == null || _sheet == null) return;
    final draft = _drafts[_draftKey] ?? {};
    final rows = _list(_sheet!['rows']);
    final records = rows
        .map((r) => {
              'studentId': r['studentId'],
              'status': draft[r['studentId'].toString()] ?? 'present',
            })
        .toList();
    try {
      final res = await widget.session.api.put('/attendance/sheet', body: {
        'sectionId': _sectionId,
        'date': _date,
        'records': records,
      });
      if (res is Map) _sheet = Map<String, dynamic>.from(res);
      final absentCount = records.where((r) => r['status'] == 'absent').length;
      showToast(
        context,
        _notifyParents && absentCount > 0
            ? 'Attendance saved · Absence alert queued for $absentCount guardian(s)'
            : 'Attendance saved',
      );
      _loadReports();
      setState(() {});
    } catch (e) {
      showToast(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return Column(
      children: [
        TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Mark Roll'),
            Tab(text: 'Reports & Trend'),
            Tab(text: 'Staff Attendance'),
          ],
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  controller: _tabs,
                  children: [
                    _buildMarkTab(),
                    _buildReportsTab(),
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: EmptyState(
                        icon: Icons.badge_outlined,
                        title: 'Staff Attendance lives in HR & Payroll',
                        subtitle: 'Mark daily staff attendance and view approved leaves in the HR module.',
                        action: s.role == 'admin'
                            ? FilledButton(
                                onPressed: () => s.navigate('/hr'),
                                child: const Text('Open HR Attendance'),
                              )
                            : null,
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildMarkTab() {
    final rows = _list(_sheet?['rows']);
    final draft = _drafts[_draftKey] ?? {};

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'Daily Attendance',
          subtitle: _sheet?['marked'] == true ? 'Marked for $_date' : 'Not yet saved for $_date',
          actions: [
            OutlinedButton(
              onPressed: () {
                final map = <String, String>{};
                for (final r in rows) {
                  map[r['studentId'].toString()] = 'present';
                }
                setState(() => _drafts[_draftKey] = map);
              },
              child: const Text('Mark all present'),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.check, size: 17),
              label: const Text('Save attendance'),
              onPressed: rows.isEmpty ? null : _saveSheet,
            ),
          ],
        ),
        if (_error != null) ErrorBanner(_error!, onRetry: _init),
        Row(
          children: [
            if (_sections.isNotEmpty)
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _sectionId,
                  decoration: const InputDecoration(labelText: 'Class Section'),
                  items: _sections
                      .map((sec) => DropdownMenuItem(
                          value: sec['id'].toString(), child: Text('Class ${sec['label']}')))
                      .toList(),
                  onChanged: (v) async {
                    setState(() {
                      _sectionId = v;
                      _loading = true;
                    });
                    await _loadSheet();
                    if (mounted) setState(() => _loading = false);
                  },
                ),
              ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today, size: 16),
                label: Text('Date: $_date'),
                onPressed: () async {
                  final d = await pickDateIso(context, _date);
                  if (d != null) {
                    setState(() {
                      _date = d;
                      _loading = true;
                    });
                    await _loadSheet();
                    if (mounted) setState(() => _loading = false);
                  }
                },
              ),
            ),
          ],
        ),
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          value: _notifyParents,
          title: const Text('Notify parents of absent students on save'),
          onChanged: (v) => setState(() => _notifyParents = v == true),
        ),
        const SizedBox(height: 8),
        if (rows.isEmpty)
          const EmptyState(title: 'No students enrolled in this section')
        else
          MgCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: rows.map((r) {
                final sid = r['studentId'].toString();
                final cur = draft[sid] ?? 'present';
                return ListTile(
                  title: Text('${r['rollNo'] ?? '-'}. ${r['name']}'),
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      for (final opt in [
                        ('present', 'P'),
                        ('absent', 'A'),
                        ('late', 'L'),
                        ('half_day', 'H'),
                        ('excused', 'E'),
                      ])
                        ChoiceChip(
                          label: Text(opt.$2),
                          selected: cur == opt.$1,
                          onSelected: (_) {
                            setState(() {
                              final m = Map<String, String>.from(_drafts[_draftKey] ?? {});
                              m[sid] = opt.$1;
                              _drafts[_draftKey] = m;
                            });
                          },
                        ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildReportsTab() {
    final filtered = _below90Only
        ? _summary.where((r) => ((r['pct'] as num?) ?? 100) < 90).toList()
        : _summary;

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'Attendance Summary',
          subtitle: '$_from to $_to',
          actions: [
            FilterChip(
              label: const Text('Below 90% only'),
              selected: _below90Only,
              onSelected: (v) => setState(() => _below90Only = v),
            ),
          ],
        ),
        if (_trend.isNotEmpty) ...[
          MgCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Daily Attendance Trend', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                SimpleTrendSparkline(points: _trend),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        MgCard(
          child: Column(
            children: filtered.isEmpty
                ? [const Padding(padding: EdgeInsets.all(16), child: Text('No summary rows for range.'))]
                : filtered
                    .map((r) => ListTile(
                          title: Text('Class ${r['label']} · ${r['students']} students'),
                          subtitle: Text('Marked entries: ${r['marked']} · Present: ${r['present']}'),
                          trailing: StatusBadge(
                            r['pct'] != null ? '${r['pct']}%' : 'Unmarked',
                            tone: ((r['pct'] as num?) ?? 100) < 90 ? 'warning' : 'success',
                          ),
                        ))
                    .toList(),
          ),
        ),
      ],
    );
  }
}

/// Examinations (`/exams`) — Exams, Papers & Hall Tickets, Marks Sheets, Analytics.
class ExamsView extends StatefulWidget {
  final SessionStore session;
  const ExamsView({super.key, required this.session});

  @override
  State<ExamsView> createState() => _ExamsViewState();
}

class _ExamsViewState extends State<ExamsView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 4, vsync: this);
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _exams = [];
  List<Map<String, dynamic>> _grades = [];
  List<Map<String, dynamic>> _subjects = [];
  String? _examId;
  List<Map<String, dynamic>> _papers = [];
  List<Map<String, dynamic>> _sheets = [];
  List<Map<String, dynamic>> _analytics = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = widget.session.api;
    try {
      final res = await Future.wait([
        api.get('/exams'),
        api.get('/academics/structure').catchError((_) => const []),
        api.get('/subjects').catchError((_) => const []),
      ]);
      _exams = _list(res[0]);
      _grades = _list(res[1]);
      _subjects = _list(res[2]);
      if (_exams.isNotEmpty) {
        _examId ??= _exams.first['id'].toString();
        await _loadExamDetails(_examId!);
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadExamDetails(String id) async {
    final api = widget.session.api;
    final res = await Future.wait([
      api.get('/exams/$id/papers').catchError((_) => const []),
      api.get('/exams/$id/sheets').catchError((_) => const []),
      api.get('/exams/$id/analytics').catchError((_) => const []),
    ]);
    _papers = _list(res[0]);
    _sheets = _list(res[1]);
    _analytics = _list(res[2]);
  }

  void _openScheduleExam() {
    final name = TextEditingController();
    final starts = TextEditingController(text: todayIso());
    final ends = TextEditingController(text: todayIso());
    showFormSheet<void>(
      context,
      title: 'Schedule Examination',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Exam title (e.g. Term I Finals)')),
          const SizedBox(height: 12),
          TextField(controller: starts, decoration: const InputDecoration(labelText: 'Starts on (YYYY-MM-DD)')),
          const SizedBox(height: 12),
          TextField(controller: ends, decoration: const InputDecoration(labelText: 'Ends on (YYYY-MM-DD)')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                await widget.session.api.post('/exams', body: {
                  'name': name.text.trim(),
                  'startsOn': starts.text.trim(),
                  'endsOn': ends.text.trim(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                showToast(context, 'Exam created');
                _load();
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: const Text('Create exam'),
          ),
        ],
      ),
    );
  }

  void _openAddPaper() {
    if (_examId == null) return;
    var gradeId = _grades.isNotEmpty ? _grades.first['id'].toString() : '';
    var subjectId = _subjects.isNotEmpty ? _subjects.first['id'].toString() : '';
    final date = TextEditingController(text: todayIso());
    final maxM = TextEditingController(text: '100');
    final passM = TextEditingController(text: '35');

    showFormSheet<void>(
      context,
      title: 'Add Exam Paper',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              value: gradeId.isEmpty ? null : gradeId,
              decoration: const InputDecoration(labelText: 'Grade'),
              items: _grades
                  .map((g) => DropdownMenuItem(value: g['id'].toString(), child: Text(g['name'].toString())))
                  .toList(),
              onChanged: (v) => setModal(() => gradeId = v ?? ''),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: subjectId.isEmpty ? null : subjectId,
              decoration: const InputDecoration(labelText: 'Subject'),
              items: _subjects
                  .map((s) => DropdownMenuItem(value: s['id'].toString(), child: Text('${s['name']} (${s['code']})')))
                  .toList(),
              onChanged: (v) => setModal(() => subjectId = v ?? ''),
            ),
            const SizedBox(height: 12),
            TextField(controller: date, decoration: const InputDecoration(labelText: 'Paper date (YYYY-MM-DD)')),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: TextField(controller: maxM, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Max marks'))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: passM, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Pass marks'))),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.post('/exams/$_examId/papers', body: {
                    'gradeId': gradeId,
                    'subjectId': subjectId,
                    'date': date.text.trim(),
                    'maxMarks': int.tryParse(maxM.text) ?? 100,
                    'passMarks': int.tryParse(passM.text) ?? 35,
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Paper scheduled');
                  await _loadExamDetails(_examId!);
                  setState(() {});
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Add paper'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openMarksEditor(String paperId, String sectionId) async {
    Map<String, dynamic> sheet;
    try {
      sheet = Map<String, dynamic>.from(
        await widget.session.api.get('/marks', query: {'paperId': paperId, 'sectionId': sectionId}) as Map,
      );
    } catch (e) {
      showToast(context, e.toString(), error: true);
      return;
    }

    final rows = _list(sheet['rows']);
    final paper = Map<String, dynamic>.from(sheet['paper'] as Map);
    final maxMarks = (paper['maxMarks'] as num).toInt();
    final ctrls = <String, TextEditingController>{};
    final absents = <String, bool>{};
    for (final r in rows) {
      final sid = r['studentId'].toString();
      ctrls[sid] = TextEditingController(text: r['marks']?.toString() ?? '');
      absents[sid] = r['absent'] == true;
    }

    await showFormSheet<void>(
      context,
      title: '${paper['subjectName']} · Class ${(sheet['section'] as Map)['label']} (${sheet['status']})',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final canEdit = sheet['canEdit'] == true;
          final canApprove = sheet['canApprove'] == true;
          final status = sheet['status']?.toString() ?? 'draft';

          Future<void> saveDraft() async {
            final payload = rows.map((r) {
              final sid = r['studentId'].toString();
              final abs = absents[sid] == true;
              final val = num.tryParse(ctrls[sid]!.text.trim());
              return {'studentId': sid, 'marks': abs ? null : val, 'absent': abs};
            }).toList();
            sheet = Map<String, dynamic>.from(await widget.session.api.put('/marks', body: {
              'paperId': paperId,
              'sectionId': sectionId,
              'rows': payload,
            }) as Map);
            setModal(() {});
            showToast(ctx, 'Marks draft saved');
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Max marks: $maxMarks · Pass marks: ${paper['passMarks']}'),
              const SizedBox(height: 10),
              ...rows.map((r) {
                final sid = r['studentId'].toString();
                final abs = absents[sid] == true;
                final val = num.tryParse(ctrls[sid]!.text.trim());
                final grade = abs ? 'ABS' : (gradeFor(pctOf(val, maxMarks)) ?? '—');
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(flex: 3, child: Text('${r['rollNo']}. ${r['name']}')),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: ctrls[sid],
                          enabled: canEdit && !abs,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(hintText: '0–$maxMarks', suffixText: grade),
                          onChanged: (_) => setModal(() {}),
                        ),
                      ),
                      const SizedBox(width: 6),
                      FilterChip(
                        label: const Text('Abs'),
                        selected: abs,
                        onSelected: canEdit
                            ? (v) => setModal(() {
                                  absents[sid] = v;
                                  if (v) ctrls[sid]!.clear();
                                })
                            : null,
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (canEdit)
                    OutlinedButton(onPressed: saveDraft, child: const Text('Save draft')),
                  if (canEdit && status == 'draft')
                    FilledButton(
                      onPressed: () async {
                        try {
                          await saveDraft();
                          await widget.session.api.post('/marks/submit', body: {
                            'paperId': paperId,
                            'sectionId': sectionId,
                          });
                          if (ctx.mounted) Navigator.pop(ctx);
                          showToast(context, 'Submitted for approval');
                        } catch (e) {
                          showToast(ctx, e.toString(), error: true);
                        }
                      },
                      child: const Text('Submit for approval'),
                    ),
                  if (canApprove && status == 'submitted')
                    FilledButton(
                      onPressed: () async {
                        try {
                          await widget.session.api.post('/marks/approve', body: {
                            'paperId': paperId,
                            'sectionId': sectionId,
                          });
                          if (ctx.mounted) Navigator.pop(ctx);
                          showToast(context, 'Marks sheet approved');
                        } catch (e) {
                          showToast(ctx, e.toString(), error: true);
                        }
                      },
                      child: const Text('Approve sheet'),
                    ),
                  if (canApprove && (status == 'submitted' || status == 'approved'))
                    TextButton(
                      onPressed: () async {
                        try {
                          await widget.session.api.post('/marks/reopen', body: {
                            'paperId': paperId,
                            'sectionId': sectionId,
                          });
                          if (ctx.mounted) Navigator.pop(ctx);
                          showToast(context, 'Marks sheet reopened');
                        } catch (e) {
                          showToast(ctx, e.toString(), error: true);
                        }
                      },
                      child: const Text('Reopen'),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
    if (_examId != null) {
      await _loadExamDetails(_examId!);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return Column(
      children: [
        TabBar(
          controller: _tabs,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Exams'),
            Tab(text: 'Papers & Hall Tickets'),
            Tab(text: 'Marks Sheets'),
            Tab(text: 'Analytics'),
          ],
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  controller: _tabs,
                  children: [
                    ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        PageHeader(
                          title: 'Examinations',
                          subtitle: '${_exams.length} exam cycle(s)',
                          actions: [
                            if (s.can('exams:create'))
                              FilledButton.icon(
                                icon: const Icon(Icons.add, size: 17),
                                label: const Text('Schedule exam'),
                                onPressed: _openScheduleExam,
                              ),
                          ],
                        ),
                        if (_error != null) ErrorBanner(_error!, onRetry: _load),
                        if (_exams.isEmpty)
                          const EmptyState(title: 'No examinations scheduled')
                        else
                          MgCard(
                            child: Column(
                              children: _exams.map((ex) {
                                final st = ex['status']?.toString() ?? 'draft';
                                return ListTile(
                                  title: Text('${ex['name']}'),
                                  subtitle: Text('${ex['startsOn']} to ${ex['endsOn']} · ${ex['papers']} paper(s)'),
                                  trailing: Wrap(
                                    spacing: 6,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      StatusBadge(st),
                                      if (st == 'draft' && s.can('exams:edit'))
                                        OutlinedButton(
                                          onPressed: () async {
                                            await s.api.patch('/exams/${ex['id']}', body: {'status': 'scheduled'});
                                            _load();
                                          },
                                          child: const Text('Schedule'),
                                        ),
                                      if (st != 'published' && s.can('exams:approve'))
                                        FilledButton(
                                          onPressed: () async {
                                            final ok = await confirmAction(
                                              context,
                                              title: 'Publish ${ex['name']}?',
                                              message: 'All approved marks will become visible to students and parents.',
                                            );
                                            if (!ok) return;
                                            try {
                                              await s.api.post('/exams/${ex['id']}/publish');
                                              showToast(context, 'Results published');
                                              _load();
                                            } catch (e) {
                                              showToast(context, e.toString(), error: true);
                                            }
                                          },
                                          child: const Text('Publish'),
                                        ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                      ],
                    ),
                    _buildPapersTab(s),
                    _buildSheetsTab(),
                    _buildAnalyticsTab(),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildExamPicker() {
    if (_exams.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: DropdownButtonFormField<String>(
        value: _examId,
        decoration: const InputDecoration(labelText: 'Select Examination'),
        items: _exams
            .map((e) => DropdownMenuItem(value: e['id'].toString(), child: Text('${e['name']} (${e['status']})')))
            .toList(),
        onChanged: (v) async {
          if (v == null) return;
          setState(() {
            _examId = v;
            _loading = true;
          });
          await _loadExamDetails(v);
          if (mounted) setState(() => _loading = false);
        },
      ),
    );
  }

  Widget _buildPapersTab(SessionStore s) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'Exam Timetable & Hall Tickets',
          actions: [
            OutlinedButton.icon(
              icon: const Icon(Icons.confirmation_number_outlined, size: 17),
              label: const Text('Hall tickets'),
              onPressed: () => showToast(context, 'Hall tickets generated and ready for batch print'),
            ),
            if (s.can('exams:create'))
              FilledButton.icon(
                icon: const Icon(Icons.add, size: 17),
                label: const Text('Add paper'),
                onPressed: _openAddPaper,
              ),
          ],
        ),
        _buildExamPicker(),
        if (_papers.isEmpty)
          const EmptyState(title: 'No papers scheduled for this exam')
        else
          MgCard(
            child: Column(
              children: _papers
                  .map((p) => ListTile(
                        title: Text('${p['gradeName']} · ${p['subjectName']} (${p['subjectCode']})'),
                        subtitle: Text('Date: ${p['date']} · Max ${p['maxMarks']} (Pass ${p['passMarks']})'),
                        trailing: s.can('exams:delete')
                            ? IconButton(
                                icon: const Icon(Icons.delete_outline, size: 18),
                                onPressed: () async {
                                  await s.api.delete('/exam-papers/${p['id']}');
                                  await _loadExamDetails(_examId!);
                                  setState(() {});
                                },
                              )
                            : null,
                      ))
                  .toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildSheetsTab() {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const PageHeader(title: 'Marks Sheets', subtitle: 'Tap any section sheet to enter, submit, or approve marks'),
        _buildExamPicker(),
        if (_sheets.isEmpty)
          const EmptyState(title: 'No marks sheets available')
        else
          MgCard(
            child: Column(
              children: _sheets
                  .map((sh) => ListTile(
                        onTap: () => _openMarksEditor(sh['paperId'].toString(), sh['sectionId'].toString()),
                        title: Text('Class ${sh['sectionLabel']} · ${sh['subjectCode']}'),
                        subtitle: Text('Entered: ${sh['entered']} / ${sh['students']} students'),
                        trailing: StatusBadge(sh['status']?.toString() ?? 'not_started'),
                      ))
                  .toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildAnalyticsTab() {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const PageHeader(title: 'Subject Performance Analytics'),
        _buildExamPicker(),
        if (_analytics.isEmpty)
          const EmptyState(title: 'No marks analytics recorded yet')
        else ...[
          MgCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Subject Averages (%)', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                SimpleBarChart(
                  formatValue: (v) => '${v.toStringAsFixed(1)}%',
                  items: _analytics
                      .map((a) => (
                            label: '${a['subjectName']}',
                            value: ((a['average'] as num?) ?? 0).toDouble(),
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          MgCard(
            child: Column(
              children: _analytics
                  .map((a) => ListTile(
                        title: Text('${a['subjectName']} (${a['subjectCode']})'),
                        subtitle: Text(
                            'Avg: ${a['average'] ?? '—'}% · High: ${a['highest'] ?? '—'} · Low: ${a['lowest'] ?? '—'}'),
                        trailing: StatusBadge('Pass: ${a['passRate'] ?? 0}%', tone: 'success'),
                      ))
                  .toList(),
            ),
          ),
        ],
      ],
    );
  }
}

/// Learning / LMS (`/learning`) — Courses, Modules & Lessons, Assignments & Grading.
class LmsView extends StatefulWidget {
  final SessionStore session;
  const LmsView({super.key, required this.session});

  @override
  State<LmsView> createState() => _LmsViewState();
}

class _LmsViewState extends State<LmsView> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _courses = [];
  Map<String, dynamic>? _activeCourse;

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
      _courses = _list(await widget.session.api.get('/courses'));
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_activeCourse != null) {
      return _CourseDetailView(
        session: widget.session,
        course: _activeCourse!,
        onBack: () {
          setState(() => _activeCourse = null);
          _load();
        },
      );
    }

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(title: 'Classroom & LMS', subtitle: '${_courses.length} active course(s)'),
        if (_error != null) ErrorBanner(_error!, onRetry: _load),
        if (_loading)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
        else if (_courses.isEmpty)
          const EmptyState(title: 'No courses assigned for this academic year')
        else
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: _courses.map((course) {
              return SizedBox(
                width: 320,
                child: MgCard(
                  onTap: () => setState(() => _activeCourse = course),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          StatusBadge('Class ${course['sectionLabel']}', tone: 'primary'),
                          if (((course['toGrade'] as num?) ?? 0) > 0)
                            StatusBadge('${course['toGrade']} to grade', tone: 'warning'),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${course['subjectName']} (${course['subjectCode']})',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text('Teacher: ${(course['teacher'] as Map?)?['name'] ?? 'Unassigned'}',
                          style: const TextStyle(fontSize: 12.5)),
                      const SizedBox(height: 10),
                      Text(
                        'Lessons: ${course['lessonsDone']}/${course['lessons']} · Open assignments: ${course['openAssignments']}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
      ],
    );
  }
}

class _CourseDetailView extends StatefulWidget {
  final SessionStore session;
  final Map<String, dynamic> course;
  final VoidCallback onBack;

  const _CourseDetailView({
    required this.session,
    required this.course,
    required this.onBack,
  });

  @override
  State<_CourseDetailView> createState() => _CourseDetailViewState();
}

class _CourseDetailViewState extends State<_CourseDetailView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  bool _loading = true;
  List<Map<String, dynamic>> _modules = [];
  List<Map<String, dynamic>> _assignments = [];

  String get _cid => widget.course['id'].toString();
  bool get _canManage => widget.course['canManage'] == true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = widget.session.api;
    final res = await Future.wait([
      api.get('/courses/$_cid/modules').catchError((_) => const []),
      api.get('/courses/$_cid/assignments').catchError((_) => const []),
    ]);
    _modules = _list(res[0]);
    _assignments = _list(res[1]);
    if (mounted) setState(() => _loading = false);
  }

  void _openAddModule() {
    final title = TextEditingController();
    showFormSheet<void>(
      context,
      title: 'Add Module',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: title, decoration: const InputDecoration(labelText: 'Module title')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                await widget.session.api.post('/courses/$_cid/modules', body: {'title': title.text.trim()});
                if (ctx.mounted) Navigator.pop(ctx);
                _load();
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: const Text('Create module'),
          ),
        ],
      ),
    );
  }

  void _openAddLesson(String moduleId) {
    final title = TextEditingController();
    var kind = 'text';
    final body = TextEditingController();
    final url = TextEditingController();
    showFormSheet<void>(
      context,
      title: 'Add Lesson',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(controller: title, decoration: const InputDecoration(labelText: 'Lesson title')),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'text', label: Text('Reading notes')),
                ButtonSegment(value: 'link', label: Text('External URL')),
              ],
              selected: {kind},
              onSelectionChanged: (v) => setModal(() => kind = v.first),
            ),
            const SizedBox(height: 12),
            if (kind == 'text')
              TextField(controller: body, maxLines: 4, decoration: const InputDecoration(labelText: 'Lesson content'))
            else
              TextField(controller: url, decoration: const InputDecoration(labelText: 'https:// resource link')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.post('/modules/$moduleId/lessons', body: cleanBody({
                    'title': title.text.trim(),
                    'kind': kind,
                    'body': kind == 'text' ? body.text.trim() : null,
                    'url': kind == 'link' ? url.text.trim() : null,
                  }));
                  if (ctx.mounted) Navigator.pop(ctx);
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Add lesson'),
            ),
          ],
        ),
      ),
    );
  }

  void _openPostAssignment() {
    final title = TextEditingController();
    final instr = TextEditingController();
    final due = TextEditingController(
        text: DateTime.now().add(const Duration(days: 5)).toIso8601String().substring(0, 10));
    final pts = TextEditingController(text: '20');

    showFormSheet<void>(
      context,
      title: 'Post Assignment',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: title, decoration: const InputDecoration(labelText: 'Assignment title')),
          const SizedBox(height: 12),
          TextField(controller: instr, maxLines: 3, decoration: const InputDecoration(labelText: 'Instructions')),
          const SizedBox(height: 12),
          TextField(controller: due, decoration: const InputDecoration(labelText: 'Due date (YYYY-MM-DD)')),
          const SizedBox(height: 12),
          TextField(controller: pts, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Max points')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                await widget.session.api.post('/courses/$_cid/assignments', body: {
                  'title': title.text.trim(),
                  'instructions': instr.text.trim(),
                  'dueAt': '${due.text.trim()}T23:59:00Z',
                  'maxPoints': int.tryParse(pts.text) ?? 20,
                });
                if (ctx.mounted) Navigator.pop(ctx);
                showToast(context, 'Assignment posted');
                _load();
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: const Text('Publish assignment'),
          ),
        ],
      ),
    );
  }

  void _openStudentSubmit(Map<String, dynamic> asg) {
    final txt = TextEditingController();
    final link = TextEditingController();
    showFormSheet<void>(
      context,
      title: 'Submit · ${asg['title']}',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(asg['instructions']?.toString() ?? ''),
          const SizedBox(height: 12),
          TextField(controller: txt, maxLines: 4, decoration: const InputDecoration(labelText: 'Written response')),
          const SizedBox(height: 12),
          TextField(controller: link, decoration: const InputDecoration(labelText: 'Link URL (optional, https://...)')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                await widget.session.api.put('/assignments/${asg['id']}/submission', body: cleanBody({
                  'text': txt.text.trim().isEmpty ? null : txt.text.trim(),
                  'link': link.text.trim().isEmpty ? null : link.text.trim(),
                }));
                if (ctx.mounted) Navigator.pop(ctx);
                showToast(context, 'Work submitted!');
                _load();
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: const Text('Turn in assignment'),
          ),
        ],
      ),
    );
  }

  Future<void> _openGradingRoster(Map<String, dynamic> asg) async {
    List<Map<String, dynamic>> subs;
    try {
      subs = _list(await widget.session.api.get('/assignments/${asg['id']}/submissions'));
    } catch (e) {
      showToast(context, e.toString(), error: true);
      return;
    }

    await showFormSheet<void>(
      context,
      title: 'Submissions · ${asg['title']} (${asg['maxPoints']} pts)',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: subs.map((sub) {
          final ptsCtrl = TextEditingController(text: sub['points']?.toString() ?? '');
          final fbCtrl = TextEditingController(text: sub['feedback']?.toString() ?? '');
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: MgCard(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('${sub['rollNo']}. ${sub['studentName']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      StatusBadge(sub['status']?.toString() ?? 'missing'),
                    ],
                  ),
                  if (sub['text'] != null) ...[
                    const SizedBox(height: 6),
                    Text(sub['text'].toString(), style: const TextStyle(fontSize: 12.5)),
                  ],
                  if (sub['link'] != null) Text('Link: ${sub['link']}', style: const TextStyle(fontSize: 12)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      SizedBox(
                        width: 90,
                        child: TextField(controller: ptsCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Points')),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: TextField(controller: fbCtrl, decoration: const InputDecoration(labelText: 'Feedback'))),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () async {
                          try {
                            await widget.session.api.post('/assignments/${asg['id']}/grade', body: {
                              'studentId': sub['studentId'],
                              'points': num.tryParse(ptsCtrl.text) ?? 0,
                              'feedback': fbCtrl.text.trim(),
                              'returnToStudent': true,
                            });
                            showToast(ctx, 'Returned grade to ${sub['studentName']}');
                          } catch (e) {
                            showToast(ctx, e.toString(), error: true);
                          }
                        },
                        child: const Text('Return'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final isStudent = widget.session.role == 'student';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
          child: Row(
            children: [
              IconButton(icon: const Icon(Icons.arrow_back), onPressed: widget.onBack),
              Expanded(
                child: Text(
                  '${widget.course['subjectName']} · Class ${widget.course['sectionLabel']}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              if (_canManage) ...[
                OutlinedButton(onPressed: _openAddModule, child: const Text('+ Module')),
                const SizedBox(width: 8),
                FilledButton(onPressed: _openPostAssignment, child: const Text('+ Assignment')),
              ],
            ],
          ),
        ),
        TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Modules & Lessons'),
            Tab(text: 'Assignments'),
          ],
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  controller: _tabs,
                  children: [
                    ListView(
                      padding: const EdgeInsets.all(18),
                      children: _modules.isEmpty
                          ? [const EmptyState(title: 'No learning modules created yet')]
                          : _modules.map((m) {
                              final lessons = _list(m['lessons']);
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: MgCard(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text('${m['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                          if (_canManage)
                                            TextButton(
                                              onPressed: () => _openAddLesson(m['id'].toString()),
                                              child: const Text('+ Lesson'),
                                            ),
                                        ],
                                      ),
                                      ...lessons.map((l) => ListTile(
                                            contentPadding: EdgeInsets.zero,
                                            leading: isStudent
                                                ? Checkbox(
                                                    value: l['done'] == true,
                                                    onChanged: (v) async {
                                                      await widget.session.api.post(
                                                        '/lessons/${l['id']}/done',
                                                        query: v == true ? null : {'undo': '1'},
                                                      );
                                                      _load();
                                                    },
                                                  )
                                                : Icon(l['kind'] == 'link' ? Icons.link : Icons.article_outlined),
                                            title: Text('${l['title']}'),
                                            subtitle: Text(
                                              l['kind'] == 'link' ? '${l['url']}' : '${l['body'] ?? ''}',
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            trailing: _canManage
                                                ? IconButton(
                                                    icon: const Icon(Icons.delete_outline, size: 18),
                                                    onPressed: () async {
                                                      await widget.session.api.delete('/lessons/${l['id']}');
                                                      _load();
                                                    },
                                                  )
                                                : null,
                                          )),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                    ),
                    ListView(
                      padding: const EdgeInsets.all(18),
                      children: _assignments.isEmpty
                          ? [const EmptyState(title: 'No assignments posted yet')]
                          : _assignments.map((a) {
                              final mine = a['mine'] is Map ? Map<String, dynamic>.from(a['mine'] as Map) : null;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: MgCard(
                                  child: ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text('${a['title']} (${a['maxPoints']} pts)'),
                                    subtitle: Text(
                                      'Due ${a['dueAt'].toString().substring(0, 10)} · Submitted: ${a['submitted']}/${a['students']}',
                                    ),
                                    trailing: _canManage
                                        ? OutlinedButton(
                                            onPressed: () => _openGradingRoster(a),
                                            child: const Text('Grade'),
                                          )
                                        : isStudent
                                            ? FilledButton.tonal(
                                                onPressed: () => _openStudentSubmit(a),
                                                child: Text(mine?['status'] == 'returned'
                                                    ? 'Score: ${mine!['points']}'
                                                    : mine?['status'] ?? 'Submit'),
                                              )
                                            : StatusBadge(mine?['status']?.toString() ?? 'assigned'),
                                  ),
                                ),
                              );
                            }).toList(),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

List<Map<String, dynamic>> _list(dynamic raw) =>
    raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];
