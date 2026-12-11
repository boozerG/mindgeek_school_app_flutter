import 'package:flutter/material.dart';
import 'core/api_client.dart';
import 'core/session.dart';
import 'core/theme.dart';
import 'features/auth_screens.dart';
import 'features/shell_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final session = SessionStore(ApiClient());
  session.bootstrap();
  runApp(MindgeekApp(session: session));
}

class MindgeekApp extends StatelessWidget {
  final SessionStore session;
  const MindgeekApp({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        return MaterialApp(
          title: 'Mindgeek School',
          debugShowCheckedModeBanner: false,
          themeMode: session.themeMode,
          theme: buildMgTheme(
            brightness: Brightness.light,
            baseKey: session.basePreset,
            accentKey: session.accentPreset,
          ),
          darkTheme: buildMgTheme(
            brightness: Brightness.dark,
            baseKey: session.basePreset,
            accentKey: session.accentPreset,
          ),
          home: session.restoring
              ? const Scaffold(body: Center(child: CircularProgressIndicator()))
              : session.loggedIn
                  ? ShellScreen(session: session)
                  : LoginScreen(session: session),
        );
      },
    );
  }
}
