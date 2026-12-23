// Copyright 2022, the Chromium project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:firebase_auth/firebase_auth.dart' as fba;
import 'package:firebase_ui_oauth/firebase_ui_oauth.dart';
import 'package:firebase_ui_oauth_apple/src/provider.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records what the provider tells the sign-in flow.
class _Listener implements OAuthListener {
  int cancels = 0;
  final errors = <Object>[];

  @override
  void onCanceled() => cancels++;

  @override
  void onError(Object error) => errors.add(error);

  @override
  void onBeforeSignIn() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A signed-in user whose Apple link fails with [failure].
class _User implements fba.User {
  _User(this.failure, {required this.isAnonymous});

  final Object failure;

  @override
  final bool isAnonymous;

  @override
  Future<fba.UserCredential> linkWithProvider(fba.AuthProvider provider) =>
      Future.error(failure);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Firebase sign-in whose Apple sign-in fails with [failure].
class _Auth implements fba.FirebaseAuth {
  _Auth(this.failure, {this.currentUser});

  final Object failure;

  @override
  final fba.User? currentUser;

  @override
  Future<fba.UserCredential> signInWithProvider(fba.AuthProvider provider) =>
      Future.error(failure);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

fba.FirebaseAuthException _error(String code, [String? message]) =>
    fba.FirebaseAuthException(code: code, message: message);

void main() {
  late AppleProvider provider;
  late _Listener listener;

  setUp(() {
    listener = _Listener();
    provider = AppleProvider()..authListener = listener;
  });

  final cancels = <String, fba.FirebaseAuthException>{
    'code canceled': _error('canceled'),
    'code web-context-canceled (Android web flow)': _error(
      'web-context-canceled',
    ),
    'unknown with Code=1001': _error(
      'unknown',
      'The operation couldn’t be completed. (Error Domain=com.apple.'
          'AuthenticationServices.AuthorizationError Code=1001 "(null)")',
    ),
    'unknown with the older Code: 1001': _error('unknown', 'Code: 1001'),
    'unknown with the NSError text error 1001': _error(
      'unknown',
      'com.apple.AuthenticationServices.AuthorizationError error 1001.',
    ),
  };

  group('a closed Apple sheet is a cancel, not an error', () {
    for (final MapEntry(key: name, value: error) in cancels.entries) {
      test(name, () {
        expect(isAppleSignInCancel(error), isTrue);
        provider.handleSignInError(error);
        expect(listener.cancels, 1);
        expect(listener.errors, isEmpty);
      });
    }
  });

  group('a real error still shows', () {
    final errors = <String, Object>{
      'Apple 1000 (no Apple ID session)': _error(
        'unknown',
        'Error Domain=com.apple.AuthenticationServices.AuthorizationError '
            'Code=1000 "(null)"',
      ),
      'the iPhone time-out -1001': _error(
        'network-request-failed',
        'Error Domain=NSURLErrorDomain Code=-1001',
      ),
      'a Firebase error': _error('user-disabled', 'The account is disabled.'),
      'not a Firebase error': StateError('broken'),
    };
    for (final MapEntry(key: name, value: error) in errors.entries) {
      test(name, () {
        expect(isAppleSignInCancel(error), isFalse);
        provider.handleSignInError(error);
        expect(listener.cancels, 0);
        expect(listener.errors, [error]);
      });
    }
  });

  group('the sign-in and link paths both use it', () {
    final cancel = cancels['unknown with Code=1001']!;
    final real = _error('unknown', 'AuthorizationError Code=1000');

    Future<void> run(AuthAction action, Object failure) async {
      provider.auth = action == AuthAction.link
          ? _Auth(failure, currentUser: _User(failure, isAnonymous: false))
          : _Auth(failure);
      provider.mobileSignIn(action);
      await Future<void>.delayed(Duration.zero);
    }

    test('sign-in: a closed sheet is a cancel', () async {
      await run(AuthAction.signIn, cancel);
      expect(listener.cancels, 1);
      expect(listener.errors, isEmpty);
    });

    test('sign-in: Apple 1000 still shows', () async {
      await run(AuthAction.signIn, real);
      expect(listener.cancels, 0);
      expect(listener.errors, [real]);
    });

    test('link: a closed sheet is a cancel', () async {
      await run(AuthAction.link, cancel);
      expect(listener.cancels, 1);
      expect(listener.errors, isEmpty);
    });

    test('link: Apple 1000 still shows', () async {
      await run(AuthAction.link, real);
      expect(listener.cancels, 0);
      expect(listener.errors, [real]);
    });

    test('a guest upgrading to Apple: a closed sheet is a cancel', () async {
      provider.auth = _Auth(
        cancel,
        currentUser: _User(cancel, isAnonymous: true),
      );
      provider.mobileSignIn(AuthAction.signIn);
      await Future<void>.delayed(Duration.zero);
      expect(listener.cancels, 1);
      expect(listener.errors, isEmpty);
    });
  });
}
