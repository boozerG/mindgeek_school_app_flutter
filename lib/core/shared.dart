/// Shared domain constants, permission logic, grading, and integer-paise arithmetic
/// mirrored from `@mindgeek/shared` (`libs/shared/src/index.ts`).
library;

const int kPasswordMin = 10;
const int kLibraryLoanDays = 14;
const int kLibraryMaxRenewals = 2;
const int kLibraryFinePerDayPaise = 200;
const int kLibraryMaxLoans = 3;

const List<({String key, String label})> kModules = [
  (key: 'students', label: 'Students'),
  (key: 'admissions', label: 'Admissions'),
  (key: 'academics', label: 'Academics'),
  (key: 'attendance', label: 'Attendance'),
  (key: 'timetable', label: 'Timetable'),
  (key: 'exams', label: 'Exams'),
  (key: 'learning', label: 'Learning (LMS)'),
  (key: 'fees', label: 'Fees'),
  (key: 'hr', label: 'HR & payroll'),
  (key: 'library', label: 'Library'),
  (key: 'transport', label: 'Transport'),
  (key: 'hostel', label: 'Hostel'),
  (key: 'inventory', label: 'Inventory'),
  (key: 'communication', label: 'Communication'),
  (key: 'reports', label: 'Reports'),
  (key: 'settings', label: 'Settings'),
  (key: 'users', label: 'Users & roles'),
];

const List<String> kActions = ['view', 'create', 'edit', 'delete', 'approve'];
const List<String> kDataScopes = ['school', 'sections', 'children', 'self'];

const List<String> kAdmissionStages = [
  'enquiry',
  'applied',
  'test',
  'interview',
  'offer',
  'enrolled',
  'rejected',
  'withdrawn',
];

const List<String> kAdmissionSources = [
  'Website',
  'Walk-in',
  'Referral',
  'Open house',
  'Social',
  'Other',
];

const List<String> kAttendanceStatuses = [
  'present',
  'absent',
  'late',
  'half_day',
  'excused',
];

const List<String> kPaymentModes = ['cash', 'cheque', 'upi', 'bank', 'card'];
const List<String> kAudiences = ['school', 'staff', 'parents', 'students', 'grade', 'section'];
const List<String> kChannels = ['app', 'email', 'sms', 'whatsapp'];
const List<String> kBoards = ['CBSE', 'ICSE', 'State Board', 'IB', 'Cambridge', 'Custom'];
const List<String> kHouses = ['Ruby', 'Sapphire', 'Emerald', 'Topaz'];
const List<String> kBloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

const Map<String, String> kRolePortals = {
  'owner': 'admin',
  'principal': 'admin',
  'school_admin': 'admin',
  'accountant': 'admin',
  'admission_officer': 'admin',
  'teacher': 'teacher',
  'parent': 'parent',
  'student': 'student',
};

/// Ordered portals available for a user's assigned role keys.
List<String> portalsFor(Iterable<String> roleKeys) {
  const order = ['admin', 'teacher', 'parent', 'student'];
  final set = roleKeys.map((k) => kRolePortals[k] ?? 'admin').toSet();
  return order.where(set.contains).toList();
}

const List<({String grade, double min, int point})> kGradeBands = [
  (grade: 'A1', min: 91, point: 10),
  (grade: 'A2', min: 81, point: 9),
  (grade: 'B1', min: 71, point: 8),
  (grade: 'B2', min: 61, point: 7),
  (grade: 'C1', min: 51, point: 6),
  (grade: 'C2', min: 41, point: 5),
  (grade: 'D', min: 33, point: 4),
  (grade: 'E', min: 0, point: 0),
];

String? gradeFor(num? pct) {
  if (pct == null || pct.isNaN) return null;
  for (final b in kGradeBands) {
    if (pct >= b.min) return b.grade;
  }
  return 'E';
}

double? pctOf(num? marks, num max) {
  if (marks == null || max == 0) return null;
  return ((marks / max) * 1000).round() / 10.0;
}

/// Formats integer paise (`₹1 = 100 paise`) using Indian lakh/crore grouping.
String formatInr(num? paiseRaw) {
  final paise = (paiseRaw ?? 0).round();
  final neg = paise < 0;
  final abs = paise.abs();
  final rupees = abs ~/ 100;
  final rem = abs % 100;
  final s = rupees.toString();
  String grouped;
  if (s.length <= 3) {
    grouped = s;
  } else {
    final last3 = s.substring(s.length - 3);
    var head = s.substring(0, s.length - 3);
    final parts = <String>[];
    while (head.length > 2) {
      parts.insert(0, head.substring(head.length - 2));
      head = head.substring(0, head.length - 2);
    }
    if (head.isNotEmpty) parts.insert(0, head);
    grouped = '${parts.join(',')},$last3';
  }
  final dec = rem == 0 ? '' : '.${rem.toString().padLeft(2, '0')}';
  return '${neg ? '-' : ''}₹$grouped$dec';
}

int parseRupeesToPaise(String input) {
  final cleaned = input.replaceAll(RegExp(r'[₹,\s]'), '');
  final val = double.tryParse(cleaned);
  if (val == null) return 0;
  return (val * 100).round();
}

/// Payslip arithmetic in integer paise. Returns null if net pay would be negative.
Map<String, dynamic>? computePayslip(
  int basicPaise,
  List<Map<String, dynamic>> components, [
  List<Map<String, dynamic>> adjustments = const [],
]) {
  int calcAmount(Map<String, dynamic> c) {
    final val = (c['value'] as num?)?.toDouble() ?? 0;
    return c['calc'] == 'fixed' ? val.round() : ((basicPaise * val) / 100).round();
  }

  final lines = <Map<String, dynamic>>[
    {'name': 'Basic', 'kind': 'earning', 'amountPaise': basicPaise},
    ...components.map((c) => {
          'name': c['name'],
          'kind': c['kind'],
          'amountPaise': calcAmount(c),
        }),
    ...adjustments,
  ];

  var gross = 0;
  var deductions = 0;
  for (final l in lines) {
    final amt = (l['amountPaise'] as num).round();
    final kind = l['kind'];
    if (kind == 'earning' || (kind == 'adjustment' && amt > 0)) {
      gross += amt;
    } else if (kind == 'deduction' || (kind == 'adjustment' && amt < 0)) {
      deductions += amt.abs();
    }
  }
  final net = gross - deductions;
  if (net < 0) return null;
  return {
    'lines': lines,
    'grossPaise': gross,
    'deductionsPaise': deductions,
    'netPaise': net,
  };
}

int daysBetween(String fromIso, String toIso) {
  final a = DateTime.parse('${fromIso.substring(0, 10)}T00:00:00Z');
  final b = DateTime.parse('${toIso.substring(0, 10)}T00:00:00Z');
  return (b.difference(a).inMilliseconds / 86400000).round() + 1;
}

double? attendancePct(int present, int lateCount, int halfDay, int marked) {
  if (marked <= 0) return null;
  return (((present + lateCount + halfDay / 2.0) / marked) * 1000).round() / 10.0;
}

int libraryFine(String dueOn, String returnedOn, String condition, int pricePaise) {
  final lateDays = (daysBetween(dueOn, returnedOn) - 1).clamp(0, 100000);
  final penalty = condition == 'lost'
      ? pricePaise
      : condition == 'damaged'
          ? (pricePaise / 2).round()
          : 0;
  return lateDays * kLibraryFinePerDayPaise + penalty;
}

String? validateStrongPassword(String? v) {
  final s = v ?? '';
  if (s.length < kPasswordMin) return 'Must be at least $kPasswordMin characters';
  if (s.length > 200) return 'Maximum 200 characters';
  if (!RegExp(r'[A-Za-z]').hasMatch(s) || !RegExp(r'\d').hasMatch(s)) {
    return 'Must include both letters and numbers';
  }
  return null;
}

String todayIso() => DateTime.now().toIso8601String().substring(0, 10);

String currentMonthIso() => DateTime.now().toIso8601String().substring(0, 7);

const String kDemoPassword = '1234';

/// Seeded demo accounts from `apps/api/src/db/seed.ts` (password: `1234`).
const List<({String label, String role, String school, String email})> kDemoAccounts = [
  (label: 'Dr. Meera Iyer', role: 'Principal', school: 'greenwood', email: 'principal@greenwood.example'),
  (label: 'Greenwood Trust', role: 'Owner', school: 'greenwood', email: 'owner@greenwood.example'),
  (label: 'Anjali Desai', role: 'School Admin', school: 'greenwood', email: 'admin@greenwood.example'),
  (label: 'Anita Rao', role: 'Accountant', school: 'greenwood', email: 'accounts@greenwood.example'),
  (label: 'Rahul Verma', role: 'Teacher (Maths) + Parent', school: 'greenwood', email: 'rahul.verma@greenwood.example'),
  (label: 'Neha Joshi', role: 'Teacher (Science)', school: 'greenwood', email: 'neha.joshi@greenwood.example'),
  (label: 'Sarah Thomas', role: 'Teacher (English)', school: 'greenwood', email: 'sarah.thomas@greenwood.example'),
  (label: 'Arvind Das', role: 'Teacher (Social Science)', school: 'greenwood', email: 'arvind.das@greenwood.example'),
  (label: 'Pooja Sharma', role: 'Teacher (Hindi)', school: 'greenwood', email: 'pooja.sharma@greenwood.example'),
  (label: 'Imran Shaikh', role: 'Teacher (CS)', school: 'greenwood', email: 'imran.shaikh@greenwood.example'),
  (label: 'Vikas Rana', role: 'Teacher (PE)', school: 'greenwood', email: 'vikas.rana@greenwood.example'),
  (label: 'Lina Fernandes', role: 'Teacher (Art)', school: 'greenwood', email: 'lina.fernandes@greenwood.example'),
  (label: 'Kavita Menon', role: 'Parent', school: 'greenwood', email: 'kavita.menon@greenwood.example'),
  (label: 'Aarav Menon', role: 'Student (Class X-A)', school: 'greenwood', email: 'aarav.menon@greenwood.example'),
  (label: 'Riverside Principal', role: 'Owner (Riverside)', school: 'riverside', email: 'principal@riverside.example'),
  (label: 'Platform Admin', role: 'Superadmin', school: '', email: 'platform@mindgeek.example'),
];
