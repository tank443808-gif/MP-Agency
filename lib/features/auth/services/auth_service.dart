import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:mp_agency/features/auth/models/app_user.dart';

/// Firebase Authentication(계정) + Firestore `users` 컬렉션(프로필·역할)을 묶은 서비스
class AuthService {
  AuthService._();
  static final instance = AuthService._();

  final _auth = FirebaseAuth.instance;
  final _users = FirebaseFirestore.instance.collection('users');

  Stream<User?> authStateChanges() => _auth.authStateChanges();

  Future<AppUser?> fetchProfile(String uid) async {
    final doc = await _users.doc(uid).get();
    return doc.exists ? AppUser.fromDoc(doc) : null;
  }

  /// 회원가입: Auth 계정 생성 후 Firestore에 역할 정보 저장
  Future<AppUser> signUp({
    required String email,
    required String password,
    required String nickname,
    required UserRole role,
    String? storeName,
    String? businessNumber,
    Map<String, Object?> agreements = const {},
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    final uid = cred.user!.uid;
    final user = AppUser(
      uid: uid,
      email: email,
      nickname: nickname,
      role: role,
      storeName: role == UserRole.seller ? storeName : null,
    );
    try {
      await _users.doc(uid).set({
        ...user.toMap(),
        if (role == UserRole.seller && businessNumber != null)
          'businessNumber': businessNumber,
        // 약관 동의 기록 (어떤 판에, 언제 동의했는지)
        'agreements': {...agreements, 'agreedAt': FieldValue.serverTimestamp()},
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // 프로필 저장 실패 시 반쪽짜리 계정이 남지 않도록 정리
      await cred.user!.delete();
      rethrow;
    }
    return user;
  }

  /// 로그인: 선택한 역할과 DB에 저장된 역할이 다르면 로그아웃 후 예외
  Future<AppUser> signIn({
    required String email,
    required String password,
    required UserRole expectedRole,
  }) async {
    final cred = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    final profile = await fetchProfile(cred.user!.uid);
    if (profile == null) {
      await _auth.signOut();
      throw const AuthFailure('회원 정보가 없습니다. 다시 가입해 주세요.');
    }
    if (profile.isWithdrawn) {
      await _auth.signOut();
      throw const AuthFailure('탈퇴한 계정이에요. 새로 가입해 주세요.');
    }
    if (profile.role != expectedRole) {
      await _auth.signOut();
      throw AuthFailure(
        '${profile.role.label} 계정입니다. 상단에서 "${profile.role.label}"를 선택해 주세요.',
      );
    }
    return profile;
  }

  /// 닉네임 수정 (MY-001). updatedAt 함께 갱신.
  Future<void> updateNickname(String uid, String nickname) =>
      _users.doc(uid).update({
        'nickname': nickname,
        'updatedAt': FieldValue.serverTimestamp(),
      });

  /// 회원 탈퇴: 기록은 남기고 상태만 바꿈 (users.status, deleted_at) 후 로그아웃
  Future<void> withdraw(String uid) async {
    await _users.doc(uid).update({
      'status': 'WITHDRAWN',
      'deletedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await _auth.signOut();
  }

  // ───────── 간편 로그인 (Google · Apple) ─────────

  /// 간편 로그인 창을 띄워 로그인.
  /// 이미 가입한 사람이면 [SocialSignIn.profile]이 있고, 처음이면 null
  /// (이때는 로그인된 상태로 [completeSocialSignup]에서 추가 정보를 받아 가입 완료).
  /// 사용자가 창을 닫으면 null.
  Future<SocialSignIn?> signInWithSocial(SocialProvider provider) async {
    final AuthProvider p = switch (provider) {
      SocialProvider.google =>
        GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'}),
      SocialProvider.apple =>
        AppleAuthProvider()
          ..addScope('email')
          ..addScope('name'),
    };
    final UserCredential cred;
    try {
      cred = kIsWeb
          ? await _auth.signInWithPopup(p)
          : await _auth.signInWithProvider(p);
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'popup-closed-by-user':
        case 'cancelled-popup-request':
        case 'web-context-canceled':
          return null; // 사용자가 창을 닫음
        case 'popup-blocked':
          throw AuthFailure('로그인 창이 차단됐어요. 브라우저 주소창 오른쪽에서 팝업을 허용해 주세요.');
        case 'operation-not-allowed':
        case 'invalid-oauth-provider':
        case 'invalid-provider-id':
          throw AuthFailure('${provider.label} 로그인은 아직 준비 중이에요. 이메일로 가입해 주세요.');
        case 'account-exists-with-different-credential':
          throw const AuthFailure(
            '같은 이메일로 다른 방법(이메일 또는 다른 간편 로그인)으로 가입돼 있어요. 그 방법으로 로그인해 주세요.',
          );
        case 'unauthorized-domain':
          throw const AuthFailure(
            '이 주소에서는 간편 로그인을 쓸 수 없어요. (Firebase 승인 도메인 설정 필요)',
          );
      }
      rethrow;
    }
    final user = cred.user!;
    final profile = await fetchProfile(user.uid);
    if (profile != null && profile.isWithdrawn) {
      await _auth.signOut();
      throw const AuthFailure('탈퇴한 계정이에요. 다른 계정으로 가입해 주세요.');
    }
    return SocialSignIn(
      provider: provider,
      profile: profile,
      email: user.email ?? '',
      displayName: user.displayName,
    );
  }

  /// 간편 로그인으로 처음 온 사람의 가입 마무리 (회원 정보 저장)
  Future<AppUser> completeSocialSignup({
    required SocialProvider provider,
    required String nickname,
    required UserRole role,
    String? storeName,
    String? businessNumber,
    Map<String, Object?> agreements = const {},
  }) async {
    final fb = _auth.currentUser;
    if (fb == null) {
      throw const AuthFailure('로그인 시간이 지났어요. 다시 시도해 주세요.');
    }
    final user = AppUser(
      uid: fb.uid,
      email: fb.email ?? '',
      nickname: nickname,
      role: role,
      storeName: role == UserRole.seller ? storeName : null,
    );
    await _users.doc(fb.uid).set({
      ...user.toMap(),
      'signInProvider': provider.name,
      if (role == UserRole.seller && businessNumber != null)
        'businessNumber': businessNumber,
      'agreements': {...agreements, 'agreedAt': FieldValue.serverTimestamp()},
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return user;
  }

  /// 비밀번호 재설정 메일 보내기 (메일은 한국어로)
  ///
  /// 보안상 가입하지 않은 이메일이어도 오류를 내지 않음
  /// (다른 사람이 가입 여부를 알아내지 못하게).
  Future<void> sendPasswordReset(String email) async {
    await _auth.setLanguageCode('ko');
    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  /// 이메일·비밀번호로 가입한 계정인지 (구글·애플 간편 로그인은 비밀번호가 없음)
  bool get usesPassword =>
      _auth.currentUser?.providerData.any((p) => p.providerId == 'password') ??
      false;

  /// 간편 로그인 이름 (예: Google). 이메일 계정이면 null.
  String? get socialProviderName {
    for (final p in _auth.currentUser?.providerData ?? const <UserInfo>[]) {
      if (p.providerId == 'google.com') return 'Google';
      if (p.providerId == 'apple.com') return 'Apple';
    }
    return null;
  }

  /// 비밀번호 바꾸기: 현재 비밀번호로 본인 확인 후 새 비밀번호로 변경
  Future<void> changePassword({
    required String current,
    required String next,
  }) async {
    final user = _auth.currentUser;
    final email = user?.email;
    if (user == null || email == null) {
      throw const AuthFailure('로그인 정보가 없어요. 다시 로그인해 주세요.');
    }
    if (!usesPassword) {
      throw AuthFailure(
        '${socialProviderName ?? '간편 로그인'} 계정은 비밀번호가 없어요. '
        '${socialProviderName ?? '해당 서비스'}에서 관리해 주세요.',
      );
    }
    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: email, password: current),
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        throw const AuthFailure('현재 비밀번호가 맞지 않아요.');
      }
      rethrow;
    }
    await user.updatePassword(next);
  }

  Future<void> signOut() => _auth.signOut();
}

/// 간편 로그인 종류
enum SocialProvider {
  google('Google'),
  apple('Apple');

  const SocialProvider(this.label);
  final String label;
}

/// 간편 로그인 결과: [profile]이 null이면 처음 온 사람(추가 정보 필요)
class SocialSignIn {
  const SocialSignIn({
    required this.provider,
    required this.profile,
    required this.email,
    this.displayName,
  });

  final SocialProvider provider;
  final AppUser? profile;
  final String email;
  final String? displayName;

  bool get isNewUser => profile == null;
}

class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Firebase 오류 코드를 한국어 메시지로 변환
String authErrorMessage(Object e) {
  if (e is AuthFailure) return e.message;
  if (e is FirebaseAuthException) {
    switch (e.code) {
      case 'invalid-email':
        return '이메일 형식이 올바르지 않습니다.';
      case 'user-disabled':
        return '사용이 중지된 계정입니다.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return '이메일 또는 비밀번호가 올바르지 않습니다.';
      case 'email-already-in-use':
        return '이미 가입된 이메일입니다.';
      case 'weak-password':
        return '비밀번호는 6자 이상이어야 합니다.';
      case 'requires-recent-login':
        return '보안을 위해 다시 로그인한 뒤 바꿔 주세요.';
      case 'missing-email':
        return '이메일을 입력해 주세요.';
      case 'too-many-requests':
        return '시도가 너무 많습니다. 잠시 후 다시 시도해 주세요.';
      case 'network-request-failed':
        return '네트워크 연결을 확인해 주세요.';
      case 'operation-not-allowed':
        return 'Firebase 콘솔에서 이메일/비밀번호 로그인을 활성화해 주세요.';
      case 'configuration-not-found':
        return 'Firebase Authentication이 아직 시작되지 않았습니다. 콘솔에서 Authentication → 시작하기를 눌러 주세요.';
    }
    if ((e.message ?? '').contains('CONFIGURATION_NOT_FOUND')) {
      return 'Firebase Authentication이 아직 시작되지 않았습니다. 콘솔에서 Authentication → 시작하기를 눌러 주세요.';
    }
    return e.message ?? '인증 오류가 발생했습니다. (${e.code})';
  }
  if (e is FirebaseException && e.code == 'permission-denied') {
    return 'DB 접근 권한이 없습니다. Firestore 보안 규칙을 확인해 주세요.';
  }
  return '오류가 발생했습니다: $e';
}
