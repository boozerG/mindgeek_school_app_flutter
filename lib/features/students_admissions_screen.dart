import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/session.dart';
import '../core/shared.dart';
import '../core/theme.dart';
import '../core/ui.dart';

/// Students Directory (`/students`) & 5-Tab Student Profile (`/students/:id`).
class StudentsView extends StatefulWidget {
  final SessionStore session;
  const StudentsView({super.key, required this.session});

  @override
  State<StudentsView> createState() => _StudentsViewState();
}

class _StudentsViewState extends State<StudentsView> {
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  String? _error;
  String _status = '';
  String? _sectionId;
  int _page = 1;
  int _total = 0;
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _sections = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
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
        api.get('/students', query: {
          'q': _searchCtrl.text.trim(),
          'status': _status.isEmpty ? null : _status,
          'sectionId': _sectionId,
          'page': _page,
          'pageSize': 25,
        }),
        api.get('/sections').catchError((_) => const []),
      ]);
      if (res[0] is Map) {
        final m = res[0] as Map;
        _students = _list(m['items']);
        _total = ((m['total'] as num?) ?? _students.length).toInt();
      }
      _sections = _list(res[1]);

      if (widget.session.role == 'student' && _students.length == 1 && widget.session.selectedStudentId == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          widget.session.navigate('/students/${_students.first['id']}');
        });
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openAdmitSheet() {
    final first = TextEditingController();
    final last = TextEditingController();
    var gender = 'M';
    final dob = TextEditingController(text: '2014-06-15');
    String? secId = _sections.isNotEmpty ? _sections.first['id'].toString() : null;
    String? blood = 'O+';
    String? house = 'Ruby';
    final gName = TextEditingController();
    final gRel = TextEditingController(text: 'Mother');
    final gPhone = TextEditingController();
    final gEmail = TextEditingController();

    showFormSheet<void>(
      context,
      title: 'Admit New Student',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: TextField(controller: first, decoration: const InputDecoration(labelText: 'First name'))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: last, decoration: const InputDecoration(labelText: 'Last name'))),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: gender,
                    decoration: const InputDecoration(labelText: 'Gender'),
                    items: const [
                      DropdownMenuItem(value: 'M', child: Text('Male')),
                      DropdownMenuItem(value: 'F', child: Text('Female')),
                      DropdownMenuItem(value: 'X', child: Text('Other')),
                    ],
                    onChanged: (v) => setModal(() => gender = v ?? 'M'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: dob,
                    readOnly: true,
                    decoration: const InputDecoration(labelText: 'Date of birth'),
                    onTap: () async {
                      final d = await pickDateIso(ctx, dob.text);
                      if (d != null) dob.text = d;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              value: secId,
              decoration: const InputDecoration(labelText: 'Class Section'),
              items: _sections
                  .map((s) => DropdownMenuItem(value: s['id'].toString(), child: Text('Class ${s['label']}')))
                  .toList(),
              onChanged: (v) => setModal(() => secId = v),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: blood,
                    decoration: const InputDecoration(labelText: 'Blood group'),
                    items: kBloodGroups.map((b) => DropdownMenuItem(value: b, child: Text(b))).toList(),
                    onChanged: (v) => setModal(() => blood = v),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: house,
                    decoration: const InputDecoration(labelText: 'House'),
                    items: kHouses.map((h) => DropdownMenuItem(value: h, child: Text(h))).toList(),
                    onChanged: (v) => setModal(() => house = v),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            const Text('Primary Guardian', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            TextField(controller: gName, decoration: const InputDecoration(labelText: 'Guardian full name')),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: TextField(controller: gRel, decoration: const InputDecoration(labelText: 'Relation'))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: gPhone, decoration: const InputDecoration(labelText: 'Phone'))),
              ],
            ),
            const SizedBox(height: 10),
            TextField(controller: gEmail, decoration: const InputDecoration(labelText: 'Email (optional)')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.post('/students', body: cleanBody({
                    'firstName': first.text.trim(),
                    'lastName': last.text.trim(),
                    'gender': gender,
                    'dob': dob.text.trim(),
                    'sectionId': secId,
                    'bloodGroup': blood,
                    'house': house,
                    'guardians': [
                      cleanBody({
                        'name': gName.text.trim(),
                        'relation': gRel.text.trim(),
                        'phone': gPhone.text.trim(),
                        'email': gEmail.text.trim().isEmpty ? null : gEmail.text.trim(),
                        'isPrimary': true,
                      }),
                    ],
                  }));
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Student admitted');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Admit student'),
            ),
          ],
        ),
      ),
    );
  }

  void _exportCsv() {
    final buf = StringBuffer('AdmissionNo,Name,Class,Roll,Status,Guardian,AttendancePct\n');
    for (final st in _students) {
      final sec = (st['section'] as Map?)?['label'] ?? '';
      buf.writeln('"${st['admissionNo']}","${st['name']}","$sec","${st['rollNo'] ?? ''}","${st['status']}","${st['primaryGuardian'] ?? ''}","${st['attendancePct'] ?? ''}"');
    }
    showCsvExportDialog(context, 'Students Export (CSV)', buf.toString());
  }

  @override
  Widget build(BuildContext context) {
    final selectedId = widget.session.selectedStudentId;
    if (selectedId != null) {
      return StudentProfileView(
        session: widget.session,
        studentId: selectedId,
        sections: _sections,
        onBack: () => widget.session.navigate('/students'),
      );
    }

    final s = widget.session;
    final canCreate = s.can('students:create') && s.role == 'admin';

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'Students',
          subtitle: '$_total student record(s)',
          actions: [
            OutlinedButton.icon(
              icon: const Icon(Icons.download_outlined, size: 17),
              label: const Text('Export CSV'),
              onPressed: _students.isEmpty ? null : _exportCsv,
            ),
            if (canCreate)
              FilledButton.icon(
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 17),
                label: const Text('Admit student'),
                onPressed: _openAdmitSheet,
              ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final st in [('', 'All'), ('active', 'Active'), ('inactive', 'Inactive'), ('withdrawn', 'Withdrawn'), ('alumni', 'Alumni')])
              ChoiceChip(
                label: Text(st.$2),
                selected: _status == st.$1,
                onSelected: (_) {
                  setState(() {
                    _status = st.$1;
                    _page = 1;
                  });
                  _load();
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              flex: 2,
              child: TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  hintText: 'Search name or admission no...',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward, size: 18), onPressed: _load),
                ),
                onSubmitted: (_) {
                  _page = 1;
                  _load();
                },
              ),
            ),
            if (_sections.isNotEmpty) ...[
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String?>(
                  value: _sectionId,
                  decoration: const InputDecoration(labelText: 'Section'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('All classes')),
                    ..._sections.map((sec) => DropdownMenuItem(
                        value: sec['id'].toString(), child: Text('Class ${sec['label']}'))),
                  ],
                  onChanged: (v) {
                    setState(() {
                      _sectionId = v;
                      _page = 1;
                    });
                    _load();
                  },
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        if (_error != null) ErrorBanner(_error!, onRetry: _load),
        if (_loading)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
        else if (_students.isEmpty)
          const EmptyState(title: 'No matching students found')
        else
          MgCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: _students.map((st) {
                final sec = (st['section'] as Map?)?['label'] ?? 'Unassigned';
                final att = st['attendancePct'];
                return ListTile(
                  onTap: () => s.navigate('/students/${st['id']}'),
                  leading: CircleAvatar(
                    child: Text(st['name']?.toString().substring(0, 1).toUpperCase() ?? '?'),
                  ),
                  title: Text('${st['name']} · ${st['admissionNo']}'),
                  subtitle: Text('Class $sec · Roll ${st['rollNo'] ?? '—'} · Guardian: ${st['primaryGuardian'] ?? '—'}'),
                  trailing: Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (att != null) StatusBadge('$att% att', tone: (att as num) < 85 ? 'warning' : 'success'),
                      StatusBadge(st['status']?.toString() ?? 'active'),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        if (_total > 25)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: _page > 1
                      ? () {
                          setState(() => _page--);
                          _load();
                        }
                      : null,
                  child: const Text('Previous'),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text('Page $_page'),
                ),
                OutlinedButton(
                  onPressed: _page * 25 < _total
                      ? () {
                          setState(() => _page++);
                          _load();
                        }
                      : null,
                  child: const Text('Next'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class StudentProfileView extends StatefulWidget {
  final SessionStore session;
  final String studentId;
  final List<Map<String, dynamic>> sections;
  final VoidCallback onBack;

  const StudentProfileView({
    super.key,
    required this.session,
    required this.studentId,
    required this.sections,
    required this.onBack,
  });

  @override
  State<StudentProfileView> createState() => _StudentProfileViewState();
}

class _StudentProfileViewState extends State<StudentProfileView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 5, vsync: this);
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _detail;
  List<Map<String, dynamic>> _results = [];
  Map<String, dynamic>? _attendance;
  List<Map<String, dynamic>> _invoices = [];
  List<Map<String, dynamic>> _payments = [];
  final Map<String, bool> _docs = {
    'Birth Certificate': true,
    'Aadhaar / National ID': true,
    'Previous Transfer Certificate': true,
    'Passport Size Photograph': true,
    'Medical Fitness Record': false,
    'Transport Consent Form': false,
  };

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
    final id = widget.studentId;
    try {
      final res = await Future.wait([
        api.get('/students/$id'),
        api.get('/students/$id/results').catchError((_) => const []),
        api.get('/students/$id/attendance').catchError((_) => null),
        widget.session.role == 'teacher'
            ? Future.value(const [])
            : api.get('/fees/invoices', query: {'studentId': id}).catchError((_) => const []),
        widget.session.role == 'teacher'
            ? Future.value(const [])
            : api.get('/fees/payments', query: {'studentId': id}).catchError((_) => const []),
      ]);
      if (res[0] is Map) _detail = Map<String, dynamic>.from(res[0] as Map);
      _results = _list(res[1]);
      if (res[2] is Map) _attendance = Map<String, dynamic>.from(res[2] as Map);
      _invoices = _list(res[3]);
      _payments = _list(res[4]);
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openEditSheet() {
    final d = _detail;
    if (d == null) return;
    final house = TextEditingController(text: d['house']?.toString() ?? '');
    final blood = TextEditingController(text: d['bloodGroup']?.toString() ?? '');
    final allergies = TextEditingController(text: d['allergies']?.toString() ?? '');
    final address = TextEditingController(text: d['address']?.toString() ?? '');
    var status = d['status']?.toString() ?? 'active';

    showFormSheet<void>(
      context,
      title: 'Edit Student Profile',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.session.role == 'admin') ...[
              DropdownButtonFormField<String>(
                value: status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: ['active', 'inactive', 'withdrawn', 'alumni']
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (v) => setModal(() => status = v ?? 'active'),
              ),
              const SizedBox(height: 12),
            ],
            TextField(controller: blood, decoration: const InputDecoration(labelText: 'Blood group')),
            const SizedBox(height: 12),
            TextField(controller: house, decoration: const InputDecoration(labelText: 'House')),
            const SizedBox(height: 12),
            TextField(controller: allergies, decoration: const InputDecoration(labelText: 'Allergies')),
            const SizedBox(height: 12),
            TextField(controller: address, decoration: const InputDecoration(labelText: 'Address')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  final body = cleanBody({
                    if (widget.session.role == 'admin') 'status': status,
                    'bloodGroup': blood.text.trim().isEmpty ? null : blood.text.trim(),
                    'house': house.text.trim().isEmpty ? null : house.text.trim(),
                    'allergies': allergies.text.trim(),
                    'address': address.text.trim(),
                  });
                  await widget.session.api.patch('/students/${widget.studentId}', body: body);
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Student updated');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Save changes'),
            ),
          ],
        ),
      ),
    );
  }

  void _showIdCard() {
    final d = _detail;
    if (d == null) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${widget.session.tenantName} · ID Card'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${d['name']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('Admission No: ${d['admissionNo']}'),
            Text('Class: ${(d['section'] as Map?)?['label'] ?? '—'} · Roll: ${d['rollNo'] ?? '—'}'),
            Text('DOB: ${d['dob']} · Blood Group: ${d['bloodGroup'] ?? '—'}'),
            Text('House: ${d['house'] ?? '—'}'),
            Text('Guardian: ${d['primaryGuardian'] ?? '—'}'),
          ],
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    final s = widget.session;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
          child: Row(
            children: [
              IconButton(icon: const Icon(Icons.arrow_back), onPressed: widget.onBack),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  d != null ? '${d['name']} (${d['admissionNo']})' : 'Student Profile',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.badge_outlined, size: 17),
                label: const Text('ID Card'),
                onPressed: d == null ? null : _showIdCard,
              ),
              if (s.can('students:edit')) ...[
                const SizedBox(width: 8),
                FilledButton.icon(
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: const Text('Edit'),
                  onPressed: d == null ? null : _openEditSheet,
                ),
              ],
            ],
          ),
        ),
        TabBar(
          controller: _tabs,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Overview'),
            Tab(text: 'Academics'),
            Tab(text: 'Attendance'),
            Tab(text: 'Fees'),
            Tab(text: 'Documents'),
          ],
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Padding(padding: const EdgeInsets.all(18), child: ErrorBanner(_error!, onRetry: _load))
                  : TabBarView(
                      controller: _tabs,
                      children: [
                        _buildOverview(d!),
                        _buildAcademics(),
                        _buildAttendance(),
                        _buildFees(),
                        _buildDocs(),
                      ],
                    ),
        ),
      ],
    );
  }

  Widget _buildOverview(Map<String, dynamic> d) {
    final guardians = _list(d['guardians']);
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        MgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 16,
                runSpacing: 10,
                children: [
                  _kv('Class', '${(d['section'] as Map?)?['label'] ?? '—'} (Roll ${d['rollNo'] ?? '—'})'),
                  _kv('Status', '${d['status']}'),
                  _kv('Gender', '${d['gender']}'),
                  _kv('Date of Birth', '${d['dob']}'),
                  _kv('Admitted On', '${d['admittedOn']}'),
                  _kv('Blood Group', '${d['bloodGroup'] ?? '—'}'),
                  _kv('House', '${d['house'] ?? '—'}'),
                  _kv('Allergies', '${d['allergies'] ?? 'None'}'),
                  _kv('Address', '${d['address'] ?? '—'}'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        MgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Guardians', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              ...guardians.map((g) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${g['name']} (${g['relation']})'),
                    subtitle: Text('${g['phone']} · ${g['email'] ?? 'No email'}'),
                    trailing: g['hasAccount'] == true
                        ? const StatusBadge('Portal linked', tone: 'success')
                        : (widget.session.can('users:create') && g['email'] != null && g['id'] != null)
                            ? OutlinedButton(
                                onPressed: () async {
                                  try {
                                    await widget.session.api.post(
                                      '/students/${widget.studentId}/guardians/${g['id']}/invite',
                                    );
                                    showToast(context, 'Parent portal invite sent');
                                    _load();
                                  } catch (e) {
                                    showToast(context, e.toString(), error: true);
                                  }
                                },
                                child: const Text('Link account'),
                              )
                            : null,
                  )),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAcademics() {
    if (_results.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(18),
        child: EmptyState(title: 'No published exam results yet'),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(18),
      children: _results.map((r) {
        final subs = _list(r['subjects']);
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: MgCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${r['examName']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    StatusBadge('Overall: ${r['totalPct'] ?? '—'}% (${r['grade'] ?? '-'})', tone: 'primary'),
                  ],
                ),
                const SizedBox(height: 10),
                ...subs.map((sub) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('${sub['subjectName']} (${sub['subjectCode']})'),
                      trailing: Text(
                        sub['absent'] == true
                            ? 'Absent'
                            : '${sub['marks'] ?? '-'} / ${sub['maxMarks']} (${sub['grade'] ?? '-'})',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    )),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildAttendance() {
    final att = _attendance;
    final months = _list(att?['byMonth']);
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        KpiGrid(children: [
          KpiTile(label: 'Overall %', value: att?['pct'] != null ? '${att!['pct']}%' : '—'),
          KpiTile(label: 'Present', value: '${att?['present'] ?? 0}', tone: 'success'),
          KpiTile(label: 'Absent', value: '${att?['absent'] ?? 0}', tone: 'error'),
          KpiTile(label: 'Late', value: '${att?['late'] ?? 0}', tone: 'warning'),
        ]),
        const SizedBox(height: 14),
        MgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Monthly Breakdown', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              SimpleBarChart(
                formatValue: (v) => '${v.toStringAsFixed(1)}%',
                items: months
                    .map((m) => (
                          label: m['month']?.toString() ?? '',
                          value: ((m['pct'] as num?) ?? 0).toDouble(),
                        ))
                    .toList(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFees() {
    if (widget.session.role == 'teacher') {
      return const Padding(
        padding: EdgeInsets.all(18),
        child: EmptyState(title: 'Fee records are restricted to family and finance staff'),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        MgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Invoices', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (_invoices.isEmpty)
                const Text('No invoices generated.')
              else
                ..._invoices.map((i) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${i['label']} (${i['number']})'),
                      subtitle: Text('Due ${i['dueOn']} · Paid ${formatInr(i['paidPaise'] as num?)} / ${formatInr(i['totalPaise'] as num?)}'),
                      trailing: StatusBadge(i['status']?.toString() ?? 'due'),
                    )),
            ],
          ),
        ),
        const SizedBox(height: 14),
        MgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Payments', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (_payments.isEmpty)
                const Text('No payments recorded.')
              else
                ..._payments.map((p) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${p['receiptNo']} · ${formatInr(p['amountPaise'] as num?)}'),
                      subtitle: Text('${p['paidOn']} via ${p['mode']}'),
                    )),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDocs() {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        MgCard(
          child: Column(
            children: _docs.entries
                .map((e) => CheckboxListTile(
                      title: Text(e.key),
                      subtitle: Text(e.value ? 'Verified on file' : 'Pending verification'),
                      value: e.value,
                      onChanged: (v) => setState(() => _docs[e.key] = v == true),
                    ))
                .toList(),
          ),
        ),
      ],
    );
  }

  Widget _kv(String k, String v) => SizedBox(
        width: 190,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(k, style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
            const SizedBox(height: 2),
            Text(v, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

/// Admissions Pipeline (`/admissions`) — Stats, Stage Kanban/List, New Enquiry, Score/Notes & Enrol Student.
class AdmissionsView extends StatefulWidget {
  final SessionStore session;
  const AdmissionsView({super.key, required this.session});

  @override
  State<AdmissionsView> createState() => _AdmissionsViewState();
}

class _AdmissionsViewState extends State<AdmissionsView> {
  bool _loading = true;
  String? _error;
  String _stage = '';
  Map<String, dynamic>? _stats;
  List<Map<String, dynamic>> _applicants = [];
  List<Map<String, dynamic>> _grades = [];
  List<Map<String, dynamic>> _sections = [];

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
    try {
      final res = await Future.wait([
        api.get('/admissions/stats'),
        api.get('/applicants', query: {'stage': _stage.isEmpty ? null : _stage}),
        api.get('/academics/structure').catchError((_) => const []),
        api.get('/sections').catchError((_) => const []),
      ]);
      if (res[0] is Map) _stats = Map<String, dynamic>.from(res[0] as Map);
      _applicants = _list(res[1]);
      _grades = _list(res[2]);
      _sections = _list(res[3]);
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openNewEnquiry() {
    final name = TextEditingController();
    var gradeId = _grades.isNotEmpty ? _grades.first['id'].toString() : '';
    var source = kAdmissionSources.first;
    final parentName = TextEditingController();
    final parentPhone = TextEditingController();
    final parentEmail = TextEditingController();
    final notes = TextEditingController();

    showFormSheet<void>(
      context,
      title: 'New Admission Enquiry',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Applicant full name')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: gradeId.isEmpty ? null : gradeId,
              decoration: const InputDecoration(labelText: 'Applying for Grade'),
              items: _grades
                  .map((g) => DropdownMenuItem(value: g['id'].toString(), child: Text(g['name'].toString())))
                  .toList(),
              onChanged: (v) => setModal(() => gradeId = v ?? ''),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: source,
              decoration: const InputDecoration(labelText: 'Source'),
              items: kAdmissionSources.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
              onChanged: (v) => setModal(() => source = v ?? 'Website'),
            ),
            const SizedBox(height: 12),
            TextField(controller: parentName, decoration: const InputDecoration(labelText: 'Parent / guardian name')),
            const SizedBox(height: 12),
            TextField(controller: parentPhone, decoration: const InputDecoration(labelText: 'Parent phone')),
            const SizedBox(height: 12),
            TextField(controller: parentEmail, decoration: const InputDecoration(labelText: 'Parent email (optional)')),
            const SizedBox(height: 12),
            TextField(controller: notes, maxLines: 2, decoration: const InputDecoration(labelText: 'Notes')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.post('/applicants', body: cleanBody({
                    'name': name.text.trim(),
                    'gradeId': gradeId,
                    'source': source,
                    'parentName': parentName.text.trim(),
                    'parentPhone': parentPhone.text.trim(),
                    'parentEmail': parentEmail.text.trim().isEmpty ? null : parentEmail.text.trim(),
                    'notes': notes.text.trim(),
                  }));
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Applicant added');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Save enquiry'),
            ),
          ],
        ),
      ),
    );
  }

  void _openApplicantSheet(Map<String, dynamic> app) {
    var stage = app['stage']?.toString() ?? 'enquiry';
    final score = TextEditingController(text: app['score']?.toString() ?? '');
    final notes = TextEditingController(text: app['notes']?.toString() ?? '');
    final docs = <String, bool>{
      'Birth Certificate': true,
      'Previous Report Card': stage == 'offer' || stage == 'enrolled',
      'Transfer Certificate': false,
      'Address Proof': true,
    };

    showFormSheet<void>(
      context,
      title: '${app['name']} · ${app['gradeName']}',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Guardian: ${app['parentName']} (${app['parentPhone']}) · Source: ${app['source']}'),
            const SizedBox(height: 14),
            if (stage != 'enrolled')
              DropdownButtonFormField<String>(
                value: stage,
                decoration: const InputDecoration(labelText: 'Pipeline stage'),
                items: kAdmissionStages
                    .where((s) => s != 'enrolled')
                    .map((s) => DropdownMenuItem(value: s, child: Text(s.toUpperCase())))
                    .toList(),
                onChanged: (v) => setModal(() => stage = v ?? stage),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: score,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Assessment score (0–100)'),
            ),
            const SizedBox(height: 12),
            TextField(controller: notes, maxLines: 2, decoration: const InputDecoration(labelText: 'Counsellor notes')),
            const Divider(height: 24),
            const Text('Documents Checklist', style: TextStyle(fontWeight: FontWeight.w700)),
            ...docs.entries.map((d) => CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(d.key),
                  value: d.value,
                  onChanged: (v) => setModal(() => docs[d.key] = v == true),
                )),
            const SizedBox(height: 14),
            Row(
              children: [
                if (stage != 'enrolled')
                  Expanded(
                    child: FilledButton(
                      onPressed: () async {
                        if ((stage == 'offer' || stage == 'rejected') && stage != app['stage']) {
                          final ok = await confirmAction(
                            ctx,
                            title: 'Move applicant to ${stage.toUpperCase()}?',
                            message: 'Please confirm this admission decision.',
                          );
                          if (!ok) return;
                        }
                        try {
                          await widget.session.api.patch('/applicants/${app['id']}', body: {
                            'stage': stage,
                            'score': score.text.trim().isEmpty ? null : int.tryParse(score.text.trim()),
                            'notes': notes.text.trim(),
                          });
                          if (ctx.mounted) Navigator.pop(ctx);
                          showToast(context, 'Applicant updated');
                          _load();
                        } catch (e) {
                          showToast(ctx, e.toString(), error: true);
                        }
                      },
                      child: const Text('Save changes'),
                    ),
                  ),
                if (app['stage'] == 'offer') ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _openEnrollSheet(app);
                      },
                      child: const Text('Enrol as Student'),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openEnrollSheet(Map<String, dynamic> app) {
    final matching = _sections.where((s) => s['gradeId'] == app['gradeId']).toList();
    final pool = matching.isNotEmpty ? matching : _sections;
    var secId = pool.isNotEmpty ? pool.first['id'].toString() : '';
    final dob = TextEditingController(text: app['dob']?.toString() ?? '2014-05-10');
    var gender = app['gender']?.toString() ?? 'M';

    showFormSheet<void>(
      context,
      title: 'Enrol ${app['name']}',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              value: secId.isEmpty ? null : secId,
              decoration: const InputDecoration(labelText: 'Assign Section'),
              items: pool
                  .map((s) => DropdownMenuItem(value: s['id'].toString(), child: Text('Class ${s['label']}')))
                  .toList(),
              onChanged: (v) => setModal(() => secId = v ?? ''),
            ),
            const SizedBox(height: 12),
            TextField(controller: dob, decoration: const InputDecoration(labelText: 'Date of birth (YYYY-MM-DD)')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: gender,
              decoration: const InputDecoration(labelText: 'Gender'),
              items: const [
                DropdownMenuItem(value: 'M', child: Text('Male')),
                DropdownMenuItem(value: 'F', child: Text('Female')),
                DropdownMenuItem(value: 'X', child: Text('Other')),
              ],
              onChanged: (v) => setModal(() => gender = v ?? 'M'),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.post('/applicants/${app['id']}/enroll', body: {
                    'sectionId': secId,
                    'dob': dob.text.trim(),
                    'gender': gender,
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Student enrolled successfully!');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Confirm enrolment'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final byStage = (_stats?['byStage'] as Map?) ?? const {};
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'Admissions',
          subtitle: 'Enquiry to enrolment pipeline',
          actions: [
            if (widget.session.can('admissions:create'))
              FilledButton.icon(
                icon: const Icon(Icons.add, size: 17),
                label: const Text('New enquiry'),
                onPressed: _openNewEnquiry,
              ),
          ],
        ),
        KpiGrid(children: [
          KpiTile(label: 'Total applicants', value: '${_applicants.length}', icon: Icons.people_outline),
          KpiTile(label: 'Offers out', value: '${byStage['offer'] ?? 0}', tone: 'warning', icon: Icons.local_offer_outlined),
          KpiTile(
              label: 'Seats available',
              value: '${_stats?['seatsLeft'] ?? '—'} / ${_stats?['capacity'] ?? '—'}',
              tone: 'info',
              icon: Icons.event_seat_outlined),
          KpiTile(
              label: 'Conversion rate',
              value: '${_stats?['conversionPct'] ?? 0}%',
              tone: 'success',
              icon: Icons.trending_up),
        ]),
        const SizedBox(height: 14),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: const Text('All stages'),
              selected: _stage.isEmpty,
              onSelected: (_) {
                setState(() => _stage = '');
                _load();
              },
            ),
            ...kAdmissionStages.map((st) => ChoiceChip(
                  label: Text('$st (${byStage[st] ?? 0})'),
                  selected: _stage == st,
                  onSelected: (_) {
                    setState(() => _stage = st);
                    _load();
                  },
                )),
          ],
        ),
        const SizedBox(height: 14),
        if (_error != null) ErrorBanner(_error!, onRetry: _load),
        if (_loading)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
        else if (_applicants.isEmpty)
          const EmptyState(title: 'No applicants in this stage')
        else
          MgCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: _applicants
                  .map((a) => ListTile(
                        onTap: () => _openApplicantSheet(a),
                        title: Text('${a['name']} · ${a['gradeName']}'),
                        subtitle: Text(
                            'Parent: ${a['parentName']} (${a['parentPhone']}) · Score: ${a['score'] ?? '—'}'),
                        trailing: StatusBadge(a['stage']?.toString() ?? 'enquiry'),
                      ))
                  .toList(),
            ),
          ),
      ],
    );
  }
}

List<Map<String, dynamic>> _list(dynamic raw) =>
    raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];
