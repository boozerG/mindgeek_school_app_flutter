import 'package:flutter_test/flutter_test.dart';
import 'package:mindgeek_school_app/core/api_client.dart';
import 'package:mindgeek_school_app/core/nav.dart';
import 'package:mindgeek_school_app/core/shared.dart';

void main() {
  group('Shared Mindgeek domain logic', () {
    test('formatInr formats integer paise with Indian lakh/crore grouping', () {
      expect(formatInr(0), '₹0');
      expect(formatInr(25050), '₹250.50');
      expect(formatInr(12500000), '₹1,25,000');
      expect(formatInr(-50000), '-₹500');
      expect(parseRupeesToPaise('₹1,250.50'), 125050);
    });

    test('CBSE 8-point grading and percentage calculation', () {
      expect(pctOf(92, 100), 92.0);
      expect(gradeFor(92), 'A1');
      expect(gradeFor(85), 'A2');
      expect(gradeFor(34), 'D');
      expect(gradeFor(20), 'E');
      expect(gradeFor(null), isNull);
    });

    test('computePayslip computes gross, deductions, net and rejects negative net', () {
      final res = computePayslip(4000000, [
        {'name': 'HRA', 'kind': 'earning', 'calc': 'percent_of_basic', 'value': 40},
        {'name': 'PF', 'kind': 'deduction', 'calc': 'percent_of_basic', 'value': 12},
      ]);
      expect(res, isNotNull);
      expect(res!['grossPaise'], 5600000);
      expect(res['deductionsPaise'], 480000);
      expect(res['netPaise'], 5120000);

      final invalid = computePayslip(10000, [
        {'name': 'Penalty', 'kind': 'deduction', 'calc': 'fixed', 'value': 25000},
      ]);
      expect(invalid, isNull);
    });

    test('libraryFine calculates overdue days and condition penalty', () {
      expect(libraryFine('2026-12-01', '2026-12-01', 'good', 50000), 0);
      expect(libraryFine('2026-12-01', '2026-12-04', 'good', 50000), 3 * kLibraryFinePerDayPaise);
      expect(libraryFine('2026-12-01', '2026-12-01', 'damaged', 50000), 25000);
      expect(libraryFine('2026-12-01', '2026-12-01', 'lost', 50000), 50000);
    });

    test('portalsFor and roleCanVisit enforce portal ordering and routes', () {
      expect(portalsFor(['parent', 'teacher']), ['teacher', 'parent']);
      expect(roleCanVisit('teacher', '/attendance'), isTrue);
      expect(roleCanVisit('student', '/hr'), isFalse);
      expect(roleCanVisit('parent', '/students/1234-uuid'), isTrue);
    });

    test('extractRefreshCookie parses mg_rt from Set-Cookie header', () {
      const header = 'mg_rt=tok_abc123; Path=/api/v1/auth; HttpOnly; SameSite=Strict';
      expect(extractRefreshCookie(header), 'tok_abc123');
      expect(extractRefreshCookie('mg_rt=; Path=/api/v1/auth'), '');
      expect(extractRefreshCookie('other=1'), isNull);
    });

    test('validateStrongPassword enforces 10+ chars with letters and numbers', () {
      expect(validateStrongPassword('short1'), isNotNull);
      expect(validateStrongPassword('onlylettersabcdefgh'), isNotNull);
      expect(validateStrongPassword('Greenwood2026'), isNull);
    });
  });
}
