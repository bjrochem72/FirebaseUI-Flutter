// m72: the sign-in widgets dispose what they make (m72_common_utils#75). Leak
// tracking is on for this folder (flutter_test_config.dart), so each test
// fails at the end of the file if anything below is left undisposed.

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' as fba;
import 'package:firebase_ui_auth/firebase_ui_auth.dart';
import 'package:firebase_ui_auth/src/screens/internal/responsive_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';

import '../test_utils.dart';

/// A signed-in user whose email is not verified yet. [reloaded] lets a test
/// finish a reload whenever it chooses.
class _UnverifiedUser extends MockUser {
  final reloaded = Completer<void>();

  /// Becomes true when the user taps the link in the email.
  bool verified = false;

  @override
  String? get email => 'rider@example.com';

  @override
  bool get emailVerified => verified;

  @override
  Future<void> sendEmailVerification([
    fba.ActionCodeSettings? settings,
  ]) async {}

  @override
  Future<void> reload() => reloaded.future;
}

void main() {
  testWidgets('the email form disposes its controllers and focus nodes', (
    tester,
  ) async {
    await tester.pumpWidget(
      TestMaterialApp(
        child: EmailForm(auth: MockAuth(), action: AuthAction.signIn),
      ),
    );
    await tester.enterText(
      find.byType(TextFormField).first,
      'rider@example.com',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the sign-in view disposes its register link and its flow', (
    tester,
  ) async {
    await tester.pumpWidget(
      TestMaterialApp(
        child: LoginView(
          auth: MockAuth(),
          action: AuthAction.signIn,
          providers: [EmailAuthProvider()],
        ),
      ),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'the responsive page disposes its scroll controller and padding',
    (tester) async {
      await tester.pumpWidget(
        const TestMaterialApp(
          child: ResponsivePage(child: SizedBox(height: 40)),
        ),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'a sign-in that ends after its screen is gone is dropped, not thrown',
    (tester) async {
      late AuthFlow flow;
      await tester.pumpWidget(
        TestMaterialApp(
          child: AuthFlowBuilder<EmailAuthController>(
            auth: MockAuth(),
            provider: EmailAuthProvider(),
            builder: (context, state, ctrl, child) {
              flow = ctrl as AuthFlow;
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpWidget(const SizedBox.shrink());

      // The provider reports a late result on the flow it still holds.
      flow.onBeforeSignIn();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a flow passed in is not disposed by the builder', (
    tester,
  ) async {
    final flow = EmailAuthFlow(provider: EmailAuthProvider(), auth: MockAuth());
    addTearDown(flow.dispose);
    await tester.pumpWidget(
      TestMaterialApp(
        child: AuthFlowBuilder<EmailAuthController>(
          auth: MockAuth(),
          flow: flow,
          builder: (_, _, _, _) => const SizedBox(),
        ),
      ),
    );
    await tester.pumpWidget(const SizedBox.shrink());

    // Still usable by its owner.
    flow.addListener(() {});
    flow.value = const SigningIn();
    expect(flow.value, isA<SigningIn>());
  });

  testWidgets('the verify email screen disposes its controller', (
    tester,
  ) async {
    final auth = MockAuth()..user = _UnverifiedUser();
    await tester.pumpWidget(
      TestMaterialApp(child: EmailVerificationScreen(auth: auth)),
    );
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test(
    'a verification result that lands after dispose is dropped, not thrown',
    () async {
      final user = _UnverifiedUser();
      final controller = EmailVerificationController(
        MockAuth()..user = user,
        appLinks: MockAppLinks(),
      );
      final reload = controller.reload();
      controller.dispose();

      // The user verifies, and the reload ends after the screen has gone.
      user.verified = true;
      user.reloaded.complete();
      await expectLater(reload, completes);
    },
  );

  testWidgets('the forgot password view disposes its email field', (
    tester,
  ) async {
    await tester.pumpWidget(
      TestMaterialApp(
        child: ForgotPasswordView(auth: MockAuth(), email: 'rider@example.com'),
      ),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the email link view disposes its email field', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final provider = EmailLinkAuthProvider(
      actionCodeSettings: fba.ActionCodeSettings(url: 'https://example.com'),
      appLinks: MockAppLinks(),
    );
    await tester.pumpWidget(
      TestMaterialApp(
        child: EmailLinkSignInView(provider: provider, auth: MockAuth()),
      ),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the phone input disposes its fields and focus node', (
    tester,
  ) async {
    await tester.pumpWidget(
      const TestMaterialApp(child: PhoneInput(initialCountryCode: 'IE')),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the SMS code input disposes its focus node', (tester) async {
    await tester.pumpWidget(const TestMaterialApp(child: SMSCodeInput()));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the editable display name disposes its field', (tester) async {
    await tester.pumpWidget(
      TestMaterialApp(
        child: EditableUserDisplayName(
          auth: MockAuth()..user = _UnverifiedUser(),
        ),
      ),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the profile screen disposes its email verification badge', (
    tester,
  ) async {
    setFirebaseUiIsTestMode(true);
    addTearDown(() => setFirebaseUiIsTestMode(false));
    final auth = MockAuth()..user = _UnverifiedUser();
    await tester.pumpWidget(
      TestMaterialApp(
        child: ProfileScreen(auth: auth, providers: [EmailAuthProvider()]),
      ),
    );
    await tester.pump();
    expect(find.byType(EditableUserDisplayName), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
