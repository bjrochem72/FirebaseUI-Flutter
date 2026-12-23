// Copyright 2022, the Chromium project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:firebase_auth/firebase_auth.dart' as fba;
import 'package:flutter/foundation.dart';
import 'package:firebase_ui_oauth/firebase_ui_oauth.dart';

import 'theme.dart';

/// A Firebase UI Auth provider which should be used to add Apple Sign In
/// to your app.
///
/// It is recommended to check if the current platform supports Apple Sign In.
/// This could be achieved with `device_info_plus` package.
///
/// ```dart
/// import 'package:firebase_ui_auth/firebase_ui_auth.dart';
/// import 'package:device_info_plus/device_info_plus.dart';
///
/// Future<void> main() async {
///   WidgetsFlutterBinding.ensureInitialized();
///
///   final deviceInfo = DeviceInfoPlugin();
///   final iosInfo = await deviceInfo.iosInfo;
///
///   FirebaseUIAuth.configureProviders([
///     if ((double.tryParse(iosInfo.systemVersion) ?? 0) >= 13) AppleProvider(),
///   ]);
///
///   runApp(MyApp());
/// }
/// Apple's "the user closed the sheet" (`ASAuthorizationError.canceled`,
/// 1001) in every shape the text of an error can carry it: the older
/// `Code: 1001`, `...AuthorizationError Code=1001`, and the plain text of an
/// NSError, `...AuthorizationError error 1001.`. The iPhone's time-out is
/// -1001 and does not match.
final _appleCancelPattern = RegExp(
  r'Code:\s*1001\b|AuthorizationError\s+(?:Code=|error\s+)1001\b',
);

/// Whether [error] means that the user closed the Apple sign-in sheet. Firebase
/// reports it as code `canceled`, as `web-context-canceled` (the web flow on
/// Android), or as another code such as `unknown` with Apple's 1001 only in
/// its text.
@visibleForTesting
bool isAppleSignInCancel(Object error) {
  if (error is! fba.FirebaseAuthException) return false;
  if (error.code == 'canceled' || error.code == 'web-context-canceled') {
    return true;
  }
  return _appleCancelPattern.hasMatch(error.message ?? '');
}

class AppleProvider extends OAuthProvider {
  @override
  final providerId = 'apple.com';

  @override
  final style = const AppleProviderButtonStyle();

  /// {@template ui.auth.oauth.apple_provider.scopes}
  /// The scopes that will be passed down to the [fba.AppleAuthProvider].
  /// {@endtemplate}
  final Set<String> scopes;

  @override
  fba.AppleAuthProvider firebaseAuthProvider = fba.AppleAuthProvider();

  AppleProvider({
    /// {@macro ui.auth.oauth.apple_provider.scopes}
    this.scopes = const <String>{'email'},
  }) {
    scopes.forEach(firebaseAuthProvider.addScope);
  }

  @override
  void mobileSignIn(AuthAction action) {
    authListener.onBeforeSignIn();

    // Linking is also used to upgrade an anonymous user, so that the
    // anonymous uid survives the sign in.
    if (action == AuthAction.link || shouldUpgradeAnonymous) {
      final currentUser = auth.currentUser;

      // Only AuthAction.link can reach this with no user, since
      // shouldUpgradeAnonymous is false when currentUser is null. Reporting it
      // matters because a null-shorting call would leave the flow stuck in its
      // loading state with no error and no completion.
      if (currentUser == null) {
        authListener.onError(
          fba.FirebaseAuthException(
            code: 'no-current-user',
            message:
                'AuthAction.link requires a signed in user to link the '
                'Apple credential to, but FirebaseAuth.currentUser is null.',
          ),
        );
        return;
      }

      currentUser
          .linkWithProvider(firebaseAuthProvider)
          .then(_onLinked)
          .catchError(handleSignInError);
      return;
    }

    auth
        .signInWithProvider(firebaseAuthProvider)
        .then(authListener.onSignedIn)
        .catchError(handleSignInError);
  }

  /// Sends a closed Apple sheet to [AuthListener.onCanceled], as the Google
  /// provider and the platform sign-in already do, so no error text shows
  /// under the button. Every other error still goes to [AuthListener.onError].
  @visibleForTesting
  void handleSignInError(Object error) {
    if (isAppleSignInCancel(error)) {
      authListener.onCanceled();
    } else {
      authListener.onError(error);
    }
  }

  @override
  void desktopSignIn(AuthAction action) {
    mobileSignIn(action);
  }

  @override
  ProviderArgs get desktopSignInArgs => throw UnimplementedError();

  @override
  fba.OAuthCredential fromDesktopAuthResult(AuthResult result) {
    throw UnimplementedError();
  }

  @override
  Future<void> logOutProvider() {
    return SynchronousFuture(null);
  }

  @override
  bool supportsPlatform(TargetPlatform platform) {
    return kIsWeb ||
        platform == TargetPlatform.android ||
        platform == TargetPlatform.iOS ||
        platform == TargetPlatform.macOS;
  }

  void _onLinked(fba.UserCredential userCredential) {
    final credential = userCredential.credential;

    // Nullable on every platform, and a force unwrap here would throw inside
    // .then, reaching onError as an Error and hanging the flow.
    if (credential == null) {
      authListener.onError(
        fba.FirebaseAuthException(
          code: 'missing-credential',
          message:
              'The Apple account was linked, but Firebase returned no '
              'credential for it.',
        ),
      );
      return;
    }

    authListener.onCredentialLinked(credential);
  }
}
