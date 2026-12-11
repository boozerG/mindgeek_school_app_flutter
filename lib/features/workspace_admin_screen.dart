import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/api_client.dart';
import '../core/session.dart';
import '../core/shared.dart';
import '../core/theme.dart';
import '../core/ui.dart';

/// Communication (`/communication`) — Announcements, Direct Message Threads, Delivery Stats.
class CommunicationView extends StatefulWidget {
  final SessionStore session;
  const CommunicationView({super.key, required this.session});

  @override
  State<CommunicationView> createState() => _CommunicationViewState();
}

class _CommunicationViewState extends State<CommunicationView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  bool _loading = true;
  List<Map<String, dynamic>> _announcements = [];
  List<Map<String, dynamic>> _threads = [];
  List<Map<String, dynamic>> _contacts = [];
  List<Map<String, dynamic>> _sections = [];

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
      api.get('/announcements').catchError((_) => const []),
      api.get('/threads').catchError((_) => const []),
      api.get('/messages/contacts').catchError((_) => const []),
      api.get('/sections').catchError((_) => const []),
    ]);
    _announcements = _list(res[0]);
    _threads = _list(res[1]);
    _contacts = _list(res[2]);
    _sections = _list(res[3]);
    if (mounted) setState(() => _loading = false);
  }

  void _openPostAnnouncement() {
    final isTeacher = widget.session.role == 'teacher';
    final title = TextEditingController();
    final body = TextEditingController();
    var audience = isTeacher ? 'section' : 'school';
    String? audienceId = _sections.isNotEmpty ? _sections.first['id'].toString() : null;
    final Set<String> channels = {'app', 'email'};
    var emergency = false;

    showFormSheet<void>(
      context,
      title: 'Post Announcement',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(controller: title, decoration: const InputDecoration(labelText: 'Title')),
            const SizedBox(height: 12),
            TextField(controller: body, maxLines: 4, decoration: const InputDecoration(labelText: 'Message body')),
            const SizedBox(height: 12),
            if (!isTeacher)
              DropdownButtonFormField<String>(
                value: audience,
                decoration: const InputDecoration(labelText: 'Audience'),
                items: kAudiences.map((a) => DropdownMenuItem(value: a, child: Text(a.toUpperCase()))).toList(),
                onChanged: (v) => setModal(() => audience = v ?? 'school'),
              ),
            if (audience == 'section' && _sections.isNotEmpty) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                value: audienceId,
                decoration: const InputDecoration(labelText: 'Section'),
                items: _sections
                    .map((s) => DropdownMenuItem(value: s['id'].toString(), child: Text('Class ${s['label']}')))
                    .toList(),
                onChanged: (v) => setModal(() => audienceId = v),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              children: kChannels
                  .map((ch) => FilterChip(
                        label: Text(ch.toUpperCase()),
                        selected: channels.contains(ch),
                        onSelected: (v) => setModal(() {
                          if (v) {
                            channels.add(ch);
                          } else if (channels.length > 1) {
                            channels.remove(ch);
                          }
                        }),
                      ))
                  .toList(),
            ),
            if (!isTeacher)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Emergency broadcast'),
                value: emergency,
                onChanged: (v) => setModal(() => emergency = v),
              ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.post('/announcements', body: cleanBody({
                    'title': title.text.trim(),
                    'body': body.text.trim(),
                    'audienceType': audience,
                    'audienceId': (audience == 'section' || audience == 'grade') ? audienceId : null,
                    'channels': channels.toList(),
                    'emergency': emergency,
                  }));
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Announcement published');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Publish'),
            ),
          ],
        ),
      ),
    );
  }

  void _openNewThread() {
    if (_contacts.isEmpty) {
      showToast(context, 'No messaging contacts available');
      return;
    }
    var recipientId = _contacts.first['id'].toString();
    final subject = TextEditingController();
    final body = TextEditingController();

    showFormSheet<void>(
      context,
      title: 'New Message',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              value: recipientId,
              decoration: const InputDecoration(labelText: 'To'),
              items: _contacts
                  .map((c) => DropdownMenuItem(
                        value: c['id'].toString(),
                        child: Text('${c['name']} (${c['role']})'),
                      ))
                  .toList(),
              onChanged: (v) => setModal(() => recipientId = v ?? recipientId),
            ),
            const SizedBox(height: 12),
            TextField(controller: subject, decoration: const InputDecoration(labelText: 'Subject')),
            const SizedBox(height: 12),
            TextField(controller: body, maxLines: 4, decoration: const InputDecoration(labelText: 'Message')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.post('/threads', body: {
                    'recipientId': recipientId,
                    'subject': subject.text.trim(),
                    'body': body.text.trim(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Message sent');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Send message'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openThreadChat(Map<String, dynamic> thread) async {
    final tid = thread['id'].toString();
    var msgs = _list(await widget.session.api.get('/threads/$tid/messages'));
    final replyCtrl = TextEditingController();

    await showFormSheet<void>(
      context,
      title: thread['subject']?.toString() ?? 'Conversation',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...msgs.map((m) {
              final mine = m['mine'] == true;
              return Align(
                alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: mine ? MgColors.of(ctx).primarySoft : MgColors.of(ctx).surface2,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${m['senderName']}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text('${m['body']}'),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: TextField(controller: replyCtrl, decoration: const InputDecoration(hintText: 'Write a reply...'))),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () async {
                    if (replyCtrl.text.trim().isEmpty) return;
                    msgs = _list(await widget.session.api.post('/threads/$tid/messages', body: {
                      'body': replyCtrl.text.trim(),
                    }));
                    replyCtrl.clear();
                    setModal(() {});
                  },
                  child: const Text('Send'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return Column(
      children: [
        TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Announcements'),
            Tab(text: 'Messages'),
            Tab(text: 'Delivery'),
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
                          title: 'School Notices & Circulars',
                          actions: [
                            if (s.can('communication:create'))
                              FilledButton.icon(
                                icon: const Icon(Icons.campaign_outlined, size: 17),
                                label: const Text('Post notice'),
                                onPressed: _openPostAnnouncement,
                              ),
                          ],
                        ),
                        if (_announcements.isEmpty)
                          const EmptyState(title: 'No announcements posted yet')
                        else
                          ..._announcements.map((a) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: MgCard(
                                  onTap: () async {
                                    if (a['read'] != true) {
                                      await s.api.post('/announcements/${a['id']}/read').catchError((_) => null);
                                      _load();
                                    }
                                  },
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          if (a['emergency'] == true) ...[
                                            const StatusBadge('EMERGENCY', tone: 'error'),
                                            const SizedBox(width: 6),
                                          ],
                                          Expanded(
                                            child: Text('${a['title']}',
                                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                          ),
                                          StatusBadge('${a['audienceLabel']}', tone: 'info'),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text('${a['body']}'),
                                      const SizedBox(height: 8),
                                      Text(
                                        'By ${a['author']} · ${a['publishAt'].toString().substring(0, 10)}'
                                        '${a['readCount'] != null ? ' · Read ${a['readCount']}/${a['audienceCount']}' : ''}',
                                        style: TextStyle(fontSize: 11.5, color: MgColors.of(context).muted),
                                      ),
                                    ],
                                  ),
                                ),
                              )),
                      ],
                    ),
                    ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        PageHeader(
                          title: 'Direct Messages',
                          actions: [
                            if (s.role != 'student')
                              FilledButton.icon(
                                icon: const Icon(Icons.edit_outlined, size: 17),
                                label: const Text('New message'),
                                onPressed: _openNewThread,
                              ),
                          ],
                        ),
                        if (_threads.isEmpty)
                          const EmptyState(title: 'No message threads yet')
                        else
                          MgCard(
                            child: Column(
                              children: _threads
                                  .map((t) => ListTile(
                                        onTap: () => _openThreadChat(t),
                                        title: Text('${t['subject']}'),
                                        subtitle: Text('${t['lastMessage']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                                        trailing: ((t['unread'] as num?) ?? 0) > 0
                                            ? StatusBadge('${t['unread']} new', tone: 'primary')
                                            : const Icon(Icons.chevron_right),
                                      ))
                                  .toList(),
                            ),
                          ),
                      ],
                    ),
                    ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        const PageHeader(title: 'Channel Delivery Summary'),
                        MgCard(
                          child: Column(
                            children: _announcements
                                .map((a) => ListTile(
                                      title: Text('${a['title']}'),
                                      subtitle: Text('Channels: ${(a['channels'] as List?)?.join(', ') ?? 'app'}'),
                                      trailing: Text('Read: ${a['readCount'] ?? (a['read'] == true ? 1 : 0)}'),
                                    ))
                                .toList(),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// Action Centre (`/workflow`) — Unified Approvals Inbox & Proactive Rule Alerts.
class WorkflowView extends StatefulWidget {
  final SessionStore session;
  const WorkflowView({super.key, required this.session});

  @override
  State<WorkflowView> createState() => _WorkflowViewState();
}

class _WorkflowViewState extends State<WorkflowView> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _inbox = [];
  List<Map<String, dynamic>> _alerts = [];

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
      final res = await widget.session.api.get('/workflow');
      if (res is Map) {
        _inbox = _list(res['inbox']);
        _alerts = _list(res['alerts']);
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'Action Centre',
          subtitle: '${_inbox.length} waiting on you · ${_alerts.length} school alert(s)',
        ),
        if (_error != null) ErrorBanner(_error!, onRetry: _load),
        if (_loading)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
        else ...[
          MgCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Waiting On You', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 8),
                if (_inbox.isEmpty)
                  const Text('Inbox zero — nothing pending your approval.')
                else
                  ..._inbox.map((item) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: StatusBadge('${item['kind']}'),
                        title: Text('${item['title']}'),
                        subtitle: Text('${item['detail']}'),
                        trailing: OutlinedButton(
                          onPressed: () => widget.session.navigate(item['link']?.toString() ?? '/dashboard'),
                          child: const Text('Review'),
                        ),
                      )),
              ],
            ),
          ),
          const SizedBox(height: 16),
          MgCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Attention Needed', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 8),
                if (_alerts.isEmpty)
                  const Text('No active operational alerts.')
                else
                  ..._alerts.map((al) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: StatusBadge('${al['severity']}', tone: al['severity']?.toString()),
                        title: Text('${al['title']} (${al['count']})'),
                        subtitle: Text('${al['detail']}'),
                        trailing: TextButton(
                          onPressed: () => widget.session.navigate(al['link']?.toString() ?? '/dashboard'),
                          child: const Text('Open'),
                        ),
                      )),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Analytics Reports (`/reports`) — 10 Permission-Filtered Reports + Charts + CSV Export.
class ReportsView extends StatefulWidget {
  final SessionStore session;
  const ReportsView({super.key, required this.session});

  @override
  State<ReportsView> createState() => _ReportsViewState();
}

class _ReportsViewState extends State<ReportsView> {
  bool _loading = true;
  List<Map<String, dynamic>> _catalog = [];
  String? _activeKey;
  Map<String, dynamic>? _report;
  String _from = DateTime.now().subtract(const Duration(days: 30)).toIso8601String().substring(0, 10);
  String _to = todayIso();

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    setState(() => _loading = true);
    _catalog = _list(await widget.session.api.get('/reports').catchError((_) => const []));
    if (_catalog.isNotEmpty) {
      _activeKey = _catalog.first['key'].toString();
      await _loadReport(_activeKey!);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadReport(String key) async {
    final item = _catalog.firstWhere((c) => c['key'] == key, orElse: () => const {});
    final ranged = item['ranged'] == true;
    final res = await widget.session.api.get(
      '/reports/$key',
      query: ranged ? {'from': _from, 'to': _to} : null,
    );
    if (res is Map) _report = Map<String, dynamic>.from(res);
  }

  String _fmtCell(dynamic val, String kind) {
    if (val == null) return '—';
    if (kind == 'paise' && val is num) return formatInr(val);
    if (kind == 'pct' && val is num) return '$val%';
    return val.toString();
  }

  @override
  Widget build(BuildContext context) {
    final cols = _list(_report?['columns']);
    final rows = _list(_report?['rows']);

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'Reports & Analytics',
          actions: [
            if (_activeKey != null)
              OutlinedButton.icon(
                icon: const Icon(Icons.download_outlined, size: 17),
                label: const Text('Export CSV'),
                onPressed: () async {
                  try {
                    final csv = await widget.session.api.get(
                      '/reports/$_activeKey',
                      query: {'format': 'csv', 'from': _from, 'to': _to},
                      rawText: true,
                    );
                    if (mounted) {
                      showCsvExportDialog(context, '${_report?['title'] ?? 'Report'} (CSV)', csv.toString());
                    }
                  } catch (e) {
                    showToast(context, e.toString(), error: true);
                  }
                },
              ),
          ],
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: _catalog
              .map((c) => ChoiceChip(
                    label: Text('${c['title']}'),
                    selected: _activeKey == c['key'],
                    onSelected: (_) async {
                      setState(() {
                        _activeKey = c['key'].toString();
                        _loading = true;
                      });
                      await _loadReport(_activeKey!);
                      if (mounted) setState(() => _loading = false);
                    },
                  ))
              .toList(),
        ),
        const SizedBox(height: 14),
        if (_loading)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
        else if (_report != null)
          MgCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${_report!['title']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                Text('${_report!['description']}', style: const TextStyle(fontSize: 12.5)),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: cols.map((c) => DataColumn(label: Text('${c['label']}'))).toList(),
                    rows: rows
                        .map((r) => DataRow(
                              cells: cols
                                  .map((c) => DataCell(Text(_fmtCell(r[c['key']], c['kind'].toString()))))
                                  .toList(),
                            ))
                        .toList(),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Events (`/events`) — School Calendar, Type Filters, Create Event, Parent RSVP & Consent, Roster.
class EventsView extends StatefulWidget {
  final SessionStore session;
  const EventsView({super.key, required this.session});

  @override
  State<EventsView> createState() => _EventsViewState();
}

class _EventsViewState extends State<EventsView> {
  String _typeFilter = 'All';
  final Map<String, String> _rsvp = {};
  final Set<String> _consented = {};
  final List<Map<String, dynamic>> _events = [
    {'id': 'ev1', 'title': 'Term II Parent-Teacher Meeting', 'type': 'Meeting', 'date': '2026-12-14', 'place': 'Main Auditorium', 'participants': ['Aarav Menon', 'Diya Nair']},
    {'id': 'ev2', 'title': 'Inter-House Athletics Meet', 'type': 'Sports', 'date': '2026-12-18', 'place': 'Sports Ground', 'participants': ['Aarav Menon']},
    {'id': 'ev3', 'title': 'Robotics & AI Showcase', 'type': 'Club', 'date': '2026-12-21', 'place': 'Innovation Lab', 'participants': ['Rohan Kulkarni']},
    {'id': 'ev4', 'title': 'Winter Cultural Fest', 'type': 'Cultural', 'date': '2026-12-23', 'place': 'Open Amphitheatre', 'participants': ['Ananya Sharma']},
    {'id': 'ev5', 'title': 'Winter Break Begins', 'type': 'Holiday', 'date': '2026-12-25', 'place': 'All Campuses', 'participants': <String>[]},
  ];

  void _openCreateEvent() {
    final title = TextEditingController();
    var type = 'Academic';
    final date = TextEditingController(text: todayIso());
    final place = TextEditingController(text: 'Main Hall');

    showFormSheet<void>(
      context,
      title: 'Create School Event',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(controller: title, decoration: const InputDecoration(labelText: 'Event title')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: type,
              decoration: const InputDecoration(labelText: 'Category'),
              items: ['Meeting', 'Exam', 'Sports', 'Cultural', 'Academic', 'Club', 'Holiday']
                  .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                  .toList(),
              onChanged: (v) => setModal(() => type = v ?? 'Academic'),
            ),
            const SizedBox(height: 12),
            TextField(controller: date, decoration: const InputDecoration(labelText: 'Date (YYYY-MM-DD)')),
            const SizedBox(height: 12),
            TextField(controller: place, decoration: const InputDecoration(labelText: 'Venue')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                setState(() {
                  _events.insert(0, {
                    'id': 'ev-${DateTime.now().millisecondsSinceEpoch}',
                    'title': title.text.trim(),
                    'type': type,
                    'date': date.text.trim(),
                    'place': place.text.trim(),
                    'participants': <String>[],
                  });
                });
                Navigator.pop(ctx);
                showToast(context, 'Event added to school calendar');
              },
              child: const Text('Add event'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.session.role;
    final canCreate = role == 'admin' || role == 'teacher' || role == 'superadmin';
    final types = ['All', 'Meeting', 'Sports', 'Cultural', 'Academic', 'Club', 'Holiday'];
    final visible = _typeFilter == 'All' ? _events : _events.where((e) => e['type'] == _typeFilter).toList();

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'Events & Calendar',
          actions: [
            if (canCreate)
              FilledButton.icon(
                icon: const Icon(Icons.add, size: 17),
                label: const Text('Create event'),
                onPressed: _openCreateEvent,
              ),
          ],
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: types
              .map((t) => ChoiceChip(
                    label: Text(t),
                    selected: _typeFilter == t,
                    onSelected: (_) => setState(() => _typeFilter = t),
                  ))
              .toList(),
        ),
        const SizedBox(height: 14),
        ...visible.map((ev) {
          final id = ev['id'].toString();
          final type = ev['type'].toString();
          final needsConsent = ['Sports', 'Cultural', 'Club'].contains(type);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: MgCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: Text('${ev['title']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
                      StatusBadge(type),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('${ev['date']} · ${ev['place']}'),
                  if (role == 'parent') ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ChoiceChip(
                          label: const Text('Attending'),
                          selected: _rsvp[id] == 'yes',
                          onSelected: (_) => setState(() => _rsvp[id] = 'yes'),
                        ),
                        ChoiceChip(
                          label: const Text('Not attending'),
                          selected: _rsvp[id] == 'no',
                          onSelected: (_) => setState(() => _rsvp[id] = 'no'),
                        ),
                        if (needsConsent)
                          FilterChip(
                            label: const Text('Parental consent granted'),
                            selected: _consented.contains(id),
                            onSelected: (v) => setState(() => v ? _consented.add(id) : _consented.remove(id)),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}

/// Mindgeek AI (`/ai`) — Role-adapted AI Tutor, Parent Helper, and Staff Workspace.
class AiView extends StatefulWidget {
  final SessionStore session;
  const AiView({super.key, required this.session});

  @override
  State<AiView> createState() => _AiViewState();
}

class _AiViewState extends State<AiView> {
  final _promptCtrl = TextEditingController();
  final List<({bool user, String text})> _messages = [];

  List<({String label, String prompt})> _templatesFor(String role) => switch (role) {
        'student' => [
            (label: 'Explain concept', prompt: 'Explain Newton’s second law with a cricket example.'),
            (label: 'Quiz me', prompt: 'Give me 3 practice questions on quadratic equations.'),
            (label: 'Revision plan', prompt: 'Build a 5-day revision schedule for my upcoming exams.'),
          ],
        'parent' => [
            (label: 'Child summary', prompt: 'Summarize how I can support my child’s exam preparation at home.'),
            (label: 'Draft teacher note', prompt: 'Draft a polite message to the class teacher requesting a meeting.'),
          ],
        _ => [
            (label: 'Lesson plan', prompt: 'Create a 40-minute interactive lesson plan on Photosynthesis.'),
            (label: 'Question paper', prompt: 'Draft a 20-mark unit test rubric for Grade X Mathematics.'),
            (label: 'Parent circular', prompt: 'Write a warm school announcement for the Winter Science Exhibition.'),
          ],
      };

  void _send(String prompt) {
    final text = prompt.trim();
    if (text.isEmpty) return;
    final role = widget.session.role;
    String reply;
    if (role == 'teacher' && RegExp(r'payroll|salary|fee due', caseSensitive: false).hasMatch(text)) {
      reply = 'Access policy: Teacher workspace AI only accesses academic & classroom context, never staff payroll or family fee ledgers.';
    } else if (role == 'student') {
      reply = 'Here is a step-by-step study guide for "$text":\n1. Break the core formula/idea into first principles.\n2. Work through one solved example without looking at notes.\n3. Try two timed practice problems and check units.';
    } else {
      reply = 'Draft prepared for "${widget.session.tenantName}":\n\nDear School Community,\nRegarding "$text" — please find the structured outline ready for review and customization before publishing.';
    }
    setState(() {
      _messages.add((user: true, text: text));
      _messages.add((user: false, text: reply));
      _promptCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.session.role;
    final modeTitle = role == 'student'
        ? 'Mindgeek AI Tutor'
        : role == 'parent'
            ? 'Mindgeek Parent Helper'
            : 'Mindgeek Staff AI Workspace';

    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: modeTitle,
            subtitle: 'Role-scoped assistant for ${widget.session.tenantName}',
            actions: [
              if (_messages.isNotEmpty)
                OutlinedButton(
                  onPressed: () => setState(() => _messages.clear()),
                  child: const Text('Clear chat'),
                ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _templatesFor(role)
                .map((t) => ActionChip(label: Text(t.label), onPressed: () => _send(t.prompt)))
                .toList(),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _messages.isEmpty
                ? const EmptyState(
                    icon: Icons.auto_awesome_outlined,
                    title: 'Pick a prompt template above or ask anything below',
                  )
                : ListView.builder(
                    itemCount: _messages.length,
                    itemBuilder: (ctx, i) {
                      final m = _messages[i];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: MgCard(
                          color: m.user ? MgColors.of(ctx).primarySoft : null,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.user ? 'You' : 'Mindgeek AI',
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 4),
                              Text(m.text),
                              if (!m.user)
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    TextButton.icon(
                                      icon: const Icon(Icons.copy, size: 15),
                                      label: const Text('Copy'),
                                      onPressed: () {
                                        Clipboard.setData(ClipboardData(text: m.text));
                                        showToast(context, 'Copied to clipboard');
                                      },
                                    ),
                                    if (role == 'admin' || role == 'teacher')
                                      TextButton(
                                        onPressed: () => widget.session.navigate('/communication'),
                                        child: const Text('Use in notice'),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _promptCtrl,
                  decoration: const InputDecoration(hintText: 'Ask Mindgeek AI...'),
                  onSubmitted: _send,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => _send(_promptCtrl.text),
                child: const Text('Send'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Settings (`/settings`) — School Profile, Branding/Theme, Campuses & Years, Users, Roles 17x5 Matrix, Security/MFA/Sessions, Audit Logs.
class SettingsView extends StatefulWidget {
  final SessionStore session;
  const SettingsView({super.key, required this.session});

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 7, vsync: this);
  bool _loading = true;
  Map<String, dynamic>? _school;
  List<Map<String, dynamic>> _campuses = [];
  List<Map<String, dynamic>> _years = [];
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _roles = [];
  List<Map<String, dynamic>> _sessions = [];
  List<Map<String, dynamic>> _audits = [];
  String? _selectedRoleId;

  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  String _board = 'CBSE';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _cityCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = widget.session.api;
    final isPlat = widget.session.isPlatformAdmin;
    final res = await Future.wait([
      isPlat ? Future.value(null) : api.get('/school').catchError((_) => null),
      isPlat ? Future.value(const []) : api.get('/campuses').catchError((_) => const []),
      isPlat ? Future.value(const []) : api.get('/academic-years').catchError((_) => const []),
      isPlat ? Future.value(const []) : api.get('/users').catchError((_) => const []),
      isPlat ? Future.value(const []) : api.get('/roles').catchError((_) => const []),
      api.get('/auth/sessions').catchError((_) => const []),
      isPlat ? Future.value(const []) : api.get('/audit-logs', query: {'limit': 40}).catchError((_) => const []),
    ]);

    if (res[0] is Map) {
      _school = Map<String, dynamic>.from(res[0] as Map);
      _nameCtrl.text = _school!['name']?.toString() ?? '';
      _emailCtrl.text = _school!['email']?.toString() ?? '';
      _phoneCtrl.text = _school!['phone']?.toString() ?? '';
      _cityCtrl.text = _school!['city']?.toString() ?? '';
      final b = _school!['board']?.toString() ?? 'CBSE';
      if (kBoards.contains(b)) _board = b;
    }
    _campuses = _list(res[1]);
    _years = _list(res[2]);
    _users = _list(res[3]);
    _roles = _list(res[4]);
    if (_roles.isNotEmpty) _selectedRoleId ??= _roles.first['id'].toString();
    _sessions = _list(res[5]);
    _audits = _list(res[6]);
    if (mounted) setState(() => _loading = false);
  }

  void _openInviteUser() {
    final name = TextEditingController();
    final email = TextEditingController();
    final selectedRoles = <String>{'teacher'};

    showFormSheet<void>(
      context,
      title: 'Invite User',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Full name')),
            const SizedBox(height: 12),
            TextField(controller: email, decoration: const InputDecoration(labelText: 'Email')),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _roles.map((r) {
                final k = r['key'].toString();
                return FilterChip(
                  label: Text('${r['name']}'),
                  selected: selectedRoles.contains(k),
                  onSelected: (v) => setModal(() => v ? selectedRoles.add(k) : selectedRoles.remove(k)),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.post('/users/invite', body: {
                    'name': name.text.trim(),
                    'email': email.text.trim(),
                    'roles': selectedRoles.toList(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Invitation sent');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Send invitation'),
            ),
          ],
        ),
      ),
    );
  }

  void _openMfaFlow() async {
    final s = widget.session;
    if (s.mfaEnabled) {
      final code = TextEditingController();
      showFormSheet<void>(
        context,
        title: 'Disable Two-Factor Authentication',
        builder: (ctx) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(controller: code, maxLength: 6, decoration: const InputDecoration(labelText: 'Current 6-digit TOTP code')),
            FilledButton(
              onPressed: () async {
                try {
                  await s.api.post('/auth/mfa/disable', body: {'code': code.text.trim()});
                  await s.reloadUser();
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, '2FA disabled');
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Disable 2FA'),
            ),
          ],
        ),
      );
    } else {
      try {
        final setup = Map<String, dynamic>.from(await s.api.post('/auth/mfa/setup') as Map);
        final code = TextEditingController();
        if (!mounted) return;
        showFormSheet<void>(
          context,
          title: 'Enable Authenticator 2FA',
          builder: (ctx) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Add this secret key in Google Authenticator / Authy:'),
              const SizedBox(height: 8),
              SelectableText('${setup['secret']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 12),
              TextField(controller: code, maxLength: 6, decoration: const InputDecoration(labelText: '6-digit verification code')),
              FilledButton(
                onPressed: () async {
                  try {
                    await s.api.post('/auth/mfa/enable', body: {'code': code.text.trim()});
                    await s.reloadUser();
                    if (ctx.mounted) Navigator.pop(ctx);
                    showToast(context, 'Two-factor authentication enabled!');
                  } catch (e) {
                    showToast(ctx, e.toString(), error: true);
                  }
                },
                child: const Text('Verify & enable'),
              ),
            ],
          ),
        );
      } catch (e) {
        showToast(context, e.toString(), error: true);
      }
    }
  }

  void _openChangePassword() {
    final cur = TextEditingController();
    final next = TextEditingController();
    showFormSheet<void>(
      context,
      title: 'Change Password',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: cur, obscureText: true, decoration: const InputDecoration(labelText: 'Current password')),
          const SizedBox(height: 12),
          TextField(controller: next, obscureText: true, decoration: const InputDecoration(labelText: 'New password (10+ chars, letters & numbers)')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              final err = validateStrongPassword(next.text);
              if (err != null) {
                showToast(ctx, err, error: true);
                return;
              }
              try {
                await widget.session.api.post('/auth/password/change', body: {
                  'currentPassword': cur.text,
                  'password': next.text,
                });
                if (ctx.mounted) Navigator.pop(ctx);
                showToast(context, 'Password changed');
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: const Text('Update password'),
          ),
        ],
      ),
    );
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
            Tab(text: 'Branding & Theme'),
            Tab(text: 'School Profile'),
            Tab(text: 'Campuses & Years'),
            Tab(text: 'Users'),
            Tab(text: 'Roles & Permissions'),
            Tab(text: 'Security & Sessions'),
            Tab(text: 'Audit & Integrations'),
          ],
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  controller: _tabs,
                  children: [
                    _buildBrandingTab(s),
                    _buildProfileTab(s),
                    _buildCampusesTab(s),
                    _buildUsersTab(s),
                    _buildRolesTab(s),
                    _buildSecurityTab(s),
                    _buildAuditTab(),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildBrandingTab(SessionStore s) {
    final urlCtrl = TextEditingController(text: s.api.baseUrl);
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const PageHeader(title: 'Appearance & Server', subtitle: 'Persisted across sessions'),
        MgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Theme Mode', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                  ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                  ButtonSegment(value: ThemeMode.system, label: Text('System')),
                ],
                selected: {s.themeMode},
                onSelectionChanged: (v) => s.setThemeMode(v.first),
              ),
              const SizedBox(height: 16),
              const Text('Base Surface Palette', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: kBasePresets.entries
                    .map((e) => ChoiceChip(
                          label: Text(e.value.label),
                          selected: s.basePreset == e.key,
                          onSelected: (_) => s.setBasePreset(e.key),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 16),
              const Text('Brand Accent Preset', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: kAccentPresets.entries
                    .map((e) => ChoiceChip(
                          label: Text(e.value.label),
                          selected: s.accentPreset == e.key,
                          onSelected: (_) => s.setAccentPreset(e.key),
                        ))
                    .toList(),
              ),
              const Divider(height: 28),
              const Text('Mindgeek API Base URL', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: TextField(controller: urlCtrl)),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () async {
                      await s.api.setBaseUrl(urlCtrl.text);
                      showToast(context, 'Updated server URL to ${s.api.baseUrl}');
                    },
                    child: const Text('Save URL'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProfileTab(SessionStore s) {
    if (_school == null) {
      return const Padding(padding: EdgeInsets.all(18), child: EmptyState(title: 'Not linked to a tenant school'));
    }
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const PageHeader(title: 'School Profile'),
        MgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'School name')),
              const SizedBox(height: 12),
              TextField(controller: _emailCtrl, decoration: const InputDecoration(labelText: 'Official email')),
              const SizedBox(height: 12),
              TextField(controller: _phoneCtrl, decoration: const InputDecoration(labelText: 'Phone')),
              const SizedBox(height: 12),
              TextField(controller: _cityCtrl, decoration: const InputDecoration(labelText: 'City')),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _board,
                decoration: const InputDecoration(labelText: 'Board'),
                items: kBoards.map((b) => DropdownMenuItem(value: b, child: Text(b))).toList(),
                onChanged: (v) => setState(() => _board = v ?? 'CBSE'),
              ),
              const SizedBox(height: 16),
              if (s.can('settings:edit'))
                FilledButton(
                  onPressed: () async {
                    try {
                      await s.api.patch('/school', body: {
                        'name': _nameCtrl.text.trim(),
                        'email': _emailCtrl.text.trim(),
                        'phone': _phoneCtrl.text.trim(),
                        'city': _cityCtrl.text.trim(),
                        'board': _board,
                      });
                      showToast(context, 'School profile saved');
                    } catch (e) {
                      showToast(context, e.toString(), error: true);
                    }
                  },
                  child: const Text('Save school profile'),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCampusesTab(SessionStore s) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'Campuses & Academic Years',
          actions: [
            if (s.can('settings:edit'))
              OutlinedButton(
                onPressed: () {
                  final name = TextEditingController();
                  final code = TextEditingController();
                  showFormSheet<void>(
                    context,
                    title: 'Add Campus',
                    builder: (ctx) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(controller: name, decoration: const InputDecoration(labelText: 'Campus name')),
                        const SizedBox(height: 12),
                        TextField(controller: code, decoration: const InputDecoration(labelText: 'Code (e.g. NORTH)')),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () async {
                            try {
                              await s.api.post('/campuses', body: {
                                'name': name.text.trim(),
                                'code': code.text.trim(),
                              });
                              if (ctx.mounted) Navigator.pop(ctx);
                              await s.loadSchoolContext();
                              _load();
                            } catch (e) {
                              showToast(ctx, e.toString(), error: true);
                            }
                          },
                          child: const Text('Create campus'),
                        ),
                      ],
                    ),
                  );
                },
                child: const Text('+ Campus'),
              ),
          ],
        ),
        MgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Campuses', style: TextStyle(fontWeight: FontWeight.w700)),
              ..._campuses.map((c) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${c['name']} (${c['code']})'),
                    trailing: c['isPrimary'] == true
                        ? const StatusBadge('Primary', tone: 'primary')
                        : (s.can('settings:edit')
                            ? TextButton(
                                onPressed: () async {
                                  await s.api.patch('/campuses/${c['id']}', body: {'isPrimary': true});
                                  _load();
                                },
                                child: const Text('Make primary'),
                              )
                            : null),
                  )),
              const Divider(),
              const Text('Academic Years', style: TextStyle(fontWeight: FontWeight.w700)),
              ..._years.map((y) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${y['name']}'),
                    subtitle: Text('${y['startsOn']} → ${y['endsOn']}'),
                    trailing: y['isCurrent'] == true
                        ? const StatusBadge('Current', tone: 'success')
                        : (s.can('settings:edit')
                            ? OutlinedButton(
                                onPressed: () async {
                                  await s.api.post('/academic-years/${y['id']}/current');
                                  await s.loadSchoolContext();
                                  _load();
                                },
                                child: const Text('Set current'),
                              )
                            : null),
                  )),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildUsersTab(SessionStore s) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'Users & Accounts',
          actions: [
            if (s.can('users:create'))
              FilledButton.icon(
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 17),
                label: const Text('Invite user'),
                onPressed: _openInviteUser,
              ),
          ],
        ),
        MgCard(
          child: Column(
            children: _users
                .map((u) => ListTile(
                      title: Text('${u['name']} · ${u['email']}'),
                      subtitle: Text('Roles: ${_list(u['roles']).map((r) => r['name']).join(', ')}'),
                      trailing: Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          StatusBadge(u['status']?.toString() ?? 'active'),
                          if (s.can('users:edit') && u['id'] != s.userId)
                            TextButton(
                              onPressed: () async {
                                final next = u['status'] == 'deactivated' ? 'active' : 'deactivated';
                                await s.api.patch('/users/${u['id']}', body: {'status': next});
                                _load();
                              },
                              child: Text(u['status'] == 'deactivated' ? 'Activate' : 'Deactivate'),
                            ),
                        ],
                      ),
                    ))
                .toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildRolesTab(SessionStore s) {
    if (_roles.isEmpty) return const EmptyState(title: 'No roles loaded');
    final activeRole = _roles.firstWhere((r) => r['id'].toString() == _selectedRoleId, orElse: () => _roles.first);
    final perms = Set<String>.from((activeRole['permissions'] as List?)?.map((e) => e.toString()) ?? const []);

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'Roles & 17×5 Permission Matrix',
          actions: [
            if (s.can('users:edit'))
              FilledButton(
                onPressed: () async {
                  try {
                    await s.api.put('/roles/${activeRole['id']}/permissions', body: {
                      'permissions': perms.toList(),
                    });
                    showToast(context, 'Permissions saved for ${activeRole['name']}');
                    _load();
                  } catch (e) {
                    showToast(context, e.toString(), error: true);
                  }
                },
                child: const Text('Save matrix'),
              ),
          ],
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: _roles
              .map((r) => ChoiceChip(
                    label: Text('${r['name']} (${r['userCount']})'),
                    selected: activeRole['id'] == r['id'],
                    onSelected: (_) => setState(() => _selectedRoleId = r['id'].toString()),
                  ))
              .toList(),
        ),
        const SizedBox(height: 12),
        MgCard(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: [
                const DataColumn(label: Text('Module')),
                ...kActions.map((a) => DataColumn(label: Text(a.toUpperCase()))),
              ],
              rows: kModules.map((m) {
                return DataRow(
                  cells: [
                    DataCell(Text(m.label, style: const TextStyle(fontWeight: FontWeight.w600))),
                    ...kActions.map((act) {
                      final key = '${m.key}:$act';
                      return DataCell(
                        Checkbox(
                          value: perms.contains(key),
                          onChanged: s.can('users:edit')
                              ? (v) {
                                  setState(() {
                                    if (v == true) {
                                      perms.add(key);
                                    } else {
                                      perms.remove(key);
                                    }
                                    activeRole['permissions'] = perms.toList();
                                  });
                                }
                              : null,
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

  Widget _buildSecurityTab(SessionStore s) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'Account Security & Active Sessions',
          actions: [
            OutlinedButton(onPressed: _openChangePassword, child: const Text('Change password')),
            FilledButton(
              onPressed: _openMfaFlow,
              child: Text(s.mfaEnabled ? 'Disable 2FA' : 'Enable TOTP 2FA'),
            ),
          ],
        ),
        MgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Signed-in Devices', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              ..._sessions.map((sess) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${sess['userAgent'] ?? 'Device'} ${sess['current'] == true ? '(This device)' : ''}'),
                    subtitle: Text('IP: ${sess['ip'] ?? '—'} · Last active: ${sess['lastUsedAt'].toString().substring(0, 10)}'),
                    trailing: sess['current'] == true
                        ? const StatusBadge('Current', tone: 'success')
                        : TextButton(
                            onPressed: () async {
                              await s.api.delete('/auth/sessions/${sess['id']}');
                              _load();
                            },
                            child: const Text('Revoke'),
                          ),
                  )),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAuditTab() {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const PageHeader(title: 'Integrations & Audit Trail'),
        const MgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Connected Ecosystem Adapters', style: TextStyle(fontWeight: FontWeight.w700)),
              SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Chip(label: Text('UPI / Razorpay Gateway')),
                  Chip(label: Text('Google Workspace SSO')),
                  Chip(label: Text('SMTP Transactional Mail')),
                  Chip(label: Text('WhatsApp Business Alerts')),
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
              const Text('Recent Audit Events', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (_audits.isEmpty)
                const Text('No audit entries.')
              else
                ..._audits.map((a) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('${a['action']} · ${a['entity'] ?? ''}'),
                      subtitle: Text('${a['createdAt'].toString().substring(0, 19)} · IP ${a['ip'] ?? '—'}'),
                    )),
            ],
          ),
        ),
      ],
    );
  }
}

/// Platform Superadmin (`/saas`) — Tenants KPIs, Provision School, Plan/Feature Flags, Cross-Tenant Audit.
class SaasView extends StatefulWidget {
  final SessionStore session;
  const SaasView({super.key, required this.session});

  @override
  State<SaasView> createState() => _SaasViewState();
}

class _SaasViewState extends State<SaasView> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _overview;
  List<Map<String, dynamic>> _tenants = [];
  List<Map<String, dynamic>> _audit = [];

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
        api.get('/platform/tenants/overview'),
        api.get('/platform/tenants'),
        api.get('/platform/tenants/audit'),
      ]);
      if (res[0] is Map) _overview = Map<String, dynamic>.from(res[0] as Map);
      _tenants = _list(res[1]);
      _audit = _list(res[2]);
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openProvisionTenant() {
    final name = TextEditingController();
    final slug = TextEditingController();
    var plan = 'growth';
    final ownerName = TextEditingController();
    final ownerEmail = TextEditingController();

    showFormSheet<void>(
      context,
      title: 'Provision New School Tenant',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'School name'),
              onChanged: (v) {
                slug.text = v.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');
              },
            ),
            const SizedBox(height: 12),
            TextField(controller: slug, decoration: const InputDecoration(labelText: 'Workspace slug')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: plan,
              decoration: const InputDecoration(labelText: 'Subscription Plan'),
              items: ['starter', 'growth', 'enterprise']
                  .map((p) => DropdownMenuItem(value: p, child: Text(p.toUpperCase())))
                  .toList(),
              onChanged: (v) => setModal(() => plan = v ?? 'growth'),
            ),
            const SizedBox(height: 12),
            TextField(controller: ownerName, decoration: const InputDecoration(labelText: 'Owner full name')),
            const SizedBox(height: 12),
            TextField(controller: ownerEmail, decoration: const InputDecoration(labelText: 'Owner email')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.post('/platform/tenants', body: {
                    'name': name.text.trim(),
                    'slug': slug.text.trim(),
                    'plan': plan,
                    'owner': {
                      'name': ownerName.text.trim(),
                      'email': ownerEmail.text.trim(),
                    },
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'School provisioned & owner invited');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Provision school'),
            ),
          ],
        ),
      ),
    );
  }

  void _openTenantManage(Map<String, dynamic> t) {
    var plan = t['plan']?.toString() ?? 'growth';
    var status = t['status']?.toString() ?? 'active';
    final features = Map<String, bool>.from(
      ((t['features'] as Map?) ?? const {'lms': true, 'transport': true, 'hostel': true, 'ai': true})
          .map((k, v) => MapEntry(k.toString(), v == true)),
    );

    showFormSheet<void>(
      context,
      title: '${t['name']} (${t['slug']})',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              value: plan,
              decoration: const InputDecoration(labelText: 'Plan'),
              items: ['starter', 'growth', 'enterprise']
                  .map((p) => DropdownMenuItem(value: p, child: Text(p.toUpperCase())))
                  .toList(),
              onChanged: (v) => setModal(() => plan = v ?? plan),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: status,
              decoration: const InputDecoration(labelText: 'Tenant Status'),
              items: ['active', 'trial', 'suspended']
                  .map((st) => DropdownMenuItem(value: st, child: Text(st.toUpperCase())))
                  .toList(),
              onChanged: (v) => setModal(() => status = v ?? status),
            ),
            const SizedBox(height: 12),
            const Text('Feature Flags', style: TextStyle(fontWeight: FontWeight.w700)),
            ...['lms', 'transport', 'hostel', 'ai'].map((f) => SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(f.toUpperCase()),
                  value: features[f] ?? true,
                  onChanged: (v) => setModal(() => features[f] = v),
                )),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.patch('/platform/tenants/${t['id']}', body: {
                    'plan': plan,
                    'status': status,
                    'features': features,
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Tenant updated');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Save tenant settings'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'Mindgeek SaaS Platform',
          subtitle: 'Multi-tenant school control plane',
          actions: [
            FilledButton.icon(
              icon: const Icon(Icons.add_business_outlined, size: 17),
              label: const Text('Onboard school'),
              onPressed: _openProvisionTenant,
            ),
          ],
        ),
        if (_error != null) ErrorBanner(_error!, onRetry: _load),
        if (_loading)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
        else ...[
          KpiGrid(children: [
            KpiTile(label: 'Total schools', value: '${_overview?['tenants'] ?? 0}', icon: Icons.apartment_outlined),
            KpiTile(label: 'Active / Trial', value: '${_overview?['active'] ?? 0} / ${_overview?['trial'] ?? 0}', tone: 'success'),
            KpiTile(label: 'Total students', value: '${_overview?['students'] ?? 0}', tone: 'info'),
            KpiTile(label: 'Platform users', value: '${_overview?['users'] ?? 0}', tone: 'primary'),
          ]),
          const SizedBox(height: 16),
          MgCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Provisioned Schools', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                ..._tenants.map((t) => ListTile(
                      onTap: () => _openTenantManage(t),
                      contentPadding: EdgeInsets.zero,
                      title: Text('${t['name']} (${t['slug']})'),
                      subtitle: Text('Plan: ${t['plan']} · ${t['students']} students · ${t['staff']} staff · ${t['users']} users'),
                      trailing: StatusBadge(t['status']?.toString() ?? 'active'),
                    )),
              ],
            ),
          ),
          const SizedBox(height: 16),
          MgCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Cross-Tenant Platform Audit', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                ..._audit.take(15).map((a) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('${a['tenant']} · ${a['action']}'),
                      subtitle: Text('${a['at']}'),
                    )),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

List<Map<String, dynamic>> _list(dynamic raw) =>
    raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];
