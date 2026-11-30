import 'package:tho_xay_mobile/services/api_service.dart';
import 'package:tho_xay_mobile/services/firebase_email_auth.dart';

mixin FakeEmailVerification on ApiService {
  bool emailReady = true;
  @override
  Future<void> startEmailVerification(String email, String password) async {}
  @override
  Future<void> resendVerificationEmail() async {}
  @override
  Future<void> confirmEmailVerification() async {
    if (!emailReady) throw const ApiException('Email chưa được xác minh');
  }

  @override
  Future<void> cancelEmailVerification() async {}
}

class TestEmailAuth extends EmailAuthClient {
  @override
  Future<void> start(String email, String password) async {}
  @override
  Future<void> resend() async {}
  @override
  Future<String> confirm() async => 'qa-email-token';
  @override
  Future<String> login(String email, String password) async => 'qa-email-token';
  @override
  Future<void> resetPassword(String email) async {}
  @override
  Future<void> cancel() async {}
}
