import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../core/ui.dart';

/// Academics (`/academics`) — Classes & Sections, Subjects, and Teacher Workload.
class AcademicsView extends StatefulWidget {
  final SessionStore session;
  const AcademicsView({super.key, required this.session});

  @override
  State<AcademicsView> createState() => _AcademicsViewState();
}

class _AcademicsViewState extends State<AcademicsView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _grades = [];
  List<Map<String, dynamic>> _subjects = [];
  List<Map<String, dynamic>> _teachers = [];
  Map<String, List<Map<String, dynamic>>> _allocBySection = {};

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
        api.get('/academics/structure', query: {'yearId': widget.session.activeYearId}),
        api.get('/subjects'),
        api.get('/staff/teachers').catchError((_) => const []),
      ]);
      _grades = _asList(res[0]);
      _subjects = _asList(res[1]);
      _teachers = _asList(res[2]);

      final sections = _grades.expand((g) => _asList(g['sections'])).toList();
      final allocEntries = await Future.wait(
        sections.map((sec) async {
          final sid = sec['id'].toString();
          final list = await api.get('/sections/$sid/subjects').catchError((_) => const []);
          return MapEntry(sid, _asList(list));
        }),
      );
      _allocBySection = Map.fromEntries(allocEntries);
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openAddGrade() {
    final name = TextEditingController();
    final stage = TextEditingController(text: 'Secondary');
    showFormSheet<void>(
      context,
      title: 'Add Grade',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Grade name (e.g. Grade XI)')),
          const SizedBox(height: 12),
          TextField(controller: stage, decoration: const InputDecoration(labelText: 'Stage (e.g. Senior Secondary)')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                await widget.session.api.post('/grades', body: {
                  'name': name.text.trim(),
                  'stage': stage.text.trim(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                showToast(context, 'Grade added');
                _load();
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: const Text('Create grade'),
          ),
        ],
      ),
    );
  }

  void _openSectionSheet({String? gradeId, Map<String, dynamic>? existing}) {
    var selectedGrade = gradeId ?? (_grades.isNotEmpty ? _grades.first['id'].toString() : '');
    final name = TextEditingController(text: existing?['name']?.toString() ?? 'A');
    final cap = TextEditingController(text: '${existing?['capacity'] ?? 35}');
    final room = TextEditingController(text: existing?['room']?.toString() ?? '');
    String? teacherId = (existing?['classTeacher'] as Map?)?['id']?.toString();

    showFormSheet<void>(
      context,
      title: existing == null ? 'Add Section' : 'Edit Section ${existing['label']}',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (existing == null) ...[
              DropdownButtonFormField<String>(
                value: selectedGrade.isEmpty ? null : selectedGrade,
                decoration: const InputDecoration(labelText: 'Grade'),
                items: _grades
                    .map((g) => DropdownMenuItem(value: g['id'].toString(), child: Text(g['name'].toString())))
                    .toList(),
                onChanged: (v) => setModal(() => selectedGrade = v ?? ''),
              ),
              const SizedBox(height: 12),
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Section code (e.g. A, B)')),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: cap,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Seat capacity'),
            ),
            const SizedBox(height: 12),
            TextField(controller: room, decoration: const InputDecoration(labelText: 'Room (optional)')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              value: teacherId,
              decoration: const InputDecoration(labelText: 'Class teacher'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Unassigned')),
                ..._teachers.map((t) => DropdownMenuItem(value: t['id'].toString(), child: Text(t['name'].toString()))),
              ],
              onChanged: (v) => setModal(() => teacherId = v),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  final capacity = int.tryParse(cap.text.trim()) ?? 35;
                  if (existing == null) {
                    await widget.session.api.post('/sections', body: cleanBody({
                      'gradeId': selectedGrade,
                      'name': name.text.trim(),
                      'capacity': capacity,
                      'room': room.text.trim().isEmpty ? null : room.text.trim(),
                      'classTeacherId': teacherId,
                    }));
                  } else {
                    await widget.session.api.patch('/sections/${existing['id']}', body: {
                      'capacity': capacity,
                      'room': room.text.trim(),
                      'classTeacherId': teacherId,
                    });
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Section saved');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Save section'),
            ),
          ],
        ),
      ),
    );
  }

  void _openAllocationsSheet(Map<String, dynamic> section) {
    final sid = section['id'].toString();
    final current = _allocBySection[sid] ?? const [];
    final map = <String, ({bool enabled, String? teacherId, int periods})>{};
    for (final sub in _subjects) {
      final subId = sub['id'].toString();
      final match = current.where((a) => a['subjectId'] == subId).firstOrNull;
      map[subId] = (
        enabled: match != null,
        teacherId: (match?['teacher'] as Map?)?['id']?.toString(),
        periods: ((match?['periodsPerWeek'] as num?) ?? 4).toInt(),
      );
    }

    showFormSheet<void>(
      context,
      title: 'Subjects & Teachers · ${section['label']}',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ..._subjects.map((sub) {
              final subId = sub['id'].toString();
              final st = map[subId]!;
              return MgCard(
                padding: const EdgeInsets.all(10),
                child: Column(
                  children: [
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: st.enabled,
                      title: Text('${sub['name']} (${sub['code']})'),
                      onChanged: (v) => setModal(() {
                        map[subId] = (enabled: v == true, teacherId: st.teacherId, periods: st.periods);
                      }),
                    ),
                    if (st.enabled)
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<String?>(
                              value: st.teacherId,
                              decoration: const InputDecoration(labelText: 'Teacher'),
                              items: [
                                const DropdownMenuItem(value: null, child: Text('Unassigned')),
                                ..._teachers.map((t) => DropdownMenuItem(
                                    value: t['id'].toString(), child: Text(t['name'].toString()))),
                              ],
                              onChanged: (v) => setModal(() {
                                map[subId] = (enabled: true, teacherId: v, periods: st.periods);
                              }),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              value: st.periods,
                              decoration: const InputDecoration(labelText: 'Periods/wk'),
                              items: List.generate(12, (i) => i + 1)
                                  .map((n) => DropdownMenuItem(value: n, child: Text('$n')))
                                  .toList(),
                              onChanged: (v) => setModal(() {
                                map[subId] = (enabled: true, teacherId: st.teacherId, periods: v ?? 4);
                              }),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () async {
                try {
                  final items = map.entries
                      .where((e) => e.value.enabled)
                      .map((e) => {
                            'subjectId': e.key,
                            'teacherId': e.value.teacherId,
                            'periodsPerWeek': e.value.periods,
                          })
                      .toList();
                  await widget.session.api.put('/sections/$sid/subjects', body: {'items': items});
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Subject allocations updated');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Save allocations'),
            ),
          ],
        ),
      ),
    );
  }

  void _openSubjectSheet([Map<String, dynamic>? existing]) {
    final code = TextEditingController(text: existing?['code']?.toString() ?? '');
    final name = TextEditingController(text: existing?['name']?.toString() ?? '');
    final color = TextEditingController(text: existing?['color']?.toString() ?? '#C96F50');
    showFormSheet<void>(
      context,
      title: existing == null ? 'Add Subject' : 'Edit Subject',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: code, decoration: const InputDecoration(labelText: 'Code (UPPERCASE, e.g. MATH)')),
          const SizedBox(height: 12),
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Subject name')),
          const SizedBox(height: 12),
          TextField(controller: color, decoration: const InputDecoration(labelText: 'Hex color (#RRGGBB)')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                final body = {
                  'code': code.text.trim().toUpperCase(),
                  'name': name.text.trim(),
                  'color': color.text.trim(),
                };
                if (existing == null) {
                  await widget.session.api.post('/subjects', body: body);
                } else {
                  await widget.session.api.patch('/subjects/${existing['id']}', body: body);
                }
                if (ctx.mounted) Navigator.pop(ctx);
                showToast(context, 'Subject saved');
                _load();
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: const Text('Save subject'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final c = MgColors.of(context);
    final canCreate = s.can('academics:create');
    final canEdit = s.can('academics:edit');

    return Column(
      children: [
        TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Classes & Sections'),
            Tab(text: 'Subjects'),
            Tab(text: 'Teacher Workload'),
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
                          title: 'Academic Structure',
                          subtitle: '${_grades.length} grades configured for ${s.activeYear}',
                          actions: [
                            if (canCreate) ...[
                              OutlinedButton.icon(
                                icon: const Icon(Icons.add, size: 17),
                                label: const Text('Add grade'),
                                onPressed: _openAddGrade,
                              ),
                              FilledButton.icon(
                                icon: const Icon(Icons.add, size: 17),
                                label: const Text('Add section'),
                                onPressed: () => _openSectionSheet(),
                              ),
                            ],
                          ],
                        ),
                        if (_error != null) ErrorBanner(_error!, onRetry: _load),
                        ..._grades.map((g) {
                          final secs = _asList(g['sections']);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: MgCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${g['name']} · ${g['stage']}',
                                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: c.text),
                                        ),
                                      ),
                                      if (canCreate)
                                        TextButton.icon(
                                          icon: const Icon(Icons.add, size: 16),
                                          label: const Text('Section'),
                                          onPressed: () => _openSectionSheet(gradeId: g['id'].toString()),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  if (secs.isEmpty)
                                    Text('No sections yet.', style: TextStyle(color: c.muted, fontSize: 12.5))
                                  else
                                    ...secs.map((sec) {
                                      final count = (sec['studentCount'] as num?) ?? 0;
                                      final cap = (sec['capacity'] as num?) ?? 35;
                                      final ct = (sec['classTeacher'] as Map?)?['name'] ?? 'Unassigned';
                                      return ListTile(
                                        contentPadding: EdgeInsets.zero,
                                        title: Text('Section ${sec['label']} · $count / $cap students'),
                                        subtitle: Text('Class teacher: $ct · Room: ${sec['room'] ?? '—'}'),
                                        trailing: Wrap(
                                          spacing: 4,
                                          children: [
                                            OutlinedButton(
                                              onPressed: canEdit ? () => _openAllocationsSheet(sec) : null,
                                              child: const Text('Subjects'),
                                            ),
                                            if (canEdit)
                                              IconButton(
                                                icon: const Icon(Icons.edit_outlined, size: 18),
                                                onPressed: () => _openSectionSheet(existing: sec),
                                              ),
                                            if (s.can('academics:delete') && count == 0)
                                              IconButton(
                                                icon: Icon(Icons.delete_outline, size: 18, color: c.error),
                                                onPressed: () async {
                                                  final ok = await confirmAction(
                                                    context,
                                                    title: 'Delete section ${sec['label']}?',
                                                    message: 'Empty section will be permanently removed.',
                                                    destructive: true,
                                                  );
                                                  if (!ok) return;
                                                  try {
                                                    await s.api.delete('/sections/${sec['id']}');
                                                    _load();
                                                  } catch (e) {
                                                    showToast(context, e.toString(), error: true);
                                                  }
                                                },
                                              ),
                                          ],
                                        ),
                                      );
                                    }),
                                ],
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                    ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        PageHeader(
                          title: 'Subjects Catalogue',
                          subtitle: '${_subjects.length} subjects',
                          actions: [
                            if (canCreate)
                              FilledButton.icon(
                                icon: const Icon(Icons.add, size: 17),
                                label: const Text('Add subject'),
                                onPressed: () => _openSubjectSheet(),
                              ),
                          ],
                        ),
                        MgCard(
                          child: Column(
                            children: _subjects
                                .map((sub) => ListTile(
                                      leading: CircleAvatar(
                                        radius: 14,
                                        backgroundColor: _parseHex(sub['color']?.toString(), c.primary),
                                      ),
                                      title: Text('${sub['name']}'),
                                      subtitle: Text('Code: ${sub['code']}'),
                                      trailing: canEdit
                                          ? IconButton(
                                              icon: const Icon(Icons.edit_outlined, size: 18),
                                              onPressed: () => _openSubjectSheet(sub),
                                            )
                                          : null,
                                    ))
                                .toList(),
                          ),
                        ),
                      ],
                    ),
                    _buildWorkloadTab(c),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildWorkloadTab(MgColors c) {
    final byTeacher = <String, ({String name, int periods, List<String> sections})>{};
    for (final t in _teachers) {
      byTeacher[t['id'].toString()] = (name: t['name'].toString(), periods: 0, sections: <String>[]);
    }
    for (final g in _grades) {
      for (final sec in _asList(g['sections'])) {
        final sid = sec['id'].toString();
        final label = sec['label'].toString();
        for (final alloc in (_allocBySection[sid] ?? const [])) {
          final tid = (alloc['teacher'] as Map?)?['id']?.toString();
          final tname = (alloc['teacher'] as Map?)?['name']?.toString() ?? 'Teacher';
          if (tid != null) {
            final prev = byTeacher[tid] ?? (name: tname, periods: 0, sections: <String>[]);
            byTeacher[tid] = (
              name: prev.name,
              periods: prev.periods + (((alloc['periodsPerWeek'] as num?) ?? 0).toInt()),
              sections: [...prev.sections, '$label (${alloc['subjectCode']})'],
            );
          }
        }
      }
    }
    final list = byTeacher.values.toList()..sort((a, b) => b.periods.compareTo(a.periods));

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const PageHeader(title: 'Teacher Weekly Workload', subtitle: 'Aggregated periods per week across sections'),
        if (list.isEmpty)
          const EmptyState(title: 'No teacher allocations yet')
        else
          MgCard(
            child: Column(
              children: list
                  .map((w) => ListTile(
                        title: Text(w.name),
                        subtitle: Text(w.sections.isEmpty ? 'No sections assigned' : w.sections.join(', ')),
                        trailing: StatusBadge('${w.periods} periods/wk',
                            tone: w.periods > 30 ? 'warning' : 'info'),
                      ))
                  .toList(),
            ),
          ),
      ],
    );
  }
}

/// Timetable (`/timetable`) — Weekly grid by Class or Teacher + slot editor.
class TimetableView extends StatefulWidget {
  final SessionStore session;
  const TimetableView({super.key, required this.session});

  @override
  State<TimetableView> createState() => _TimetableViewState();
}

class _TimetableViewState extends State<TimetableView> {
  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  bool _loading = true;
  String? _error;
  String _mode = 'class'; // class | teacher
  List<Map<String, dynamic>> _periods = [];
  List<Map<String, dynamic>> _sections = [];
  List<Map<String, dynamic>> _teachers = [];
  List<Map<String, dynamic>> _allocs = [];
  List<Map<String, dynamic>> _entries = [];
  String? _sectionId;
  String? _teacherId;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    if (widget.session.role == 'teacher') _mode = 'teacher';
    _initLoad();
  }

  Future<void> _initLoad() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = widget.session.api;
    try {
      final res = await Future.wait([
        api.get('/periods'),
        api.get('/sections').catchError((_) => const []),
        api.get('/staff/teachers').catchError((_) => const []),
      ]);
      _periods = _asList(res[0]);
      _sections = _asList(res[1]);
      _teachers = _asList(res[2]);
      if (_sections.isNotEmpty) _sectionId ??= _sections.first['id'].toString();
      if (_teachers.isNotEmpty) _teacherId ??= _teachers.first['id'].toString();
      await _loadEntries();
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadEntries() async {
    final api = widget.session.api;
    _dirty = false;
    if (_mode == 'teacher') {
      if (widget.session.role == 'teacher') {
        _entries = _asList(await api.get('/timetable/me'));
      } else if (_teacherId != null) {
        _entries = _asList(await api.get('/timetable/teachers/$_teacherId'));
      }
    } else if (_sectionId != null) {
      final res = await Future.wait([
        api.get('/timetable/sections/$_sectionId'),
        api.get('/sections/$_sectionId/subjects').catchError((_) => const []),
      ]);
      _entries = _asList(res[0]);
      _allocs = _asList(res[1]);
    }
  }

  void _editCell(int day, int period) {
    if (_mode != 'class' || !widget.session.can('timetable:edit') || _sectionId == null) return;
    final current = _entries.where((e) => e['day'] == day && e['period'] == period).firstOrNull;
    showFormSheet<void>(
      context,
      title: '${_days[day - 1]} · Period $period',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_allocs.isEmpty)
            const Text('Assign subjects to this section in Academics → Subjects first.')
          else
            ..._allocs.map((a) => ListTile(
                  selected: current?['subjectId'] == a['subjectId'],
                  title: Text('${a['subjectName']} (${a['subjectCode']})'),
                  subtitle: Text('Teacher: ${(a['teacher'] as Map?)?['name'] ?? 'Unassigned'}'),
                  onTap: () {
                    setState(() {
                      _entries.removeWhere((e) => e['day'] == day && e['period'] == period);
                      _entries.add({
                        'day': day,
                        'period': period,
                        'subjectId': a['subjectId'],
                        'subjectCode': a['subjectCode'],
                        'subjectName': a['subjectName'],
                        'teacher': a['teacher'],
                      });
                      _dirty = true;
                    });
                    Navigator.pop(ctx);
                  },
                )),
          if (current != null) ...[
            const Divider(),
            OutlinedButton.icon(
              icon: const Icon(Icons.clear),
              label: const Text('Clear period slot'),
              onPressed: () {
                setState(() {
                  _entries.removeWhere((e) => e['day'] == day && e['period'] == period);
                  _dirty = true;
                });
                Navigator.pop(ctx);
              },
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _saveTimetable() async {
    if (_sectionId == null) return;
    try {
      final payload = _entries
          .map((e) => cleanBody({
                'day': e['day'],
                'period': e['period'],
                'subjectId': e['subjectId'],
                'teacherId': (e['teacher'] as Map?)?['id'],
              }))
          .toList();
      _entries = _asList(await widget.session.api.put(
        '/timetable/sections/$_sectionId',
        body: {'entries': payload},
      ));
      setState(() => _dirty = false);
      showToast(context, 'Timetable saved');
    } catch (e) {
      showToast(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final c = MgColors.of(context);
    final canEdit = _mode == 'class' && s.can('timetable:edit');

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'Timetable',
          subtitle: canEdit ? 'Tap any slot to assign or clear subjects' : 'Weekly class schedule',
          actions: [
            if (s.role == 'admin' || s.role == 'teacher')
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'class', label: Text('Class view')),
                  ButtonSegment(value: 'teacher', label: Text('Teacher view')),
                ],
                selected: {_mode},
                onSelectionChanged: (v) async {
                  setState(() {
                    _mode = v.first;
                    _loading = true;
                  });
                  await _loadEntries();
                  if (mounted) setState(() => _loading = false);
                },
              ),
            if (_dirty)
              FilledButton.icon(
                icon: const Icon(Icons.save_outlined, size: 17),
                label: const Text('Save changes'),
                onPressed: _saveTimetable,
              ),
          ],
        ),
        if (_mode == 'class' && _sections.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<String>(
              value: _sectionId,
              decoration: const InputDecoration(labelText: 'Section'),
              items: _sections
                  .map((sec) => DropdownMenuItem(
                      value: sec['id'].toString(), child: Text('Class ${sec['label']}')))
                  .toList(),
              onChanged: (v) async {
                setState(() {
                  _sectionId = v;
                  _loading = true;
                });
                await _loadEntries();
                if (mounted) setState(() => _loading = false);
              },
            ),
          ),
        if (_mode == 'teacher' && s.role == 'admin' && _teachers.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<String>(
              value: _teacherId,
              decoration: const InputDecoration(labelText: 'Teacher'),
              items: _teachers
                  .map((t) => DropdownMenuItem(value: t['id'].toString(), child: Text(t['name'].toString())))
                  .toList(),
              onChanged: (v) async {
                setState(() {
                  _teacherId = v;
                  _loading = true;
                });
                await _loadEntries();
                if (mounted) setState(() => _loading = false);
              },
            ),
          ),
        if (_error != null) ErrorBanner(_error!, onRetry: _initLoad),
        if (_loading)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
        else
          MgCard(
            padding: const EdgeInsets.all(10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 16,
                columns: [
                  const DataColumn(label: Text('Period')),
                  ..._days.map((d) => DataColumn(label: Text(d))),
                ],
                rows: _periods.map((p) {
                  final pIdx = (p['index'] as num).toInt();
                  return DataRow(
                    cells: [
                      DataCell(Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p['label']?.toString() ?? 'P$pIdx',
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                          Text('${p['startsAt']}–${p['endsAt']}',
                              style: TextStyle(fontSize: 11, color: c.muted)),
                        ],
                      )),
                      ...List.generate(6, (dIdx) {
                        final day = dIdx + 1;
                        final cell = _entries
                            .where((e) => e['day'] == day && e['period'] == pIdx)
                            .firstOrNull;
                        final sub = cell?['subjectCode'] ?? cell?['subjectName'] ?? '—';
                        String? extra;
                        if (cell != null) {
                          extra = _mode == 'teacher'
                              ? cell['sectionLabel']?.toString()
                              : (cell['teacher'] as Map?)?['name']?.toString();
                        }
                        return DataCell(
                          InkWell(
                            onTap: canEdit ? () => _editCell(day, pIdx) : null,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    sub.toString(),
                                    style: TextStyle(
                                      fontWeight: cell != null ? FontWeight.w700 : FontWeight.w400,
                                      color: cell != null ? c.text : c.subtle,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  if (extra != null && extra.isNotEmpty)
                                    Text(extra, style: TextStyle(fontSize: 10.5, color: c.muted)),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
      ],
    );
  }
}

Color _parseHex(String? hex, Color fallback) {
  final clean = (hex ?? '').replaceAll('#', '');
  if (clean.length == 6) {
    final val = int.tryParse('FF$clean', radix: 16);
    if (val != null) return Color(val);
  }
  return fallback;
}

List<Map<String, dynamic>> _asList(dynamic raw) =>
    raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];
