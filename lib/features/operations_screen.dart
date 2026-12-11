import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/session.dart';
import '../core/shared.dart';
import '../core/ui.dart';

/// Library (`/library`) — Catalogue, Issue Loans, Renew & Return with live fine preview.
class LibraryView extends StatefulWidget {
  final SessionStore session;
  const LibraryView({super.key, required this.session});

  @override
  State<LibraryView> createState() => _LibraryViewState();
}

class _LibraryViewState extends State<LibraryView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  final _qCtrl = TextEditingController();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _books = [];
  List<Map<String, dynamic>> _loans = [];
  List<Map<String, dynamic>> _students = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _qCtrl.dispose();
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
        api.get('/library/books', query: {'q': _qCtrl.text.trim()}),
        api.get('/library/loans', query: {'open': '1'}),
        widget.session.can('library:edit')
            ? api.get('/students', query: {'pageSize': 80}).catchError((_) => null)
            : Future.value(null),
      ]);
      _books = _list(res[0]);
      _loans = _list(res[1]);
      if (res[2] is Map) _students = _list((res[2] as Map)['items']);
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openAddBook() {
    final title = TextEditingController();
    final author = TextEditingController();
    final isbn = TextEditingController();
    final cat = TextEditingController(text: 'Science');
    final price = TextEditingController(text: '450');
    final copies = TextEditingController(text: '3');

    showFormSheet<void>(
      context,
      title: 'Add Book to Catalogue',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: title, decoration: const InputDecoration(labelText: 'Title')),
          const SizedBox(height: 12),
          TextField(controller: author, decoration: const InputDecoration(labelText: 'Author')),
          const SizedBox(height: 12),
          TextField(controller: isbn, decoration: const InputDecoration(labelText: 'ISBN (optional, 10–17 chars)')),
          const SizedBox(height: 12),
          TextField(controller: cat, decoration: const InputDecoration(labelText: 'Category')),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: TextField(controller: price, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Price (₹)'))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: copies, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Copies'))),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                await widget.session.api.post('/library/books', body: cleanBody({
                  'title': title.text.trim(),
                  'author': author.text.trim(),
                  'isbn': isbn.text.trim().isEmpty ? null : isbn.text.trim(),
                  'category': cat.text.trim(),
                  'pricePaise': parseRupeesToPaise(price.text),
                  'copies': int.tryParse(copies.text) ?? 1,
                }));
                if (ctx.mounted) Navigator.pop(ctx);
                showToast(context, 'Book added');
                _load();
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: const Text('Save book'),
          ),
        ],
      ),
    );
  }

  void _openIssueLoan(Map<String, dynamic> book) {
    if (_students.isEmpty) {
      showToast(context, 'No active students found');
      return;
    }
    var sid = _students.first['id'].toString();
    showFormSheet<void>(
      context,
      title: 'Issue Book · ${book['title']}',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Loan duration: $kLibraryLoanDays days (Max $kLibraryMaxLoans active books/student)'),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: sid,
              decoration: const InputDecoration(labelText: 'Student'),
              items: _students
                  .map((s) => DropdownMenuItem(
                        value: s['id'].toString(),
                        child: Text('${s['name']} (${s['admissionNo']})'),
                      ))
                  .toList(),
              onChanged: (v) => setModal(() => sid = v ?? sid),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.post('/library/loans', body: {
                    'bookId': book['id'],
                    'studentId': sid,
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Book issued');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Issue loan'),
            ),
          ],
        ),
      ),
    );
  }

  void _openReturnSheet(Map<String, dynamic> loan) {
    var condition = 'good';
    final book = _books.where((b) => b['id'] == loan['bookId']).firstOrNull;
    final pricePaise = ((book?['pricePaise'] as num?) ?? 40000).round();

    showFormSheet<void>(
      context,
      title: 'Return Book · ${loan['bookTitle']}',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final estFine = libraryFine(loan['dueOn'].toString(), todayIso(), condition, pricePaise);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Student: ${loan['studentName']} · Due: ${loan['dueOn']}'),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: condition,
                decoration: const InputDecoration(labelText: 'Return condition'),
                items: const [
                  DropdownMenuItem(value: 'good', child: Text('Good condition')),
                  DropdownMenuItem(value: 'damaged', child: Text('Damaged (50% penalty)')),
                  DropdownMenuItem(value: 'lost', child: Text('Lost (100% replacement)')),
                ],
                onChanged: (v) => setModal(() => condition = v ?? 'good'),
              ),
              const SizedBox(height: 12),
              Text(
                'Estimated fine: ${formatInr(estFine)}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  try {
                    await widget.session.api.post('/library/loans/${loan['id']}/return', body: {
                      'condition': condition,
                    });
                    if (ctx.mounted) Navigator.pop(ctx);
                    showToast(context, 'Book returned');
                    _load();
                  } catch (e) {
                    showToast(ctx, e.toString(), error: true);
                  }
                },
                child: const Text('Confirm return'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final canEdit = s.can('library:edit');

    return Column(
      children: [
        TabBar(
          controller: _tabs,
          tabs: [
            const Tab(text: 'Catalogue'),
            Tab(text: 'Active Loans (${_loans.length})'),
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
                          title: 'Library Catalogue',
                          actions: [
                            if (s.can('library:create'))
                              FilledButton.icon(
                                icon: const Icon(Icons.add, size: 17),
                                label: const Text('Add book'),
                                onPressed: _openAddBook,
                              ),
                          ],
                        ),
                        TextField(
                          controller: _qCtrl,
                          decoration: InputDecoration(
                            hintText: 'Search title, author, ISBN...',
                            prefixIcon: const Icon(Icons.search, size: 18),
                            suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward, size: 18), onPressed: _load),
                          ),
                          onSubmitted: (_) => _load(),
                        ),
                        const SizedBox(height: 12),
                        if (_error != null) ErrorBanner(_error!, onRetry: _load),
                        MgCard(
                          child: Column(
                            children: _books.isEmpty
                                ? [const Padding(padding: EdgeInsets.all(16), child: Text('No books found.'))]
                                : _books
                                    .map((b) => ListTile(
                                          title: Text('${b['title']} · ${b['author']}'),
                                          subtitle: Text('${b['category']} · ${formatInr(b['pricePaise'] as num?)} · Available: ${b['available']}/${b['copies']}'),
                                          trailing: canEdit && ((b['available'] as num?) ?? 0) > 0
                                              ? OutlinedButton(
                                                  onPressed: () => _openIssueLoan(b),
                                                  child: const Text('Issue'),
                                                )
                                              : StatusBadge(((b['available'] as num?) ?? 0) > 0 ? 'Available' : 'Out'),
                                        ))
                                    .toList(),
                          ),
                        ),
                      ],
                    ),
                    ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        const PageHeader(title: 'Issued Loans'),
                        if (_loans.isEmpty)
                          const EmptyState(title: 'No open loans')
                        else
                          MgCard(
                            child: Column(
                              children: _loans
                                  .map((l) => ListTile(
                                        title: Text('${l['bookTitle']} → ${l['studentName']}'),
                                        subtitle: Text('Issued ${l['issuedOn']} · Due ${l['dueOn']} · Renewals: ${l['renewals']}/$kLibraryMaxRenewals'),
                                        trailing: Wrap(
                                          spacing: 6,
                                          crossAxisAlignment: WrapCrossAlignment.center,
                                          children: [
                                            if (l['overdue'] == true) const StatusBadge('Overdue', tone: 'error'),
                                            if (canEdit) ...[
                                              TextButton(
                                                onPressed: () async {
                                                  try {
                                                    await s.api.post('/library/loans/${l['id']}/renew');
                                                    showToast(context, 'Loan renewed');
                                                    _load();
                                                  } catch (e) {
                                                    showToast(context, e.toString(), error: true);
                                                  }
                                                },
                                                child: const Text('Renew'),
                                              ),
                                              FilledButton.tonal(
                                                onPressed: () => _openReturnSheet(l),
                                                child: const Text('Return'),
                                              ),
                                            ],
                                          ],
                                        ),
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

/// Transport (`/transport`) — Routes & Stops, Vehicles & Drivers Fleet, Student Allocations.
class TransportView extends StatefulWidget {
  final SessionStore session;
  const TransportView({super.key, required this.session});

  @override
  State<TransportView> createState() => _TransportViewState();
}

class _TransportViewState extends State<TransportView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _routes = [];
  List<Map<String, dynamic>> _vehicles = [];
  List<Map<String, dynamic>> _drivers = [];
  List<Map<String, dynamic>> _allocations = [];
  List<Map<String, dynamic>> _students = [];

  bool get _isStaff => widget.session.role == 'admin' || widget.session.role == 'teacher';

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
        api.get('/transport/routes'),
        api.get('/transport/allocations'),
        _isStaff ? api.get('/transport/vehicles').catchError((_) => const []) : Future.value(const []),
        _isStaff ? api.get('/transport/drivers').catchError((_) => const []) : Future.value(const []),
        widget.session.can('transport:edit')
            ? api.get('/students', query: {'pageSize': 80}).catchError((_) => null)
            : Future.value(null),
      ]);
      _routes = _list(res[0]);
      _allocations = _list(res[1]);
      _vehicles = _list(res[2]);
      _drivers = _list(res[3]);
      if (res[4] is Map) _students = _list((res[4] as Map)['items']);
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openAddRoute() {
    final name = TextEditingController(text: 'Route 4 · Koramangala');
    final stop1 = TextEditingController(text: 'Sony World Junction');
    final time1 = TextEditingController(text: '07:20');
    final stop2 = TextEditingController(text: 'BDA Complex');
    final time2 = TextEditingController(text: '07:35');
    String? vehicleId = _vehicles.isNotEmpty ? _vehicles.first['id'].toString() : null;
    String? driverId = _drivers.isNotEmpty ? _drivers.first['id'].toString() : null;

    showFormSheet<void>(
      context,
      title: 'Create Bus Route',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Route name')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              value: vehicleId,
              decoration: const InputDecoration(labelText: 'Vehicle'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Unassigned')),
                ..._vehicles.map((v) => DropdownMenuItem(value: v['id'].toString(), child: Text('${v['regNo']} (${v['capacity']} seats)'))),
              ],
              onChanged: (v) => setModal(() => vehicleId = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              value: driverId,
              decoration: const InputDecoration(labelText: 'Driver'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Unassigned')),
                ..._drivers.map((d) => DropdownMenuItem(value: d['id'].toString(), child: Text('${d['name']}'))),
              ],
              onChanged: (v) => setModal(() => driverId = v),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(flex: 2, child: TextField(controller: stop1, decoration: const InputDecoration(labelText: 'Stop 1'))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: time1, decoration: const InputDecoration(labelText: 'HH:MM'))),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(flex: 2, child: TextField(controller: stop2, decoration: const InputDecoration(labelText: 'Stop 2'))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: time2, decoration: const InputDecoration(labelText: 'HH:MM'))),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.post('/transport/routes', body: cleanBody({
                    'name': name.text.trim(),
                    'vehicleId': vehicleId,
                    'driverId': driverId,
                    'stops': [
                      {'name': stop1.text.trim(), 'pickupTime': time1.text.trim()},
                      if (stop2.text.trim().isNotEmpty) {'name': stop2.text.trim(), 'pickupTime': time2.text.trim()},
                    ],
                  }));
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Route created');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Save route'),
            ),
          ],
        ),
      ),
    );
  }

  void _openAddVehicle() {
    final reg = TextEditingController(text: 'KA-01-MX-4421');
    final cap = TextEditingController(text: '40');
    final ins = TextEditingController(text: '2027-08-30');
    final perm = TextEditingController(text: '2027-11-30');
    showFormSheet<void>(
      context,
      title: 'Add Fleet Vehicle',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: reg, decoration: const InputDecoration(labelText: 'Registration number')),
          const SizedBox(height: 12),
          TextField(controller: cap, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Seat capacity')),
          const SizedBox(height: 12),
          TextField(controller: ins, decoration: const InputDecoration(labelText: 'Insurance expiry (YYYY-MM-DD)')),
          const SizedBox(height: 12),
          TextField(controller: perm, decoration: const InputDecoration(labelText: 'Permit expiry (YYYY-MM-DD)')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                await widget.session.api.post('/transport/vehicles', body: {
                  'regNo': reg.text.trim(),
                  'capacity': int.tryParse(cap.text) ?? 40,
                  'insuranceExpiry': ins.text.trim(),
                  'permitExpiry': perm.text.trim(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                _load();
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: const Text('Add vehicle'),
          ),
        ],
      ),
    );
  }

  void _openAddDriver() {
    final name = TextEditingController();
    final phone = TextEditingController();
    final lic = TextEditingController();
    final exp = TextEditingController(text: '2028-05-15');
    showFormSheet<void>(
      context,
      title: 'Add Driver',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Driver name')),
          const SizedBox(height: 12),
          TextField(controller: phone, decoration: const InputDecoration(labelText: 'Phone')),
          const SizedBox(height: 12),
          TextField(controller: lic, decoration: const InputDecoration(labelText: 'Licence number')),
          const SizedBox(height: 12),
          TextField(controller: exp, decoration: const InputDecoration(labelText: 'Licence expiry (YYYY-MM-DD)')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                await widget.session.api.post('/transport/drivers', body: {
                  'name': name.text.trim(),
                  'phone': phone.text.trim(),
                  'licenceNo': lic.text.trim(),
                  'licenceExpiry': exp.text.trim(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                _load();
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: const Text('Save driver'),
          ),
        ],
      ),
    );
  }

  void _openAllocateStudent() {
    if (_students.isEmpty || _routes.isEmpty) return;
    var sid = _students.first['id'].toString();
    var route = _routes.first;
    var stops = _list(route['stops']);
    var stopId = stops.isNotEmpty ? stops.first['id'].toString() : '';

    showFormSheet<void>(
      context,
      title: 'Allocate Student to Route',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              value: sid,
              decoration: const InputDecoration(labelText: 'Student'),
              items: _students
                  .map((s) => DropdownMenuItem(value: s['id'].toString(), child: Text('${s['name']} (${s['admissionNo']})')))
                  .toList(),
              onChanged: (v) => setModal(() => sid = v ?? sid),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: route['id'].toString(),
              decoration: const InputDecoration(labelText: 'Route'),
              items: _routes
                  .map((r) => DropdownMenuItem(value: r['id'].toString(), child: Text('${r['name']}')))
                  .toList(),
              onChanged: (v) {
                final hit = _routes.firstWhere((r) => r['id'].toString() == v);
                final st = _list(hit['stops']);
                setModal(() {
                  route = hit;
                  stops = st;
                  stopId = st.isNotEmpty ? st.first['id'].toString() : '';
                });
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: stopId.isEmpty ? null : stopId,
              decoration: const InputDecoration(labelText: 'Bus Stop'),
              items: stops
                  .map((st) => DropdownMenuItem(
                      value: st['id'].toString(), child: Text('${st['name']} (${st['pickupTime']})')))
                  .toList(),
              onChanged: (v) => setModal(() => stopId = v ?? stopId),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.put('/transport/allocations', body: {
                    'studentId': sid,
                    'routeId': route['id'],
                    'stopId': stopId,
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Transport allocated');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Allocate'),
            ),
          ],
        ),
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
          tabs: const [
            Tab(text: 'Routes'),
            Tab(text: 'Fleet & Drivers'),
            Tab(text: 'Student Allocations'),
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
                          title: 'Transport Routes',
                          subtitle: 'Scheduled stops & seat occupancy',
                          actions: [
                            if (s.can('transport:create'))
                              FilledButton.icon(
                                icon: const Icon(Icons.add, size: 17),
                                label: const Text('Add route'),
                                onPressed: _openAddRoute,
                              ),
                          ],
                        ),
                        if (_error != null) ErrorBanner(_error!, onRetry: _load),
                        ..._routes.map((r) {
                          final stops = _list(r['stops']);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: MgCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                      StatusBadge('${r['allocated']} / ${r['capacity']} seats', tone: 'info'),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text('Vehicle: ${r['vehicleRegNo'] ?? 'Unassigned'} · Driver: ${r['driverName'] ?? 'Assigned'}'),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: stops
                                        .map((st) => Chip(label: Text('${st['pickupTime']} · ${st['name']}')))
                                        .toList(),
                                  ),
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
                          title: 'Vehicles & Drivers',
                          actions: [
                            if (s.can('transport:create')) ...[
                              OutlinedButton(onPressed: _openAddDriver, child: const Text('+ Driver')),
                              FilledButton(onPressed: _openAddVehicle, child: const Text('+ Vehicle')),
                            ],
                          ],
                        ),
                        MgCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Vehicles', style: TextStyle(fontWeight: FontWeight.w700)),
                              ..._vehicles.map((v) => ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text('${v['regNo']} · ${v['capacity']} seats'),
                                    subtitle: Text('Insurance: ${v['insuranceExpiry']} · Permit: ${v['permitExpiry']}'),
                                    trailing: (v['alerts'] as List?)?.isNotEmpty == true
                                        ? StatusBadge('${(v['alerts'] as List).first}', tone: 'warning')
                                        : const StatusBadge('Compliant', tone: 'success'),
                                  )),
                              const Divider(),
                              const Text('Drivers', style: TextStyle(fontWeight: FontWeight.w700)),
                              ..._drivers.map((d) => ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text('${d['name']} · ${d['phone']}'),
                                    subtitle: Text('Licence ${d['licenceNo']} (Exp ${d['licenceExpiry']})'),
                                  )),
                            ],
                          ),
                        ),
                      ],
                    ),
                    ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        PageHeader(
                          title: 'Student Bus Allocations',
                          actions: [
                            if (s.can('transport:edit'))
                              FilledButton.icon(
                                icon: const Icon(Icons.add, size: 17),
                                label: const Text('Allocate student'),
                                onPressed: _openAllocateStudent,
                              ),
                          ],
                        ),
                        MgCard(
                          child: Column(
                            children: _allocations.isEmpty
                                ? [const Padding(padding: EdgeInsets.all(16), child: Text('No transport allocations.'))]
                                : _allocations
                                    .map((a) => ListTile(
                                          title: Text('${a['studentName']} (${a['sectionLabel']})'),
                                          subtitle: Text('${a['routeName']} · ${a['stopName']} (${a['pickupTime']})'),
                                          trailing: s.can('transport:edit')
                                              ? IconButton(
                                                  icon: const Icon(Icons.delete_outline, size: 18),
                                                  onPressed: () async {
                                                    await s.api.delete('/transport/allocations/${a['studentId']}');
                                                    _load();
                                                  },
                                                )
                                              : null,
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

/// Hostel (`/hostel`) — Rooms, Residents, and Gate Passes.
class HostelView extends StatefulWidget {
  final SessionStore session;
  const HostelView({super.key, required this.session});

  @override
  State<HostelView> createState() => _HostelViewState();
}

class _HostelViewState extends State<HostelView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  bool _loading = true;
  List<Map<String, dynamic>> _rooms = [];
  List<Map<String, dynamic>> _residents = [];
  List<Map<String, dynamic>> _passes = [];
  List<Map<String, dynamic>> _students = [];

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
      api.get('/hostel/rooms').catchError((_) => const []),
      api.get('/hostel/allocations').catchError((_) => const []),
      api.get('/hostel/gate-passes').catchError((_) => const []),
      api.get('/students', query: {'pageSize': 80}).catchError((_) => null),
    ]);
    _rooms = _list(res[0]);
    _residents = _list(res[1]);
    _passes = _list(res[2]);
    if (res[3] is Map) _students = _list((res[3] as Map)['items']);
    if (mounted) setState(() => _loading = false);
  }

  void _openAddRoom() {
    final bldg = TextEditingController(text: 'Kaveri Block');
    final numCtrl = TextEditingController(text: '204');
    final cap = TextEditingController(text: '4');
    showFormSheet<void>(
      context,
      title: 'Add Hostel Room',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: bldg, decoration: const InputDecoration(labelText: 'Building / Block')),
          const SizedBox(height: 12),
          TextField(controller: numCtrl, decoration: const InputDecoration(labelText: 'Room number')),
          const SizedBox(height: 12),
          TextField(controller: cap, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Bed capacity')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                await widget.session.api.post('/hostel/rooms', body: {
                  'building': bldg.text.trim(),
                  'number': numCtrl.text.trim(),
                  'capacity': int.tryParse(cap.text) ?? 4,
                });
                if (ctx.mounted) Navigator.pop(ctx);
                _load();
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: const Text('Create room'),
          ),
        ],
      ),
    );
  }

  void _openCheckIn() {
    if (_students.isEmpty || _rooms.isEmpty) return;
    var sid = _students.first['id'].toString();
    var rid = _rooms.first['id'].toString();
    showFormSheet<void>(
      context,
      title: 'Check In Resident',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              value: sid,
              decoration: const InputDecoration(labelText: 'Student'),
              items: _students
                  .map((s) => DropdownMenuItem(value: s['id'].toString(), child: Text('${s['name']} (${s['admissionNo']})')))
                  .toList(),
              onChanged: (v) => setModal(() => sid = v ?? sid),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: rid,
              decoration: const InputDecoration(labelText: 'Room'),
              items: _rooms
                  .map((r) => DropdownMenuItem(
                        value: r['id'].toString(),
                        child: Text('${r['building']} #${r['number']} (${r['occupied']}/${r['capacity']})'),
                      ))
                  .toList(),
              onChanged: (v) => setModal(() => rid = v ?? rid),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.post('/hostel/allocations', body: {
                    'studentId': sid,
                    'roomId': rid,
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Student checked in');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Check in'),
            ),
          ],
        ),
      ),
    );
  }

  void _openRequestPass() {
    final pool = _residents.isNotEmpty ? _residents : _students;
    if (pool.isEmpty) return;
    var sid = (pool.first['studentId'] ?? pool.first['id']).toString();
    final reason = TextEditingController(text: 'Weekend family visit');
    final outDate = TextEditingController(text: todayIso());
    final backDate = TextEditingController(text: todayIso());

    showFormSheet<void>(
      context,
      title: 'Request Hostel Gate Pass',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              value: sid,
              decoration: const InputDecoration(labelText: 'Resident Student'),
              items: pool
                  .map((p) => DropdownMenuItem(
                        value: (p['studentId'] ?? p['id']).toString(),
                        child: Text('${p['studentName'] ?? p['name']}'),
                      ))
                  .toList(),
              onChanged: (v) => setModal(() => sid = v ?? sid),
            ),
            const SizedBox(height: 12),
            TextField(controller: outDate, decoration: const InputDecoration(labelText: 'Out date (YYYY-MM-DD)')),
            const SizedBox(height: 12),
            TextField(controller: backDate, decoration: const InputDecoration(labelText: 'Return date (YYYY-MM-DD)')),
            const SizedBox(height: 12),
            TextField(controller: reason, decoration: const InputDecoration(labelText: 'Reason')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.post('/hostel/gate-passes', body: {
                    'studentId': sid,
                    'reason': reason.text.trim(),
                    'outFrom': '${outDate.text.trim()}T09:00:00Z',
                    'backBy': '${backDate.text.trim()}T19:00:00Z',
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Gate pass requested');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Submit pass request'),
            ),
          ],
        ),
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
          tabs: const [
            Tab(text: 'Rooms'),
            Tab(text: 'Residents'),
            Tab(text: 'Gate Passes'),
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
                          title: 'Hostel Rooms',
                          actions: [
                            if (s.can('hostel:create'))
                              OutlinedButton(onPressed: _openAddRoom, child: const Text('+ Room')),
                            if (s.can('hostel:edit'))
                              FilledButton(onPressed: _openCheckIn, child: const Text('Check in student')),
                          ],
                        ),
                        MgCard(
                          child: Column(
                            children: _rooms.isEmpty
                                ? [const Padding(padding: EdgeInsets.all(16), child: Text('No rooms visible for this role.'))]
                                : _rooms
                                    .map((r) => ListTile(
                                          title: Text('${r['building']} · Room ${r['number']}'),
                                          trailing: StatusBadge('${r['occupied']} / ${r['capacity']} occupied'),
                                        ))
                                    .toList(),
                          ),
                        ),
                      ],
                    ),
                    ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        const PageHeader(title: 'Active Residents'),
                        MgCard(
                          child: Column(
                            children: _residents.isEmpty
                                ? [const Padding(padding: EdgeInsets.all(16), child: Text('No active hostel allocations.'))]
                                : _residents
                                    .map((a) => ListTile(
                                          title: Text('${a['studentName']} (${a['sectionLabel']})'),
                                          subtitle: Text('${a['building']} · Room ${a['roomNumber']} · Since ${a['checkedInOn']}'),
                                          trailing: s.can('hostel:edit')
                                              ? OutlinedButton(
                                                  onPressed: () async {
                                                    await s.api.post('/hostel/allocations/${a['id']}/checkout');
                                                    _load();
                                                  },
                                                  child: const Text('Check out'),
                                                )
                                              : null,
                                        ))
                                    .toList(),
                          ),
                        ),
                      ],
                    ),
                    ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        PageHeader(
                          title: 'Gate Passes',
                          actions: [
                            FilledButton.icon(
                              icon: const Icon(Icons.add, size: 17),
                              label: const Text('Request pass'),
                              onPressed: _openRequestPass,
                            ),
                          ],
                        ),
                        MgCard(
                          child: Column(
                            children: _passes.isEmpty
                                ? [const Padding(padding: EdgeInsets.all(16), child: Text('No gate passes.'))]
                                : _passes.map((gp) {
                                    final st = gp['status']?.toString() ?? 'requested';
                                    return ListTile(
                                      title: Text('${gp['studentName']} · ${gp['reason']}'),
                                      subtitle: Text(
                                          'Out: ${gp['outFrom'].toString().substring(0, 10)} → Back: ${gp['backBy'].toString().substring(0, 10)}'),
                                      trailing: Wrap(
                                        spacing: 6,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          StatusBadge(st),
                                          if (st == 'requested' && s.can('hostel:approve')) ...[
                                            TextButton(
                                              onPressed: () async {
                                                await s.api.post('/hostel/gate-passes/${gp['id']}/decide', body: {'approve': false});
                                                _load();
                                              },
                                              child: const Text('Reject'),
                                            ),
                                            FilledButton(
                                              onPressed: () async {
                                                await s.api.post('/hostel/gate-passes/${gp['id']}/decide', body: {'approve': true});
                                                _load();
                                              },
                                              child: const Text('Approve'),
                                            ),
                                          ],
                                          if (st == 'approved' && s.can('hostel:edit'))
                                            OutlinedButton(
                                              onPressed: () async {
                                                await s.api.post('/hostel/gate-passes/${gp['id']}/out');
                                                _load();
                                              },
                                              child: const Text('Mark Out'),
                                            ),
                                          if (st == 'out' && s.can('hostel:edit'))
                                            FilledButton.tonal(
                                              onPressed: () async {
                                                await s.api.post('/hostel/gate-passes/${gp['id']}/return');
                                                _load();
                                              },
                                              child: const Text('Mark Returned'),
                                            ),
                                        ],
                                      ),
                                    );
                                  }).toList(),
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

/// Inventory (`/inventory`) — Stock, Movements Ledger, Purchase Requests.
class InventoryView extends StatefulWidget {
  final SessionStore session;
  const InventoryView({super.key, required this.session});

  @override
  State<InventoryView> createState() => _InventoryViewState();
}

class _InventoryViewState extends State<InventoryView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  bool _loading = true;
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _movements = [];
  List<Map<String, dynamic>> _requests = [];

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
      api.get('/inventory/items'),
      api.get('/inventory/movements'),
      api.get('/inventory/purchase-requests'),
    ]);
    _items = _list(res[0]);
    _movements = _list(res[1]);
    _requests = _list(res[2]);
    if (mounted) setState(() => _loading = false);
  }

  void _openAddItem() {
    final sku = TextEditingController();
    final name = TextEditingController();
    final cat = TextEditingController(text: 'Stationery');
    final unit = TextEditingController(text: 'box');
    final reorder = TextEditingController(text: '10');
    showFormSheet<void>(
      context,
      title: 'Add Inventory Item',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: sku, decoration: const InputDecoration(labelText: 'SKU code')),
          const SizedBox(height: 12),
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Item name')),
          const SizedBox(height: 12),
          TextField(controller: cat, decoration: const InputDecoration(labelText: 'Category')),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: TextField(controller: unit, decoration: const InputDecoration(labelText: 'Unit (pcs/box)'))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: reorder, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Reorder level'))),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                await widget.session.api.post('/inventory/items', body: {
                  'sku': sku.text.trim(),
                  'name': name.text.trim(),
                  'category': cat.text.trim(),
                  'unit': unit.text.trim(),
                  'reorderLevel': int.tryParse(reorder.text) ?? 10,
                });
                if (ctx.mounted) Navigator.pop(ctx);
                _load();
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: const Text('Save item'),
          ),
        ],
      ),
    );
  }

  void _openMovement(Map<String, dynamic> item, bool receive) {
    final qty = TextEditingController(text: '5');
    final reason = TextEditingController(text: receive ? 'Vendor delivery' : 'Issued to department');
    showFormSheet<void>(
      context,
      title: '${receive ? 'Receive (+)' : 'Issue (−)'} · ${item['name']}',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Current stock: ${item['onHand']} ${item['unit']}'),
          const SizedBox(height: 12),
          TextField(controller: qty, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Quantity')),
          const SizedBox(height: 12),
          TextField(controller: reason, decoration: const InputDecoration(labelText: 'Reason')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                final q = (int.tryParse(qty.text) ?? 1).abs() * (receive ? 1 : -1);
                await widget.session.api.post('/inventory/items/${item['id']}/movements', body: {
                  'qty': q,
                  'reason': reason.text.trim(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                _load();
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: const Text('Record movement'),
          ),
        ],
      ),
    );
  }

  void _openPurchaseRequest() {
    if (_items.isEmpty) return;
    var itemId = _items.first['id'].toString();
    final qty = TextEditingController(text: '20');
    final note = TextEditingController(text: 'Term restock');
    showFormSheet<void>(
      context,
      title: 'Raise Purchase Request',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              value: itemId,
              decoration: const InputDecoration(labelText: 'Item'),
              items: _items
                  .map((i) => DropdownMenuItem(value: i['id'].toString(), child: Text('${i['name']} (${i['onHand']} on hand)')))
                  .toList(),
              onChanged: (v) => setModal(() => itemId = v ?? itemId),
            ),
            const SizedBox(height: 12),
            TextField(controller: qty, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Quantity')),
            const SizedBox(height: 12),
            TextField(controller: note, decoration: const InputDecoration(labelText: 'Justification note')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.post('/inventory/purchase-requests', body: {
                    'itemId': itemId,
                    'qty': int.tryParse(qty.text) ?? 10,
                    'note': note.text.trim(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Purchase request submitted');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Submit request'),
            ),
          ],
        ),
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
          tabs: const [
            Tab(text: 'Stock'),
            Tab(text: 'Movements'),
            Tab(text: 'Purchase Requests'),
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
                          title: 'Stores & Inventory',
                          actions: [
                            if (s.can('inventory:create'))
                              FilledButton.icon(
                                icon: const Icon(Icons.add, size: 17),
                                label: const Text('Add item'),
                                onPressed: _openAddItem,
                              ),
                          ],
                        ),
                        MgCard(
                          child: Column(
                            children: _items
                                .map((it) => ListTile(
                                      title: Text('${it['name']} (${it['sku']})'),
                                      subtitle: Text('${it['category']} · On hand: ${it['onHand']} ${it['unit']} (Reorder <= ${it['reorderLevel']})'),
                                      trailing: Wrap(
                                        spacing: 6,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          if (it['low'] == true) const StatusBadge('Low stock', tone: 'error'),
                                          if (s.can('inventory:edit')) ...[
                                            OutlinedButton(
                                              onPressed: () => _openMovement(it, true),
                                              child: const Text('+ In'),
                                            ),
                                            OutlinedButton(
                                              onPressed: () => _openMovement(it, false),
                                              child: const Text('− Out'),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ))
                                .toList(),
                          ),
                        ),
                      ],
                    ),
                    ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        const PageHeader(title: 'Stock Movements Ledger'),
                        MgCard(
                          child: Column(
                            children: _movements
                                .map((m) => ListTile(
                                      title: Text('${m['itemName']} · ${(m['qty'] as num) > 0 ? '+${m['qty']}' : m['qty']}'),
                                      subtitle: Text('${m['reason']} · ${m['at'].toString().substring(0, 10)} by ${m['by'] ?? 'System'}'),
                                    ))
                                .toList(),
                          ),
                        ),
                      ],
                    ),
                    ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        PageHeader(
                          title: 'Purchase Requests',
                          actions: [
                            if (s.can('inventory:create'))
                              FilledButton(onPressed: _openPurchaseRequest, child: const Text('+ Raise request')),
                          ],
                        ),
                        MgCard(
                          child: Column(
                            children: _requests
                                .map((pr) => ListTile(
                                      title: Text('${pr['itemName']} × ${pr['qty']}'),
                                      subtitle: Text('Requested by ${pr['requestedBy']} · ${pr['note']}'),
                                      trailing: pr['status'] == 'pending' && s.can('inventory:approve')
                                          ? Wrap(
                                              spacing: 6,
                                              children: [
                                                OutlinedButton(
                                                  onPressed: () async {
                                                    try {
                                                      await s.api.post('/inventory/purchase-requests/${pr['id']}/decide',
                                                          body: {'approve': false});
                                                      _load();
                                                    } catch (e) {
                                                      showToast(context, e.toString(), error: true);
                                                    }
                                                  },
                                                  child: const Text('Reject'),
                                                ),
                                                FilledButton(
                                                  onPressed: () async {
                                                    try {
                                                      await s.api.post('/inventory/purchase-requests/${pr['id']}/decide',
                                                          body: {'approve': true});
                                                      _load();
                                                    } catch (e) {
                                                      showToast(context, e.toString(), error: true);
                                                    }
                                                  },
                                                  child: const Text('Approve'),
                                                ),
                                              ],
                                            )
                                          : StatusBadge(pr['status']?.toString() ?? 'pending'),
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

List<Map<String, dynamic>> _list(dynamic raw) =>
    raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];
