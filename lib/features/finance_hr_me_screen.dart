import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/session.dart';
import '../core/shared.dart';
import '../core/ui.dart';

/// Finance (`/finance`) — Family Portal View + Staff 4-Tab Fees & Billing Console.
class FinanceView extends StatefulWidget {
  final SessionStore session;
  const FinanceView({super.key, required this.session});

  @override
  State<FinanceView> createState() => _FinanceViewState();
}

class _FinanceViewState extends State<FinanceView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 4, vsync: this);
  bool _loading = true;
  String? _error;
  String _invStatus = '';
  Map<String, dynamic>? _summary;
  List<Map<String, dynamic>> _invoices = [];
  List<Map<String, dynamic>> _payments = [];
  List<Map<String, dynamic>> _heads = [];
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _grades = [];
  final Set<String> _selectedInvoiceIds = {};

  bool get _isFamily => widget.session.role == 'parent' || widget.session.role == 'student';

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
      if (_isFamily) {
        final res = await Future.wait([
          api.get('/fees/invoices'),
          api.get('/fees/payments'),
        ]);
        _invoices = _list(res[0]);
        _payments = _list(res[1]);
      } else {
        final res = await Future.wait([
          api.get('/fees/summary').catchError((_) => null),
          api.get('/fees/invoices', query: {'status': _invStatus.isEmpty ? null : _invStatus}),
          api.get('/fees/payments'),
          api.get('/fees/heads').catchError((_) => const []),
          api.get('/fees/items').catchError((_) => const []),
          api.get('/academics/structure').catchError((_) => const []),
        ]);
        if (res[0] is Map) _summary = Map<String, dynamic>.from(res[0] as Map);
        _invoices = _list(res[1]);
        _payments = _list(res[2]);
        _heads = _list(res[3]);
        _items = _list(res[4]);
        _grades = _list(res[5]);
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openRecordPayment([Map<String, dynamic>? preselected]) {
    final openInvs = _invoices.where((i) => ((i['balancePaise'] as num?) ?? 0) > 0).toList();
    if (openInvs.isEmpty) {
      showToast(context, 'No unpaid invoices available');
      return;
    }
    var invId = preselected?['id']?.toString() ?? openInvs.first['id'].toString();
    final firstBal = ((preselected ?? openInvs.first)['balancePaise'] as num) / 100;
    final amtCtrl = TextEditingController(text: firstBal.toStringAsFixed(0));
    var mode = 'upi';
    final refCtrl = TextEditingController(text: 'UPI-${DateTime.now().millisecondsSinceEpoch}');

    showFormSheet<void>(
      context,
      title: 'Record Fee Payment',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              value: invId,
              decoration: const InputDecoration(labelText: 'Invoice'),
              items: openInvs
                  .map((i) => DropdownMenuItem(
                        value: i['id'].toString(),
                        child: Text('${i['number']} · ${i['studentName']} (${formatInr(i['balancePaise'] as num?)})'),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v == null) return;
                final hit = openInvs.firstWhere((x) => x['id'].toString() == v);
                setModal(() {
                  invId = v;
                  amtCtrl.text = (((hit['balancePaise'] as num) / 100)).toStringAsFixed(0);
                });
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amtCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Amount in ₹ (INR)'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: mode,
              decoration: const InputDecoration(labelText: 'Payment mode'),
              items: kPaymentModes.map((m) => DropdownMenuItem(value: m, child: Text(m.toUpperCase()))).toList(),
              onChanged: (v) => setModal(() => mode = v ?? 'upi'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: refCtrl,
              decoration: const InputDecoration(labelText: 'Transaction reference (required for non-cash)'),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.post('/fees/payments', body: cleanBody({
                    'invoiceId': invId,
                    'amountPaise': parseRupeesToPaise(amtCtrl.text),
                    'mode': mode,
                    'reference': mode == 'cash' && refCtrl.text.trim().isEmpty ? null : refCtrl.text.trim(),
                    'paidOn': todayIso(),
                    'idempotencyKey': 'pay-${DateTime.now().microsecondsSinceEpoch}',
                  }));
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Payment recorded');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Record payment'),
            ),
          ],
        ),
      ),
    );
  }

  void _openConcessionSheet(Map<String, dynamic> inv) {
    final amt = TextEditingController(text: (((inv['concessionPaise'] as num?) ?? 0) / 100).toStringAsFixed(0));
    final reason = TextEditingController(text: inv['concessionReason']?.toString() ?? 'Merit scholarship');
    showFormSheet<void>(
      context,
      title: 'Apply Concession · ${inv['number']}',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Student: ${inv['studentName']} · Total: ${formatInr(inv['totalPaise'] as num?)}'),
          const SizedBox(height: 12),
          TextField(controller: amt, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Concession amount (₹)')),
          const SizedBox(height: 12),
          TextField(controller: reason, decoration: const InputDecoration(labelText: 'Reason')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                await widget.session.api.post('/fees/invoices/${inv['id']}/concession', body: {
                  'amountPaise': parseRupeesToPaise(amt.text),
                  'reason': reason.text.trim(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                showToast(context, 'Concession updated');
                _load();
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: const Text('Apply concession'),
          ),
        ],
      ),
    );
  }

  void _openRefundSheet(Map<String, dynamic> pay) {
    final maxPaise = ((pay['amountPaise'] as num) - ((pay['refundedPaise'] as num?) ?? 0)).round();
    final amt = TextEditingController(text: (maxPaise / 100).toStringAsFixed(0));
    final reason = TextEditingController();
    showFormSheet<void>(
      context,
      title: 'Refund Payment · ${pay['receiptNo']}',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Max refundable: ${formatInr(maxPaise)}'),
          const SizedBox(height: 12),
          TextField(controller: amt, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Refund amount (₹)')),
          const SizedBox(height: 12),
          TextField(controller: reason, decoration: const InputDecoration(labelText: 'Refund reason')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                await widget.session.api.post('/fees/payments/${pay['id']}/refunds', body: {
                  'amountPaise': parseRupeesToPaise(amt.text),
                  'reason': reason.text.trim(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                showToast(context, 'Refund processed');
                _load();
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: const Text('Issue refund'),
          ),
        ],
      ),
    );
  }

  void _openAddFeeHead() {
    final code = TextEditingController();
    final name = TextEditingController();
    showFormSheet<void>(
      context,
      title: 'Add Fee Head',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: code, decoration: const InputDecoration(labelText: 'Code (e.g. TUITION, LAB)')),
          const SizedBox(height: 12),
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                await widget.session.api.post('/fees/heads', body: {
                  'code': code.text.trim().toUpperCase(),
                  'name': name.text.trim(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                _load();
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: const Text('Save fee head'),
          ),
        ],
      ),
    );
  }

  void _openAddFeeItem() {
    var gradeId = _grades.isNotEmpty ? _grades.first['id'].toString() : '';
    var headId = _heads.isNotEmpty ? _heads.first['id'].toString() : '';
    final label = TextEditingController(text: 'Term II Fee');
    final amt = TextEditingController(text: '25000');
    final due = TextEditingController(text: todayIso());

    showFormSheet<void>(
      context,
      title: 'Add Fee Structure Item',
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
              value: headId.isEmpty ? null : headId,
              decoration: const InputDecoration(labelText: 'Fee Head'),
              items: _heads
                  .map((h) => DropdownMenuItem(value: h['id'].toString(), child: Text(h['name'].toString())))
                  .toList(),
              onChanged: (v) => setModal(() => headId = v ?? ''),
            ),
            const SizedBox(height: 12),
            TextField(controller: label, decoration: const InputDecoration(labelText: 'Installment label')),
            const SizedBox(height: 12),
            TextField(controller: amt, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount (₹)')),
            const SizedBox(height: 12),
            TextField(controller: due, decoration: const InputDecoration(labelText: 'Due date (YYYY-MM-DD)')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.post('/fees/items', body: {
                    'gradeId': gradeId,
                    'headId': headId,
                    'label': label.text.trim(),
                    'amountPaise': parseRupeesToPaise(amt.text),
                    'dueOn': due.text.trim(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Fee item added');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Save fee item'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_isFamily) return _buildFamilyView();

    final s = widget.session;
    return Column(
      children: [
        TabBar(
          controller: _tabs,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Collection'),
            Tab(text: 'Invoices'),
            Tab(text: 'Fee Structure'),
            Tab(text: 'Reports'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  PageHeader(
                    title: 'Fee Collection',
                    actions: [
                      if (s.can('fees:create'))
                        FilledButton.icon(
                          icon: const Icon(Icons.add_card_outlined, size: 17),
                          label: const Text('Record payment'),
                          onPressed: _openRecordPayment,
                        ),
                    ],
                  ),
                  if (_error != null) ErrorBanner(_error!, onRetry: _load),
                  if (_summary != null) ...[
                    KpiGrid(children: [
                      KpiTile(label: 'Total billed', value: formatInr(_summary!['billedPaise'] as num?)),
                      KpiTile(
                        label: 'Collected',
                        value: formatInr(_summary!['collectedPaise'] as num?),
                        sub: '${_summary!['collectedPct'] ?? 0}% collected',
                        tone: 'success',
                      ),
                      KpiTile(
                        label: 'Outstanding',
                        value: formatInr(_summary!['outstandingPaise'] as num?),
                        tone: 'warning',
                      ),
                      KpiTile(
                        label: 'Overdue',
                        value: formatInr(_summary!['overduePaise'] as num?),
                        sub: '${_summary!['overdueInvoices'] ?? 0} overdue invoice(s)',
                        tone: 'error',
                      ),
                    ]),
                    const SizedBox(height: 16),
                  ],
                  MgCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Recent Payments & Receipts', style: TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 8),
                        ..._payments.map((p) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text('${p['receiptNo']} · ${p['studentName']} · ${formatInr(p['amountPaise'] as num?)}'),
                              subtitle: Text('${p['paidOn']} · ${p['mode'].toString().toUpperCase()} · Invoice ${p['invoiceNo']}'),
                              trailing: s.can('fees:approve')
                                  ? TextButton(
                                      onPressed: () => _openRefundSheet(p),
                                      child: const Text('Refund'),
                                    )
                                  : null,
                            )),
                      ],
                    ),
                  ),
                ],
              ),
              _buildInvoicesTab(s),
              _buildStructureTab(s),
              _buildFinanceReportsTab(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFamilyView() {
    final totalDue = _invoices.fold<int>(0, (a, b) => a + ((b['balancePaise'] as num?) ?? 0).round());
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(title: 'Fees & Payments', subtitle: 'Total due: ${formatInr(totalDue)}'),
        if (_error != null) ErrorBanner(_error!, onRetry: _load),
        MgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Invoices', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              ..._invoices.map((inv) {
                final bal = ((inv['balancePaise'] as num?) ?? 0).round();
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${inv['studentName']} · ${inv['label']}'),
                  subtitle: Text('Due ${inv['dueOn']} · Balance ${formatInr(bal)} / ${formatInr(inv['totalPaise'] as num?)}'),
                  trailing: bal > 0
                      ? FilledButton(
                          onPressed: () async {
                            try {
                              await widget.session.api.post('/fees/invoices/${inv['id']}/simulate-online-payment');
                              showToast(context, 'Payment successful!');
                              _load();
                            } catch (e) {
                              showToast(context, e.toString(), error: true);
                            }
                          },
                          child: const Text('Pay now'),
                        )
                      : StatusBadge(inv['status']?.toString() ?? 'paid'),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 14),
        MgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Receipts', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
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

  Widget _buildInvoicesTab(SessionStore s) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'Fee Invoices',
          actions: [
            if (_selectedInvoiceIds.isNotEmpty && s.can('fees:edit'))
              FilledButton.icon(
                icon: const Icon(Icons.notifications_active_outlined, size: 17),
                label: Text('Send reminders (${_selectedInvoiceIds.length})'),
                onPressed: () async {
                  try {
                    final res = await s.api.post('/fees/reminders', body: {'invoiceIds': _selectedInvoiceIds.toList()});
                    final sent = (res is Map ? res['sent'] : null) ?? _selectedInvoiceIds.length;
                    setState(() => _selectedInvoiceIds.clear());
                    showToast(context, 'Sent $sent fee reminder(s)');
                  } catch (e) {
                    showToast(context, e.toString(), error: true);
                  }
                },
              ),
          ],
        ),
        Wrap(
          spacing: 6,
          children: ['', 'due', 'overdue', 'partial', 'paid']
              .map((st) => ChoiceChip(
                    label: Text(st.isEmpty ? 'All' : st.toUpperCase()),
                    selected: _invStatus == st,
                    onSelected: (_) {
                      setState(() => _invStatus = st);
                      _load();
                    },
                  ))
              .toList(),
        ),
        const SizedBox(height: 12),
        MgCard(
          child: Column(
            children: _invoices.map((inv) {
              final id = inv['id'].toString();
              final open = ((inv['balancePaise'] as num?) ?? 0) > 0;
              return ListTile(
                leading: open
                    ? Checkbox(
                        value: _selectedInvoiceIds.contains(id),
                        onChanged: (v) => setState(() => v == true ? _selectedInvoiceIds.add(id) : _selectedInvoiceIds.remove(id)),
                      )
                    : null,
                title: Text('${inv['number']} · ${inv['studentName']} (${inv['sectionLabel'] ?? '-'})'),
                subtitle: Text('${inv['label']} · Balance ${formatInr(inv['balancePaise'] as num?)} · Due ${inv['dueOn']}'),
                trailing: Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusBadge(inv['status']?.toString() ?? 'due'),
                    if (s.can('fees:approve'))
                      TextButton(onPressed: () => _openConcessionSheet(inv), child: const Text('Concession')),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildStructureTab(SessionStore s) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'Fee Heads & Grade Structure',
          actions: [
            if (s.can('fees:create')) ...[
              OutlinedButton(onPressed: _openAddFeeHead, child: const Text('+ Fee Head')),
              FilledButton(onPressed: _openAddFeeItem, child: const Text('+ Fee Item')),
            ],
          ],
        ),
        MgCard(
          child: Column(
            children: _items
                .map((it) => ListTile(
                      title: Text('${it['gradeName']} · ${it['label']} (${it['headName']})'),
                      subtitle: Text('${formatInr(it['amountPaise'] as num?)} · Due ${it['dueOn']} · Invoiced: ${it['invoiced']}'),
                      trailing: s.can('fees:create')
                          ? OutlinedButton(
                              onPressed: () async {
                                try {
                                  final r = await s.api.post('/fees/items/${it['id']}/invoice');
                                  final created = (r is Map ? r['created'] : 0);
                                  showToast(context, 'Generated $created invoice(s)');
                                  _load();
                                } catch (e) {
                                  showToast(context, e.toString(), error: true);
                                }
                              },
                              child: const Text('Generate invoices'),
                            )
                          : null,
                    ))
                .toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildFinanceReportsTab() {
    final byClass = <String, double>{};
    for (final i in _invoices) {
      final cls = i['sectionLabel']?.toString() ?? 'Unassigned';
      byClass[cls] = (byClass[cls] ?? 0) + (((i['balancePaise'] as num?) ?? 0).toDouble());
    }
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        MgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Outstanding Balance by Class', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              SimpleBarChart(
                formatValue: (v) => formatInr(v),
                items: byClass.entries.map((e) => (label: e.key, value: e.value)).toList(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// HR & Payroll (`/hr`) — Directory, Leave Approvals, Staff Attendance, Payroll, Recruitment.
class HrView extends StatefulWidget {
  final SessionStore session;
  const HrView({super.key, required this.session});

  @override
  State<HrView> createState() => _HrViewState();
}

class _HrViewState extends State<HrView> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 5, vsync: this);
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _employees = [];
  List<Map<String, dynamic>> _leaves = [];
  Map<String, dynamic>? _attSheet;
  String _attDate = todayIso();
  final Map<String, String> _attDraft = {};
  String _period = currentMonthIso();
  Map<String, dynamic>? _payroll;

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
        api.get('/hr/employees'),
        api.get('/hr/leave'),
        api.get('/hr/attendance', query: {'date': _attDate}),
        widget.session.can('hr:edit')
            ? api.get('/hr/payroll/$_period').catchError((_) => null)
            : Future.value(null),
      ]);
      _employees = _list(res[0]);
      _leaves = _list(res[1]);
      if (res[2] is Map) {
        _attSheet = Map<String, dynamic>.from(res[2] as Map);
        _attDraft.clear();
        for (final r in _list(_attSheet!['rows'])) {
          _attDraft[r['employeeId'].toString()] = r['status']?.toString() ?? 'present';
        }
      }
      if (res[3] is Map) _payroll = Map<String, dynamic>.from(res[3] as Map);
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openAddEmployee() {
    final name = TextEditingController();
    final email = TextEditingController();
    final desig = TextEditingController(text: 'TGT Mathematics');
    final dept = TextEditingController(text: 'Academics');
    final basic = TextEditingController(text: '45000');
    showFormSheet<void>(
      context,
      title: 'Add Employee',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Full name')),
          const SizedBox(height: 12),
          TextField(controller: email, decoration: const InputDecoration(labelText: 'Email (optional)')),
          const SizedBox(height: 12),
          TextField(controller: desig, decoration: const InputDecoration(labelText: 'Designation')),
          const SizedBox(height: 12),
          TextField(controller: dept, decoration: const InputDecoration(labelText: 'Department')),
          const SizedBox(height: 12),
          TextField(controller: basic, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Monthly Basic Pay (₹)')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                await widget.session.api.post('/hr/employees', body: cleanBody({
                  'name': name.text.trim(),
                  'email': email.text.trim().isEmpty ? null : email.text.trim(),
                  'designation': desig.text.trim(),
                  'department': dept.text.trim(),
                  'type': 'full_time',
                  'joinedOn': todayIso(),
                  'basicPaise': parseRupeesToPaise(basic.text),
                }));
                if (ctx.mounted) Navigator.pop(ctx);
                showToast(context, 'Employee added');
                _load();
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: const Text('Save employee'),
          ),
        ],
      ),
    );
  }

  void _openAdjustmentSheet() {
    if (_employees.isEmpty) return;
    var empId = _employees.first['id'].toString();
    final name = TextEditingController(text: 'Performance Bonus');
    final amt = TextEditingController(text: '2500');
    final reason = TextEditingController(text: 'Annual science fair coordination');

    showFormSheet<void>(
      context,
      title: 'Payroll Adjustment · $_period',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              value: empId,
              decoration: const InputDecoration(labelText: 'Employee'),
              items: _employees
                  .map((e) => DropdownMenuItem(value: e['id'].toString(), child: Text(e['name'].toString())))
                  .toList(),
              onChanged: (v) => setModal(() => empId = v ?? empId),
            ),
            const SizedBox(height: 12),
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Line label')),
            const SizedBox(height: 12),
            TextField(controller: amt, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Signed amount in ₹ (+earning / -deduction)')),
            const SizedBox(height: 12),
            TextField(controller: reason, decoration: const InputDecoration(labelText: 'Reason')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.post('/hr/payroll/adjustments', body: {
                    'employeeId': empId,
                    'period': _period,
                    'name': name.text.trim(),
                    'amountPaise': parseRupeesToPaise(amt.text),
                    'reason': reason.text.trim(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Adjustment added');
                  _load();
                } catch (e) {
                  showToast(ctx, e.toString(), error: true);
                }
              },
              child: const Text('Add adjustment'),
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
          isScrollable: true,
          tabs: const [
            Tab(text: 'Directory'),
            Tab(text: 'Leave Requests'),
            Tab(text: 'Staff Attendance'),
            Tab(text: 'Payroll'),
            Tab(text: 'Recruitment'),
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
                          title: 'Staff Directory',
                          subtitle: '${_employees.length} staff member(s)',
                          actions: [
                            if (s.can('hr:create'))
                              FilledButton.icon(
                                icon: const Icon(Icons.person_add_alt_1_outlined, size: 17),
                                label: const Text('Add employee'),
                                onPressed: _openAddEmployee,
                              ),
                          ],
                        ),
                        if (_error != null) ErrorBanner(_error!, onRetry: _load),
                        MgCard(
                          child: Column(
                            children: _employees
                                .map((e) => ListTile(
                                      title: Text('${e['name']} (${e['code']})'),
                                      subtitle: Text('${e['designation']} · ${e['department']} · Joined ${e['joinedOn']}'),
                                      trailing: Wrap(
                                        spacing: 8,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          if (e['basicPaise'] != null)
                                            Text(formatInr(e['basicPaise'] as num?),
                                                style: const TextStyle(fontWeight: FontWeight.w600)),
                                          StatusBadge(e['status']?.toString() ?? 'active'),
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
                        const PageHeader(title: 'Staff Leave Approvals'),
                        MgCard(
                          child: Column(
                            children: _leaves.isEmpty
                                ? [const Padding(padding: EdgeInsets.all(16), child: Text('No leave requests.'))]
                                : _leaves
                                    .map((l) => ListTile(
                                          title: Text('${l['employeeName']} · ${l['typeName']} (${l['days']}d)'),
                                          subtitle: Text('${l['from']} to ${l['to']} · ${l['reason']}'),
                                          trailing: l['status'] == 'pending' && s.can('hr:approve')
                                              ? Wrap(
                                                  spacing: 6,
                                                  children: [
                                                    OutlinedButton(
                                                      onPressed: () async {
                                                        try {
                                                          await s.api.post('/hr/leave/${l['id']}/decide', body: {'approve': false});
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
                                                          await s.api.post('/hr/leave/${l['id']}/decide', body: {'approve': true});
                                                          _load();
                                                        } catch (e) {
                                                          showToast(context, e.toString(), error: true);
                                                        }
                                                      },
                                                      child: const Text('Approve'),
                                                    ),
                                                  ],
                                                )
                                              : StatusBadge(l['status']?.toString() ?? 'pending'),
                                        ))
                                    .toList(),
                          ),
                        ),
                      ],
                    ),
                    _buildStaffAttendanceTab(s),
                    _buildPayrollTab(s),
                    ListView(
                      padding: const EdgeInsets.all(18),
                      children: const [
                        PageHeader(title: 'Open Vacancies', subtitle: 'Campus hiring pipeline'),
                        MgCard(
                          child: Column(
                            children: [
                              ListTile(
                                title: Text('PGT Physics · Senior Secondary'),
                                subtitle: Text('Full-time · 4 shortlisted candidates'),
                                trailing: StatusBadge('Interviewing', tone: 'info'),
                              ),
                              ListTile(
                                title: Text('Admissions Counsellor · Administration'),
                                subtitle: Text('Full-time · 2 offers extended'),
                                trailing: StatusBadge('Offer', tone: 'warning'),
                              ),
                              ListTile(
                                title: Text('Chemistry Lab Assistant · Science'),
                                subtitle: Text('Full-time · Screening applications'),
                                trailing: StatusBadge('Open', tone: 'primary'),
                              ),
                            ],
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

  Widget _buildStaffAttendanceTab(SessionStore s) {
    final rows = _list(_attSheet?['rows']);
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'Staff Attendance · $_attDate',
          actions: [
            OutlinedButton(
              onPressed: () async {
                final d = await pickDateIso(context, _attDate);
                if (d != null) {
                  setState(() => _attDate = d);
                  _load();
                }
              },
              child: const Text('Change date'),
            ),
            if (s.can('hr:edit'))
              FilledButton(
                onPressed: () async {
                  try {
                    final records = rows
                        .map((r) => {
                              'employeeId': r['employeeId'],
                              'status': _attDraft[r['employeeId'].toString()] ?? 'present',
                            })
                        .toList();
                    await s.api.put('/hr/attendance', body: {'date': _attDate, 'records': records});
                    showToast(context, 'Staff attendance saved');
                    _load();
                  } catch (e) {
                    showToast(context, e.toString(), error: true);
                  }
                },
                child: const Text('Save attendance'),
              ),
          ],
        ),
        MgCard(
          child: Column(
            children: rows.map((r) {
              final eid = r['employeeId'].toString();
              final cur = _attDraft[eid] ?? 'present';
              return ListTile(
                title: Text('${r['name']}'),
                subtitle: Text('${r['designation']}'),
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    for (final opt in [('present', 'P'), ('absent', 'A'), ('half_day', 'H'), ('on_leave', 'L')])
                      ChoiceChip(
                        label: Text(opt.$2),
                        selected: cur == opt.$1,
                        onSelected: s.can('hr:edit')
                            ? (_) => setState(() => _attDraft[eid] = opt.$1)
                            : null,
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

  Widget _buildPayrollTab(SessionStore s) {
    if (!s.can('hr:edit')) {
      return const Padding(
        padding: EdgeInsets.all(18),
        child: EmptyState(title: 'Payroll management requires hr:edit permission'),
      );
    }
    final slips = _list(_payroll?['payslips']);
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'Payroll Run · $_period',
          subtitle: 'Status: ${_payroll?['status'] ?? 'draft'}',
          actions: [
            if (_payroll?['status'] != 'finalized') ...[
              OutlinedButton(onPressed: _openAdjustmentSheet, child: const Text('+ Adjustment')),
              if (s.can('hr:approve'))
                FilledButton(
                  onPressed: () async {
                    final ok = await confirmAction(
                      context,
                      title: 'Finalize $_period Payroll?',
                      message: 'Payslips will be locked and published to employees.',
                    );
                    if (!ok) return;
                    try {
                      await s.api.post('/hr/payroll/$_period/finalize');
                      showToast(context, 'Payroll finalized');
                      _load();
                    } catch (e) {
                      showToast(context, e.toString(), error: true);
                    }
                  },
                  child: const Text('Finalize payroll'),
                ),
            ],
          ],
        ),
        KpiGrid(children: [
          KpiTile(label: 'Employees', value: '${_payroll?['employees'] ?? 0}'),
          KpiTile(label: 'Gross pay', value: formatInr(_payroll?['grossPaise'] as num?)),
          KpiTile(label: 'Deductions', value: formatInr(_payroll?['deductionsPaise'] as num?), tone: 'warning'),
          KpiTile(label: 'Net payout', value: formatInr(_payroll?['netPaise'] as num?), tone: 'success'),
        ]),
        const SizedBox(height: 14),
        MgCard(
          child: Column(
            children: slips
                .map((ps) => ListTile(
                      onTap: () => _showPayslipDialog(context, ps),
                      title: Text('${ps['employeeName']} (${ps['employeeCode']})'),
                      subtitle: Text('Gross ${formatInr(ps['grossPaise'] as num?)} · Deductions ${formatInr(ps['deductionsPaise'] as num?)}'),
                      trailing: Text(
                        formatInr(ps['netPaise'] as num?),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ))
                .toList(),
          ),
        ),
      ],
    );
  }
}

/// My Leave & Payslips (`/me`) — Personal leave balances, requests & payslip viewer.
class MeView extends StatefulWidget {
  final SessionStore session;
  const MeView({super.key, required this.session});

  @override
  State<MeView> createState() => _MeViewState();
}

class _MeViewState extends State<MeView> {
  bool _loading = true;
  bool _unlinked = false;
  List<Map<String, dynamic>> _balances = [];
  List<Map<String, dynamic>> _leaves = [];
  List<Map<String, dynamic>> _payslips = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _unlinked = false;
    });
    final api = widget.session.api;
    try {
      final emp = await api.get('/me/employee');
      if (emp is Map) {
        _balances = _list(emp['balances']);
        _leaves = _list(emp['leave']);
      }
      _payslips = _list(await api.get('/me/payslips').catchError((_) => const []));
    } on ApiException catch (e) {
      if (e.statusCode == 404) _unlinked = true;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openApplyLeave() {
    var type = _balances.isNotEmpty ? _balances.first['code'].toString() : 'CL';
    final from = TextEditingController(text: todayIso());
    final to = TextEditingController(text: todayIso());
    final reason = TextEditingController();

    showFormSheet<void>(
      context,
      title: 'Apply for Leave',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              value: type,
              decoration: const InputDecoration(labelText: 'Leave Type'),
              items: _balances
                  .map((b) => DropdownMenuItem(
                        value: b['code'].toString(),
                        child: Text('${b['name']} (${b['remaining']} left)'),
                      ))
                  .toList(),
              onChanged: (v) => setModal(() => type = v ?? type),
            ),
            const SizedBox(height: 12),
            TextField(controller: from, decoration: const InputDecoration(labelText: 'From (YYYY-MM-DD)')),
            const SizedBox(height: 12),
            TextField(controller: to, decoration: const InputDecoration(labelText: 'To (YYYY-MM-DD)')),
            const SizedBox(height: 12),
            TextField(controller: reason, maxLines: 2, decoration: const InputDecoration(labelText: 'Reason')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.session.api.post('/me/leave', body: {
                    'type': type,
                    'from': from.text.trim(),
                    'to': to.text.trim(),
                    'reason': reason.text.trim(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast(context, 'Leave request submitted');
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
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_unlinked) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: EmptyState(
          title: 'No staff employee record linked',
          subtitle: 'Link your user account to an employee profile in HR & Payroll to request leave and view payslips.',
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        PageHeader(
          title: 'My Leave & Payslips',
          actions: [
            FilledButton.icon(
              icon: const Icon(Icons.add, size: 17),
              label: const Text('Apply leave'),
              onPressed: _openApplyLeave,
            ),
          ],
        ),
        KpiGrid(
          children: _balances
              .map((b) => KpiTile(
                    label: '${b['name']} (${b['code']})',
                    value: '${b['remaining']} days left',
                    sub: 'Used ${b['used']} / ${b['allowed']} · Pending ${b['pending']}',
                    tone: 'info',
                  ))
              .toList(),
        ),
        const SizedBox(height: 16),
        MgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('My Leave Requests', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (_leaves.isEmpty)
                const Text('No leave requests yet.')
              else
                ..._leaves.map((l) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${l['typeName']} · ${l['from']} → ${l['to']} (${l['days']}d)'),
                      subtitle: Text('${l['reason']}'),
                      trailing: Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          StatusBadge(l['status']?.toString() ?? 'pending'),
                          if (l['status'] == 'pending')
                            TextButton(
                              onPressed: () async {
                                await widget.session.api.post('/me/leave/${l['id']}/cancel');
                                _load();
                              },
                              child: const Text('Cancel'),
                            ),
                        ],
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
              const Text('My Payslips', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (_payslips.isEmpty)
                const Text('No finalized payslips yet.')
              else
                ..._payslips.map((ps) => ListTile(
                      onTap: () => _showPayslipDialog(context, ps),
                      contentPadding: EdgeInsets.zero,
                      title: Text('Period ${ps['period']} · Net ${formatInr(ps['netPaise'] as num?)}'),
                      subtitle: Text('Gross ${formatInr(ps['grossPaise'] as num?)} · Deductions ${formatInr(ps['deductionsPaise'] as num?)}'),
                      trailing: const Icon(Icons.receipt_long_outlined),
                    )),
            ],
          ),
        ),
      ],
    );
  }
}

void _showPayslipDialog(BuildContext context, Map<String, dynamic> ps) {
  final lines = _list(ps['lines']);
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Payslip · ${ps['period']}'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${ps['employeeName']} (${ps['employeeCode']}) · ${ps['designation']}',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const Divider(),
            ...lines.map((l) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('${l['name']} (${l['kind']})'),
                      Text(formatInr(l['amountPaise'] as num?)),
                    ],
                  ),
                )),
            const Divider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Net Pay', style: TextStyle(fontWeight: FontWeight.w700)),
                Text(formatInr(ps['netPaise'] as num?), style: const TextStyle(fontWeight: FontWeight.w800)),
              ],
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
      ],
    ),
  );
}

List<Map<String, dynamic>> _list(dynamic raw) =>
    raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];
