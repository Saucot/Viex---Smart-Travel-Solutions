import 'dart:async';
import 'dart:convert';

import 'package:viex/models/user_profile.dart';
import 'package:viex/services/google_identity_provider.dart';
import 'package:viex/services/supabase_auth_service.dart';

const testAuthId = '11111111-1111-4111-8111-111111111111';
const testProfileId = '22222222-2222-4222-8222-222222222222';
const otherAuthId = '33333333-3333-4333-8333-333333333333';
const testAuthUser = AuthUser(id: testAuthId, email: 'test@example.invalid');

Map<String, dynamic> profileFixture({String authId = testAuthId}) => {
  'id': testProfileId,
  'auth_id': authId,
  'nombre': 'Usuario de prueba',
  'email': 'test@example.invalid',
};

/// JWT sin firma válida, solo para el parser del SDK sobre HTTP simulado.
String unsignedTestJwt({String role = 'authenticated', int? expiresAt}) {
  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${part({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${part({'sub': testAuthId, 'role': role, 'exp': expiresAt ?? DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600})}.'
      'invalid-test-signature';
}

Map<String, dynamic> authResponseFixture({String? token}) => {
  'access_token': token ?? unsignedTestJwt(),
  'refresh_token': 'not-a-real-refresh-token',
  'expires_in': 3600,
  'token_type': 'bearer',
  'user': {
    'id': testAuthId,
    'aud': 'authenticated',
    'role': 'authenticated',
    'email': 'test@example.invalid',
    'created_at': '2026-10-23T00:00:00Z',
    'app_metadata': <String, dynamic>{},
    'user_metadata': <String, dynamic>{},
  },
};

class FakeAuthService implements AuthService {
  final events = StreamController<AuthUser?>.broadcast(sync: true);
  AuthUser? user;
  int loginCalls = 0;
  int googleLoginCalls = 0;
  int registrationCalls = 0;
  int logoutCalls = 0;
  int refreshCalls = 0;
  int restorationCalls = 0;
  final profileRequests = <String>[];
  Future<AuthUser> Function()? login;
  Future<AuthUser?> Function()? googleLogin;
  Future<AuthUser?> Function()? register;
  Future<AuthUser?> Function()? restore;
  Future<UserProfile?> Function(String)? fetchProfile;
  Future<String?> Function()? token;
  Future<String?> Function()? refresh;
  Future<void> Function()? logout;

  @override
  AuthUser? get currentUser => user;
  @override
  Stream<AuthUser?> get userChanges => events.stream;

  @override
  Future<AuthUser?> restoreSession() async {
    restorationCalls++;
    final handler = restore;
    return handler == null ? user : handler();
  }

  void emit(AuthUser? next) {
    user = next;
    events.add(next);
  }

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    loginCalls++;
    final result = await (login?.call() ?? Future.value(testAuthUser));
    emit(result);
    return result;
  }

  @override
  Future<AuthUser?> signInWithGoogle() async {
    googleLoginCalls++;
    final result = await (googleLogin?.call() ?? Future.value(testAuthUser));
    if (result != null) emit(result);
    return result;
  }

  @override
  Future<UserProfile?> getOwnProfile(String authUserId) async {
    profileRequests.add(authUserId);
    return fetchProfile != null
        ? fetchProfile!(authUserId)
        : UserProfile.fromJson(profileFixture(authId: authUserId));
  }

  @override
  Future<AuthUser?> signUp({
    required String email,
    required String password,
    required String name,
    required String lastNames,
  }) async {
    registrationCalls++;
    final result = await register?.call();
    if (result != null) emit(result);
    return result;
  }

  @override
  Future<String?> validAccessToken({bool forceRefresh = false}) async {
    if (forceRefresh) {
      refreshCalls++;
      if (refresh != null) return refresh!();
    }
    return token != null
        ? token!()
        : (user == null ? null : 'test-only-access-token');
  }

  @override
  Future<void> signOut() async {
    logoutCalls++;
    emit(null);
    await logout?.call();
  }

  Future<void> close() => events.close();
}

class FakeGoogleIdentityProvider implements GoogleIdentityProvider {
  int credentialCalls = 0;
  int signOutCalls = 0;
  Future<GoogleIdCredentials?> Function()? request;
  Future<void> Function()? onSignOut;

  static const defaultCredentials = GoogleIdCredentials(
    idToken: 'test-only-google-id-token',
    accessToken: 'test-only-google-access-token',
    nonce: 'test-only-google-raw-nonce',
  );

  @override
  Future<GoogleIdCredentials?> requestCredentials() async {
    credentialCalls++;
    if (request != null) return request!();
    return defaultCredentials;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    await onSignOut?.call();
  }
}
