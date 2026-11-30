import 'package:firebase_auth/firebase_auth.dart';

import 'api_service.dart';
import 'firebase_auth_client.dart';

enum EmailVerificationStatus { sent, alreadyVerified }

abstract class EmailAuthClient {
  Future<EmailVerificationStatus> start(String email, String password);
  Future<EmailVerificationStatus> resend();
  Future<String> confirm();
  Future<String> login(String email, String password);
  Future<void> resetPassword(String email);
  Future<void> cancel();
}

class FirebaseEmailAuthClient extends EmailAuthClient {
  FirebaseAuth? _auth;
  Future<FirebaseAuth> _client() async =>
      _auth ??= await configuredFirebaseAuth();
  Future<T> _run<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseAuthException catch (e) {
      throw ApiException(switch (e.code) {
        'too-many-requests' =>
          'Bạn yêu cầu quá nhiều lần. Vui lòng chờ rồi thử lại.',
        'invalid-email' => 'Địa chỉ email không hợp lệ.',
        'weak-password' =>
          'Mật khẩu chưa đủ mạnh. Hãy chọn ít nhất 8 ký tự, có chữ và số.',
        'operation-not-allowed' =>
          'Dịch vụ đăng nhập email chưa sẵn sàng. Vui lòng liên hệ hỗ trợ.',
        'network-request-failed' =>
          'Không kết nối được dịch vụ email. Kiểm tra mạng rồi thử lại.',
        _ => 'Không xác thực được tài khoản. Hãy kiểm tra email và mật khẩu.',
      });
    }
  }

  @override
  Future<EmailVerificationStatus> start(String email, String password) => _run(
    () async {
      final auth = await _client();
      await auth.signOut();
      try {
        await auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
      } on FirebaseAuthException catch (e) {
        if (e.code != 'email-already-in-use') rethrow;
        await auth.signInWithEmailAndPassword(email: email, password: password);
      }
      if (!auth.currentUser!.emailVerified) {
        await auth.currentUser!.sendEmailVerification();
        return EmailVerificationStatus.sent;
      }
      return EmailVerificationStatus.alreadyVerified;
    },
  );
  @override
  Future<EmailVerificationStatus> resend() => _run(() async {
    final user = (await _client()).currentUser;
    if (user == null) {
      throw const ApiException('Hãy đóng cửa sổ này rồi đăng ký lại.');
    }
    await user.reload();
    final refreshed = (await _client()).currentUser;
    if (refreshed == null) {
      throw const ApiException('Phiên đăng nhập đã hết hạn. Hãy đăng ký lại.');
    }
    if (!refreshed.emailVerified) {
      await refreshed.sendEmailVerification();
      return EmailVerificationStatus.sent;
    }
    return EmailVerificationStatus.alreadyVerified;
  });
  @override
  Future<String> confirm() => _run(() async {
    final auth = await _client();
    await auth.currentUser?.reload();
    final user = auth.currentUser;
    if (user == null || !user.emailVerified) {
      throw const ApiException(
        'Email chưa được xác minh. Hãy mở thư và bấm liên kết, rồi quay lại đây.',
      );
    }
    final token = await user.getIdToken(true);
    if (token == null) {
      throw const ApiException('Phiên xác minh đã hết hạn. Hãy đăng ký lại.');
    }
    return token;
  });
  @override
  Future<String> login(String email, String password) => _run(() async {
    final auth = await _client();
    await auth.signInWithEmailAndPassword(email: email, password: password);
    return confirm();
  });
  @override
  Future<void> resetPassword(String email) => _run(() async {
    try {
      await (await _client()).sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      if (e.code != 'user-not-found') rethrow;
    }
  });
  @override
  Future<void> cancel() async {
    if (_auth != null) await _auth!.signOut();
  }
}
