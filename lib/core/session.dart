import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client.dart';
import 'shared.dart';

class SessionStore extends ChangeNotifier {
  final ApiClient api;
  SharedPreferences? _prefs;

  Map<String, dynamic>? _user;
  String? _chosenPortal;
  bool _restoring = true;

  ThemeMode _themeMode = ThemeMode.light;
  String _basePreset = 'warm';
  String _accentPreset = 'mindgeek';

  List<Map<String, dynamic>> _campuses = [];
  List<Map<String, dynamic>> _academicYears = [];
  String _activeCampus = 'Main Campus';
  String _activeYear = '2026–2027';
  String? _activeYearId;

  String _currentPath = '/dashboard';
  String? _selectedStudentId;

  SessionStore(this.api) {
    api.onSessionIssued = (token, user) {
      _user = user;
      _syncHomeIfInvalid();
      notifyListeners();
    };
    api.onSessionCleared = () {
      _user = null;
      notifyListeners();
    };
  }

  bool get restoring => _restoring;
  bool get loggedIn => _user != null;
  Map<String, dynamic>? get user => _user;
  String get userId => _user?['id']?.toString() ?? '';
  String get userName => _user?['name']?.toString() ?? '';
  String get userEmail => _user?['email']?.toString() ?? '';
  bool get isPlatformAdmin => _user?['platformAdmin'] == true;
  bool get mfaEnabled => _user?['mfaEnabled'] == true;
  Map<String, dynamic>? get tenant =>
      _user?['tenant'] is Map ? Map<String, dynamic>.from(_user!['tenant'] as Map) : null;
  String get tenantName => tenant?['name']?.toString() ?? 'Mindgeek Platform';
  String get tenantSlug => tenant?['slug']?.toString() ?? '';

  ThemeMode get themeMode => _themeMode;
  String get basePreset => _basePreset;
  String get accentPreset => _accentPreset;

  List<Map<String, dynamic>> get campuses => _campuses;
  List<Map<String, dynamic>> get academicYears => _academicYears;
  String get activeCampus => _activeCampus;
  String get activeYear => _activeYear;
  String? get activeYearId => _activeYearId;

  String get currentPath => _currentPath;
  String? get selectedStudentId => _selectedStudentId;

  List<String> get permissions =>
      (_user?['permissions'] as List?)?.map((e) => e.toString()).toList() ?? const [];

  List<Map<String, dynamic>> get roles =>
      (_user?['roles'] as List?)
          ?.map((e) => Map<String, dynamic>.from(e as Map))
          .toList() ??
      const [];

  List<String> get portals {
    if (_user == null) return const [];
    if (isPlatformAdmin) return const ['superadmin'];
    return portalsFor(roles.map((r) => r['key'].toString()));
  }

  String get role {
    final p = portals;
    if (p.isEmpty) return 'admin';
    if (_chosenPortal != null && p.contains(_chosenPortal)) return _chosenPortal!;
    return p.first;
  }

  String get homePath => homeFor(role);

  static String homeFor(String portal) => switch (portal) {
        'teacher' => '/teacher',
        'parent' => '/parent',
        'student' => '/student',
        'superadmin' => '/saas',
        _ => '/dashboard',
      };

  static String titleFor(String portal) => switch (portal) {
        'teacher' => 'Teacher',
        'parent' => 'Parent',
        'student' => 'Student',
        'superadmin' => 'Mindgeek Platform',
        _ => 'School Administration',
      };

  String get roleTitle {
    final r = role;
    if (r == 'admin' && roles.isNotEmpty) {
      return roles.map((e) => e['name']).join(', ');
    }
    return titleFor(r);
  }

  String get initials {
    final parts = userName
        .split(RegExp(r'\s+'))
        .where((w) => RegExp(r'^[A-Za-z]').hasMatch(w) && !RegExp(r'^(Dr|Mr|Mrs|Ms)\.?$').hasMatch(w))
        .toList();
    if (parts.isEmpty) return '?';
    return parts.take(2).map((w) => w[0].toUpperCase()).join();
  }

  bool can(String permission) => isPlatformAdmin || permissions.contains(permission);

  Future<void> bootstrap() async {
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;
    await api.init(prefs);

    _chosenPortal = prefs.getString('mg-portal');
    _basePreset = prefs.getString('mg-base') ?? 'warm';
    _accentPreset = prefs.getString('mg-accent') ?? 'mindgeek';
    _themeMode = switch (prefs.getString('mg-theme')) {
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.light,
    };

    if (api.hasRefreshCookie) {
      final ok = await api.refreshSession();
      if (ok && !isPlatformAdmin) {
        await loadSchoolContext();
      }
    }
    _restoring = false;
    _currentPath = homePath;
    notifyListeners();
  }

  /// Returns an `mfaToken` when 2FA verification is required, or `null` when signed in.
  Future<String?> login({String? school, required String email, required String password}) async {
    final slug = (school ?? '').trim().toLowerCase();
    final res = Map<String, dynamic>.from(await api.post(
      '/auth/login',
      body: cleanBody({
        'school': slug.isEmpty ? null : slug,
        'email': email.trim(),
        'password': password,
      }),
    ) as Map);

    if (res['status'] == 'mfa_required') {
      return res['mfaToken']?.toString();
    }
    await _acceptSession(res);
    return null;
  }

  Future<void> verifyMfa({required String mfaToken, required String code}) async {
    final res = Map<String, dynamic>.from(await api.post(
      '/auth/mfa/verify',
      body: {'mfaToken': mfaToken, 'code': code.trim()},
    ) as Map);
    if (res['status'] == 'ok') {
      await _acceptSession(res);
    }
  }

  Future<void> _acceptSession(Map<String, dynamic> res) async {
    api.setAccessToken(res['accessToken']?.toString());
    _user = Map<String, dynamic>.from(res['user'] as Map);
    _currentPath = homePath;
    _selectedStudentId = null;
    if (!isPlatformAdmin) {
      await loadSchoolContext();
    }
    notifyListeners();
  }

  Future<void> reloadUser() async {
    final u = await api.get('/auth/me');
    if (u is Map) {
      _user = Map<String, dynamic>.from(u);
      notifyListeners();
    }
  }

  Future<void> loadSchoolContext() async {
    if (_user == null || isPlatformAdmin) return;
    try {
      final results = await Future.wait([
        api.get('/campuses'),
        api.get('/academic-years'),
      ]);
      if (results[0] is List) {
        _campuses = (results[0] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        if (_campuses.isNotEmpty) {
          final primary = _campuses.firstWhere((c) => c['isPrimary'] == true, orElse: () => _campuses.first);
          _activeCampus = primary['name']?.toString() ?? _activeCampus;
        }
      }
      if (results[1] is List) {
        _academicYears = (results[1] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        if (_academicYears.isNotEmpty) {
          final cur = _academicYears.firstWhere((y) => y['isCurrent'] == true, orElse: () => _academicYears.first);
          _activeYear = cur['name']?.toString() ?? _activeYear;
          _activeYearId = cur['id']?.toString();
        }
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> logout() async {
    try {
      await api.post('/auth/logout', body: const {});
    } catch (_) {}
    await api.clearTokens();
    _user = null;
    _campuses = [];
    _academicYears = [];
    _selectedStudentId = null;
    notifyListeners();
  }

  void switchRole(String nextRole) {
    if (!portals.contains(nextRole)) return;
    _chosenPortal = nextRole;
    _prefs?.setString('mg-portal', nextRole);
    _currentPath = homeFor(nextRole);
    _selectedStudentId = null;
    notifyListeners();
  }

  void navigate(String path, {String? studentId}) {
    if (path.startsWith('/students/') && path.length > '/students/'.length) {
      _currentPath = '/students';
      _selectedStudentId = path.substring('/students/'.length).split('?').first;
    } else {
      _currentPath = path.split('?').first;
      _selectedStudentId = studentId;
    }
    notifyListeners();
  }

  void selectCampus(String name) {
    _activeCampus = name;
    notifyListeners();
  }

  void selectAcademicYear(String name, String? id) {
    _activeYear = name;
    _activeYearId = id;
    notifyListeners();
  }

  void setThemeMode(ThemeMode mode) {
    _themeMode = mode;
    final key = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
    };
    _prefs?.setString('mg-theme', key);
    notifyListeners();
  }

  void setBasePreset(String key) {
    _basePreset = key;
    _prefs?.setString('mg-base', key);
    notifyListeners();
  }

  void setAccentPreset(String key) {
    _accentPreset = key;
    _prefs?.setString('mg-accent', key);
    notifyListeners();
  }

  void _syncHomeIfInvalid() {
    if (_currentPath.isEmpty || _currentPath == '/login') {
      _currentPath = homePath;
    }
  }
}
