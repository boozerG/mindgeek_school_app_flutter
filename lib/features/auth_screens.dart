import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/session.dart';
import '../core/shared.dart';
import '../core/theme.dart';
import '../core/ui.dart';

class LoginScreen extends StatefulWidget {
  final SessionStore session;
  const LoginScreen({super.key, required this.session});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _schoolCtrl = TextEditingController(text: 'greenwood');
  final _emailCtrl = TextEditingController(text: 'principal@greenwood.example');
  final _passCtrl = TextEditingController(text: kDemoPassword);
  final _mfaCtrl = TextEditingController();

  String _selectedEmail = 'principal@greenwood.example';
  String? _mfaToken;
  String? _error;
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    _schoolCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _mfaCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitLogin() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_mfaToken != null) {
        await widget.session.verifyMfa(mfaToken: _mfaToken!, code: _mfaCtrl.text);
      } else {
        final token = await widget.session.login(
          school: _schoolCtrl.text,
          email: _emailCtrl.text,
          password: _passCtrl.text,
        );
        if (token != null) {
          setState(() => _mfaToken = token);
        }
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openServerDialog() {
    final ctrl = TextEditingController(text: widget.session.api.baseUrl);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('API Server URL'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: ctrl,
              decoration: const InputDecoration(
                labelText: 'Base URL',
                hintText: 'http://localhost:3000/api/v1',
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ActionChip(
                  label: const Text('Render Cloud', style: TextStyle(fontSize: 11.5)),
                  onPressed: () => ctrl.text = ApiClient.cloudApiUrl,
                ),
                ActionChip(
                  label: const Text('Android Emulator', style: TextStyle(fontSize: 11.5)),
                  onPressed: () => ctrl.text = 'http://10.0.2.2:3000/api/v1',
                ),
                ActionChip(
                  label: const Text('Localhost', style: TextStyle(fontSize: 11.5)),
                  onPressed: () => ctrl.text = 'http://localhost:3000/api/v1',
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Default on mobile is https://mindgeek.onrender.com/api/v1 (first request after idle may take ~40s to wake Render).',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              await widget.session.api.setBaseUrl(ctrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
              showToast(context, 'Server set to ${widget.session.api.baseUrl}');
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _openForgotSheet() {
    final school = TextEditingController(text: _schoolCtrl.text);
    final email = TextEditingController(text: _emailCtrl.text);
    showFormSheet<void>(
      context,
      title: 'Reset your password',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: school,
            decoration: const InputDecoration(labelText: 'School workspace (optional for platform admin)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: email,
            decoration: const InputDecoration(labelText: 'Email address'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                final res = await widget.session.api.post(
                  '/auth/password/forgot',
                  body: cleanBody({
                    'school': school.text.trim().isEmpty ? null : school.text.trim().toLowerCase(),
                    'email': email.text.trim(),
                  }),
                );
                if (ctx.mounted) Navigator.pop(ctx);
                final msg = (res is Map ? res['message']?.toString() : null) ??
                    'If an account exists, a reset link has been sent.';
                showToast(context, msg);
              } catch (e) {
                showToast(context, e.toString(), error: true);
              }
            },
            child: const Text('Send reset link'),
          ),
        ],
      ),
    );
  }

  void _openTokenPasswordSheet({required bool isInvite}) {
    final tokenCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    showFormSheet<void>(
      context,
      title: isInvite ? 'Accept invitation' : 'Set new password with token',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: tokenCtrl,
            decoration: InputDecoration(
              labelText: isInvite ? 'Invitation token' : 'Password reset token',
              hintText: 'Paste token from email link',
            ),
          ),
          if (isInvite) ...[
            const SizedBox(height: 12),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Your full name (optional)'),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: passCtrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'New password',
              helperText: 'Min 10 characters with letters and numbers',
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              final err = validateStrongPassword(passCtrl.text);
              if (err != null) {
                showToast(ctx, err, error: true);
                return;
              }
              try {
                if (isInvite) {
                  await widget.session.api.post(
                    '/auth/invitations/accept',
                    body: cleanBody({
                      'token': tokenCtrl.text.trim(),
                      'password': passCtrl.text,
                      'name': nameCtrl.text.trim().isEmpty ? null : nameCtrl.text.trim(),
                    }),
                  );
                } else {
                  await widget.session.api.post(
                    '/auth/password/reset',
                    body: {
                      'token': tokenCtrl.text.trim(),
                      'password': passCtrl.text,
                    },
                  );
                }
                if (ctx.mounted) Navigator.pop(ctx);
                showToast(context, 'Password updated. You can now sign in.');
              } catch (e) {
                showToast(ctx, e.toString(), error: true);
              }
            },
            child: Text(isInvite ? 'Activate account' : 'Reset password'),
          ),
        ],
      ),
    );
  }

  void _openOnboardingWizard() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const OnboardingWizardScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = MgColors.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: c.primaryFill,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'M',
                          style: TextStyle(
                            color: c.onPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 20,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Mindgeek',
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                                color: c.text,
                              ),
                            ),
                            Text(
                              'Smarter schools. Brighter minds.',
                              style: TextStyle(fontSize: 12.5, color: c.muted),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Configure API server',
                        icon: const Icon(Icons.dns_outlined),
                        onPressed: _openServerDialog,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  MgCard(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _mfaToken != null ? 'Two-factor verification' : 'Sign in to your school',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: c.text),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _mfaToken != null
                              ? 'Enter the 6-digit code from your authenticator app.'
                              : 'Leave workspace blank only for Platform Superadmin.',
                          style: TextStyle(fontSize: 12.5, color: c.muted),
                        ),
                        const SizedBox(height: 16),
                        if (_error != null) ...[
                          ErrorBanner(_error!),
                          const SizedBox(height: 14),
                        ],
                        if (_mfaToken != null) ...[
                          TextField(
                            controller: _mfaCtrl,
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            decoration: const InputDecoration(
                              labelText: '6-digit verification code',
                              counterText: '',
                            ),
                            onSubmitted: (_) => _submitLogin(),
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _busy ? null : _submitLogin,
                            child: Text(_busy ? 'Verifying...' : 'Verify & sign in'),
                          ),
                          TextButton(
                            onPressed: () => setState(() {
                              _mfaToken = null;
                              _mfaCtrl.clear();
                              _error = null;
                            }),
                            child: const Text('Back to sign in'),
                          ),
                        ] else ...[
                          TextField(
                            controller: _schoolCtrl,
                            decoration: const InputDecoration(
                              labelText: 'School workspace',
                              hintText: 'e.g. greenwood',
                              prefixIcon: Icon(Icons.domain_outlined, size: 19),
                            ),
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            value: _selectedEmail,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              prefixIcon: Icon(Icons.mail_outline, size: 19),
                            ),
                            items: [
                              ...kDemoAccounts.map(
                                (d) => DropdownMenuItem(
                                  value: d.email,
                                  child: Text(
                                    '${d.email} — ${d.role} (${d.label})',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                ),
                              ),
                              const DropdownMenuItem(
                                value: '__custom__',
                                child: Text('Other / custom email…', style: TextStyle(fontSize: 13)),
                              ),
                            ],
                            onChanged: (v) {
                              if (v == null) return;
                              setState(() {
                                _selectedEmail = v;
                                _error = null;
                                if (v == '__custom__') {
                                  _emailCtrl.clear();
                                } else {
                                  final hit = kDemoAccounts.firstWhere((d) => d.email == v);
                                  _schoolCtrl.text = hit.school;
                                  _emailCtrl.text = hit.email;
                                  if (_passCtrl.text.trim().isEmpty) {
                                    _passCtrl.text = kDemoPassword;
                                  }
                                }
                              });
                            },
                          ),
                          if (_selectedEmail == '__custom__') ...[
                            const SizedBox(height: 12),
                            TextField(
                              controller: _emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(
                                labelText: 'Custom email address',
                                prefixIcon: Icon(Icons.alternate_email, size: 19),
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          TextField(
                            controller: _passCtrl,
                            obscureText: _obscure,
                            decoration: InputDecoration(
                              labelText: 'Password',
                              prefixIcon: const Icon(Icons.lock_outline, size: 19),
                              suffixIcon: IconButton(
                                icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 19),
                                onPressed: () => setState(() => _obscure = !_obscure),
                              ),
                            ),
                            onSubmitted: (_) => _submitLogin(),
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _busy ? null : _submitLogin,
                            child: Text(_busy ? 'Signing in...' : 'Sign in'),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              TextButton(
                                onPressed: _openForgotSheet,
                                child: const Text('Forgot password?'),
                              ),
                              TextButton(
                                onPressed: () async {
                                  try {
                                    final res = await widget.session.api.get('/auth/sso/google');
                                    final msg = (res is Map ? res['message']?.toString() : null) ??
                                        'SSO is not configured yet.';
                                    showToast(context, msg);
                                  } catch (e) {
                                    showToast(context, e.toString(), error: true);
                                  }
                                },
                                child: const Text('Continue with SSO'),
                              ),
                            ],
                          ),
                          const Divider(height: 18),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            alignment: WrapAlignment.center,
                            children: [
                              TextButton(
                                onPressed: () => _openTokenPasswordSheet(isInvite: false),
                                child: const Text('Have a reset token?'),
                              ),
                              TextButton(
                                onPressed: () => _openTokenPasswordSheet(isInvite: true),
                                child: const Text('Accept invite token'),
                              ),
                              TextButton(
                                onPressed: _openOnboardingWizard,
                                child: const Text('School setup preview'),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_mfaToken == null) ...[
                    const SizedBox(height: 16),
                    MgCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Quick Demo Accounts (tap to fill)',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.muted),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: kDemoAccounts.map((d) {
                              return ActionChip(
                                label: Text('${d.label} · ${d.role}', style: const TextStyle(fontSize: 11.5)),
                                onPressed: () {
                                  setState(() {
                                    _selectedEmail = d.email;
                                    _schoolCtrl.text = d.school;
                                    _emailCtrl.text = d.email;
                                    if (_passCtrl.text.trim().isEmpty) {
                                      _passCtrl.text = kDemoPassword;
                                    }
                                    _error = null;
                                  });
                                },
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Client-only 4-step preview onboarding wizard matching `/onboarding` in the web app.
class OnboardingWizardScreen extends StatefulWidget {
  const OnboardingWizardScreen({super.key});

  @override
  State<OnboardingWizardScreen> createState() => _OnboardingWizardScreenState();
}

class _OnboardingWizardScreenState extends State<OnboardingWizardScreen> {
  int _step = 0;
  final _name = TextEditingController(text: 'Sunrise Academy');
  final _city = TextEditingController(text: 'Bengaluru');
  String _board = 'CBSE';
  final _year = TextEditingController(text: '2026–2027');
  final Set<String> _stages = {'Primary', 'Middle', 'Secondary'};
  final List<String> _invites = ['principal@sunrise.example', 'admin@sunrise.example'];
  final _inviteCtrl = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _city.dispose();
    _year.dispose();
    _inviteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = MgColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Set up your school · Preview')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Stepper(
            currentStep: _step,
            onStepContinue: () {
              if (_step < 3) {
                setState(() => _step++);
              } else {
                Navigator.pop(context);
              }
            },
            onStepCancel: () {
              if (_step > 0) {
                setState(() => _step--);
              } else {
                Navigator.pop(context);
              }
            },
            steps: [
              Step(
                title: const Text('School profile'),
                isActive: _step >= 0,
                content: Column(
                  children: [
                    TextField(controller: _name, decoration: const InputDecoration(labelText: 'School name')),
                    const SizedBox(height: 10),
                    TextField(controller: _city, decoration: const InputDecoration(labelText: 'City')),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: _board,
                      decoration: const InputDecoration(labelText: 'Curriculum board'),
                      items: kBoards.map((b) => DropdownMenuItem(value: b, child: Text(b))).toList(),
                      onChanged: (v) => setState(() => _board = v ?? 'CBSE'),
                    ),
                  ],
                ),
              ),
              Step(
                title: const Text('Academics'),
                isActive: _step >= 1,
                content: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(controller: _year, decoration: const InputDecoration(labelText: 'Academic year')),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: ['Pre-Primary', 'Primary', 'Middle', 'Secondary', 'Senior Secondary']
                          .map((s) => FilterChip(
                                label: Text(s),
                                selected: _stages.contains(s),
                                onSelected: (on) => setState(() => on ? _stages.add(s) : _stages.remove(s)),
                              ))
                          .toList(),
                    ),
                  ],
                ),
              ),
              Step(
                title: const Text('Team invitations'),
                isActive: _step >= 2,
                content: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _inviteCtrl,
                            decoration: const InputDecoration(labelText: 'Staff email'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: () {
                            if (_inviteCtrl.text.trim().isNotEmpty) {
                              setState(() {
                                _invites.add(_inviteCtrl.text.trim());
                                _inviteCtrl.clear();
                              });
                            }
                          },
                          child: const Text('Add'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _invites
                          .map((e) => Chip(
                                label: Text(e),
                                onDeleted: () => setState(() => _invites.remove(e)),
                              ))
                          .toList(),
                    ),
                  ],
                ),
              ),
              Step(
                title: const Text('Ready'),
                isActive: _step >= 3,
                content: MgCard(
                  color: c.primarySoft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_name.text} (${_city.text}) · $_board',
                        style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Preview complete. Live tenant workspaces are provisioned by a Mindgeek Platform Admin from the Tenants console (/saas), which emails an owner activation link.',
                        style: TextStyle(fontSize: 12.5, color: c.muted),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
