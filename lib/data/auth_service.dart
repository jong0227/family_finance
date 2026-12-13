import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../app/firebase_ids.dart';

/// 구글 로그인 (ARCHITECTURE 6.1). Ninedogs 는 익명 로그인이라 같은 사람이라도 uid 가 다르다.
class AuthService {
  AuthService({FirebaseAuth? auth}) : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;
  bool _initialized = false;

  Stream<User?> get changes => _auth.authStateChanges();
  User? get user => _auth.currentUser;

  Future<void> _init() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(serverClientId: kGoogleServerClientId);
    _initialized = true;
  }

  /// 구글 계정 선택 → Firebase 로그인. 사용자가 취소하면 예외(GoogleSignInException).
  Future<User?> signIn() async {
    await _init();
    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    final credential = GoogleAuthProvider.credential(idToken: idToken);
    final result = await _auth.signInWithCredential(credential);
    return result.user;
  }

  Future<void> signOut() async {
    await _init();
    await GoogleSignIn.instance.signOut();
    await _auth.signOut();
  }
}
