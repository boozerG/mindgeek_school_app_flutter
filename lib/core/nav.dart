import 'package:flutter/material.dart';

class NavItem {
  final String label;
  final IconData icon;
  final String path;
  const NavItem({required this.label, required this.icon, required this.path});
}

class NavGroup {
  final String label;
  final List<NavItem> items;
  const NavGroup({required this.label, required this.items});
}

const Map<String, List<NavGroup>> kRoleNav = {
  'admin': [
    NavGroup(label: 'Overview', items: [
      NavItem(label: 'Dashboard', icon: Icons.dashboard_outlined, path: '/dashboard'),
    ]),
    NavGroup(label: 'Academics', items: [
      NavItem(label: 'Students', icon: Icons.school_outlined, path: '/students'),
      NavItem(label: 'Admissions', icon: Icons.person_add_alt_1_outlined, path: '/admissions'),
      NavItem(label: 'Academics', icon: Icons.menu_book_outlined, path: '/academics'),
      NavItem(label: 'Timetable', icon: Icons.schedule_outlined, path: '/timetable'),
      NavItem(label: 'Attendance', icon: Icons.fact_check_outlined, path: '/attendance'),
      NavItem(label: 'Examinations', icon: Icons.assignment_outlined, path: '/exams'),
      NavItem(label: 'Learning', icon: Icons.cast_for_education_outlined, path: '/learning'),
    ]),
    NavGroup(label: 'Management', items: [
      NavItem(label: 'Finance', icon: Icons.currency_rupee, path: '/finance'),
      NavItem(label: 'HR & Payroll', icon: Icons.work_outline, path: '/hr'),
      NavItem(label: 'Library', icon: Icons.local_library_outlined, path: '/library'),
      NavItem(label: 'Transport', icon: Icons.directions_bus_outlined, path: '/transport'),
      NavItem(label: 'Hostel', icon: Icons.hotel_outlined, path: '/hostel'),
      NavItem(label: 'Inventory', icon: Icons.inventory_2_outlined, path: '/inventory'),
    ]),
    NavGroup(label: 'Workspace', items: [
      NavItem(label: 'Action centre', icon: Icons.checklist_rtl_outlined, path: '/workflow'),
      NavItem(label: 'Communication', icon: Icons.forum_outlined, path: '/communication'),
      NavItem(label: 'Events', icon: Icons.event_outlined, path: '/events'),
      NavItem(label: 'Reports', icon: Icons.bar_chart_outlined, path: '/reports'),
      NavItem(label: 'Mindgeek AI', icon: Icons.auto_awesome_outlined, path: '/ai'),
      NavItem(label: 'My leave & payslips', icon: Icons.account_balance_wallet_outlined, path: '/me'),
      NavItem(label: 'Settings', icon: Icons.settings_outlined, path: '/settings'),
    ]),
  ],
  'teacher': [
    NavGroup(label: 'Overview', items: [
      NavItem(label: 'My day', icon: Icons.dashboard_outlined, path: '/teacher'),
    ]),
    NavGroup(label: 'Teaching', items: [
      NavItem(label: 'Attendance', icon: Icons.fact_check_outlined, path: '/attendance'),
      NavItem(label: 'Timetable', icon: Icons.schedule_outlined, path: '/timetable'),
      NavItem(label: 'Classroom', icon: Icons.cast_for_education_outlined, path: '/learning'),
      NavItem(label: 'Library', icon: Icons.local_library_outlined, path: '/library'),
      NavItem(label: 'Examinations', icon: Icons.assignment_outlined, path: '/exams'),
      NavItem(label: 'Students', icon: Icons.school_outlined, path: '/students'),
    ]),
    NavGroup(label: 'Workspace', items: [
      NavItem(label: 'Action centre', icon: Icons.checklist_rtl_outlined, path: '/workflow'),
      NavItem(label: 'Messages', icon: Icons.forum_outlined, path: '/communication'),
      NavItem(label: 'My leave & payslips', icon: Icons.account_balance_wallet_outlined, path: '/me'),
      NavItem(label: 'Events', icon: Icons.event_outlined, path: '/events'),
      NavItem(label: 'Mindgeek AI', icon: Icons.auto_awesome_outlined, path: '/ai'),
    ]),
  ],
  'parent': [
    NavGroup(label: 'Overview', items: [
      NavItem(label: 'Home', icon: Icons.home_outlined, path: '/parent'),
    ]),
    NavGroup(label: 'My children', items: [
      NavItem(label: "Children's profiles", icon: Icons.school_outlined, path: '/students'),
      NavItem(label: 'Classroom', icon: Icons.cast_for_education_outlined, path: '/learning'),
      NavItem(label: 'Timetable', icon: Icons.schedule_outlined, path: '/timetable'),
      NavItem(label: 'Fees & payments', icon: Icons.currency_rupee, path: '/finance'),
      NavItem(label: 'Library', icon: Icons.local_library_outlined, path: '/library'),
      NavItem(label: 'Transport', icon: Icons.directions_bus_outlined, path: '/transport'),
      NavItem(label: 'Hostel', icon: Icons.hotel_outlined, path: '/hostel'),
      NavItem(label: 'Messages', icon: Icons.forum_outlined, path: '/communication'),
      NavItem(label: 'Events', icon: Icons.event_outlined, path: '/events'),
      NavItem(label: 'Mindgeek AI', icon: Icons.auto_awesome_outlined, path: '/ai'),
    ]),
  ],
  'student': [
    NavGroup(label: 'Overview', items: [
      NavItem(label: 'My dashboard', icon: Icons.home_outlined, path: '/student'),
    ]),
    NavGroup(label: 'Learning', items: [
      NavItem(label: 'My profile', icon: Icons.person_outline, path: '/students'),
      NavItem(label: 'Classroom', icon: Icons.cast_for_education_outlined, path: '/learning'),
      NavItem(label: 'Timetable', icon: Icons.schedule_outlined, path: '/timetable'),
      NavItem(label: 'Library', icon: Icons.local_library_outlined, path: '/library'),
      NavItem(label: 'Transport', icon: Icons.directions_bus_outlined, path: '/transport'),
      NavItem(label: 'Events & clubs', icon: Icons.event_outlined, path: '/events'),
      NavItem(label: 'AI tutor', icon: Icons.auto_awesome_outlined, path: '/ai'),
    ]),
  ],
  'superadmin': [
    NavGroup(label: 'Platform', items: [
      NavItem(label: 'Tenants', icon: Icons.apartment_outlined, path: '/saas'),
      NavItem(label: 'School view', icon: Icons.dashboard_outlined, path: '/dashboard'),
      NavItem(label: 'Settings', icon: Icons.settings_outlined, path: '/settings'),
    ]),
  ],
};

List<NavItem> flatNavFor(String role) =>
    (kRoleNav[role] ?? kRoleNav['admin']!).expand((g) => g.items).toList();

bool roleCanVisit(String role, String url) {
  final clean = url.split(RegExp(r'[?#]')).first;
  return flatNavFor(role).any((i) => clean == i.path || clean.startsWith('${i.path}/'));
}
