import 'package:tho_xay_mobile/services/api_service.dart';

mixin FakePhoneVerification on ApiService {
  bool smsUnavailable = false;
  int otpStarts = 0, otpChecks = 0;
  @override
  Future<Map<String, dynamic>> startPhoneVerification(
    String phone,
    String purpose,
  ) async {
    otpStarts++;
    if (smsUnavailable) throw const ApiException('SMS chưa được cấu hình', 503);
    return {
      'verificationId': '00000000-0000-0000-0000-000000000001',
      'resendAfterSeconds': 60,
    };
  }

  @override
  Future<void> checkPhoneVerification(
    String id,
    String code,
    String phone,
    String purpose,
  ) async {
    otpChecks++;
    if (code != '123456') throw const ApiException('Mã OTP không đúng', 400);
  }
}
