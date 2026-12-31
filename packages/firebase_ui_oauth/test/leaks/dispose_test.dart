// m72: the provider button disposes the text painter it measures its label
// with (m72_common_utils#75). Leak tracking is on for this folder
// (flutter_test_config.dart), so the file fails at the end if it leaks.

import 'package:firebase_ui_oauth/firebase_ui_oauth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../flutterfire_ui_oauth_test.dart' as base;

void main() {
  testWidgets('the provider button disposes its text painter', (tester) async {
    await tester.pumpWidget(
      DefaultAssetBundle(
        bundle: base.FakeAssetBundle(),
        child: MaterialApp(
          home: Scaffold(
            body: OAuthProviderButtonBase(
              provider: base.FakeOAuthProvider(),
              label: 'Sign in with Google',
              loadingIndicator: const CircularProgressIndicator(),
              auth: base.FakeAuth(),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Sign in with Google'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
