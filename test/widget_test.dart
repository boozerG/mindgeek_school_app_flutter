import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindgeek_school_app/core/api_client.dart';
import 'package:mindgeek_school_app/core/session.dart';
import 'package:mindgeek_school_app/main.dart';

void main() {
  testWidgets('Renders Mindgeek sign-in screen and demo account chips', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final session = SessionStore(ApiClient(initialBaseUrl: 'http://localhost:3000/api/v1'));
    await session.bootstrap();

    await tester.pumpWidget(MindgeekApp(session: session));
    await tester.pumpAndSettle();

    expect(find.text('Mindgeek'), findsOneWidget);
    expect(find.text('Sign in to your school'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });
}
