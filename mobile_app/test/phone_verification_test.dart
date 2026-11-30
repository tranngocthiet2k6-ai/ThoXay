import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tho_xay_mobile/services/api_service.dart';
import 'package:tho_xay_mobile/services/firebase_phone_auth.dart';
import 'package:tho_xay_mobile/widgets/phone_verification_dialog.dart';
import 'package:tho_xay_mobile/widgets/phone_verification_notice.dart';
import 'package:tho_xay_mobile/models/models.dart';

import 'support/fake_phone_verification.dart';

class OtpApi extends ApiService with FakePhoneVerification {
  String? resetPhone, resetValue;
  @override
  Future<void> resetPassword(String phone, String password) async {
    resetPhone = phone;
    resetValue = password;
  }
}

class UnverifiedApi extends OtpApi {
  @override
  AuthSession get session => AuthSession(
    token: 'qa',
    userId: 1,
    fullName: 'QA',
    phoneNumber: '0901234567',
    role: 'ROLE_WORKER',
    expiresAt: DateTime(2030),
  );
}

class TestPhoneAuth extends PhoneAuthClient {
  int starts = 0;
  @override
  Future<void> start(String phone) async {
    starts++;
  }

  @override
  Future<String> confirm(String code) async => 'qa-firebase-id-token';
  @override
  Future<void> cancel() async {}
}

void main() {
  testWidgets(
    'missing OTP backend clearly says no SMS was sent and never calls Firebase',
    (tester) async {
      final firebase = TestPhoneAuth();
      final api = ApiService(
        phoneAuth: firebase,
        client: MockClient((_) async => http.Response('{"status":404}', 404)),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PhoneVerificationDialog(
            api: api,
            phone: '0901234567',
            purpose: 'REGISTER',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('chưa hỗ trợ xác minh số điện thoại'),
        findsOneWidget,
      );
      expect(find.text('Chưa gửi được mã OTP.'), findsOneWidget);
      expect(find.text('Đang yêu cầu mã xác minh qua SMS.'), findsNothing);
      expect(firebase.starts, 0);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Xác minh'))
            .onPressed,
        isNull,
      );
      await tester.pumpWidget(const SizedBox());
      api.dispose();
    },
  );
  testWidgets('password recovery submits only after successful OTP', (
    tester,
  ) async {
    final api = OtpApi();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPasswordRecovery(context, api),
              child: const Text('Recover'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Recover'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Số điện thoại'),
      '0901234567',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Mật khẩu mới'),
      'Password123',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nhập lại mật khẩu mới'),
      'Password123',
    );
    await tester.tap(find.text('Nhận OTP & đặt lại mật khẩu'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.resetValue, isNull);
    await tester.enterText(find.widgetWithText(TextField, 'Mã OTP'), '123456');
    await tester.tap(find.text('Xác minh'));
    await tester.pumpAndSettle();
    expect(api.resetPhone, '0901234567');
    expect(api.resetValue, 'Password123');
    expect(find.byType(PasswordRecoveryDialog), findsNothing);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
  testWidgets('legacy account notice fits a small screen with enlarged text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = UnverifiedApi();
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
          child: Scaffold(
            body: PhoneVerificationNotice(
              api: api,
              child: const Center(child: Text('Nội dung')),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Xác minh OTP'), findsOneWidget);
    expect(find.text('Nội dung'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
  testWidgets('wrong OTP keeps dialog open and a valid retry succeeds', (
    tester,
  ) async {
    final api = OtpApi();
    bool? verified;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              verified = await verifyPhoneNumber(
                context,
                api,
                '0901234567',
                'REGISTER',
              );
            },
            child: const Text('Start'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(api.otpStarts, 1);
    expect(verified, isNull);
    await tester.enterText(find.widgetWithText(TextField, 'Mã OTP'), '000000');
    await tester.tap(find.text('Xác minh'));
    await tester.pumpAndSettle();
    expect(find.text('Mã OTP không đúng'), findsOneWidget);
    expect(verified, isNull);
    await tester.enterText(find.widgetWithText(TextField, 'Mã OTP'), '123456');
    await tester.tap(find.text('Xác minh'));
    await tester.pumpAndSettle();
    expect(verified, isTrue);
    expect(api.otpChecks, 2);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
  testWidgets('unconfigured SMS never enables verification or claims success', (
    tester,
  ) async {
    final api = OtpApi()..smsUnavailable = true;
    await tester.pumpWidget(
      MaterialApp(
        home: PhoneVerificationDialog(
          api: api,
          phone: '0901234567',
          purpose: 'REGISTER',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('SMS chưa được cấu hình'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Xác minh'))
          .onPressed,
      isNull,
    );
    expect(api.otpChecks, 0);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
  test('registration sends only a verified proof and persists phone verification status', () async {
    SharedPreferences.setMockInitialValues({});
    final paths = <String>[];
    Map<String, dynamic>? registration;
    final api = ApiService(
      phoneAuth: TestPhoneAuth(),
      baseUrl: 'http://localhost:8080',
      client: MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path.endsWith('/check')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['firebaseIdToken'], 'qa-firebase-id-token');
          expect(body.containsKey('code'), isFalse);
        }
        if (request.url.path == '/api/auth/register') {
          registration = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'token': 'qa',
              'userId': 1,
              'fullName': 'QA',
              'phoneNumber': '0901234567',
              'role': 'ROLE_WORKER',
              'expiresIn': 3600,
              'phoneVerified': true,
            }),
            201,
          );
        }
        return http.Response(
          jsonEncode({
            'verificationId': '00000000-0000-0000-0000-000000000001',
            'resendAfterSeconds': 60,
          }),
          200,
        );
      }),
    );
    await api.startPhoneVerification('0901234567', 'REGISTER');
    await api.checkPhoneVerification(
      '00000000-0000-0000-0000-000000000001',
      '123456',
      '0901234567',
      'REGISTER',
    );
    await api.register(
      fullName: 'QA',
      phoneNumber: '0901234567',
      password: 'Password123',
      role: 'ROLE_WORKER',
    );
    expect(
      registration!['verificationId'],
      '00000000-0000-0000-0000-000000000001',
    );
    expect(api.session!.phoneVerified, isTrue);
    final restored = ApiService();
    await restored.restoreSession();
    expect(restored.session!.phoneVerified, isTrue);
    expect(paths, [
      '/api/auth/phone-verifications',
      '/api/auth/phone-verifications/check',
      '/api/auth/register',
    ]);
    api.dispose();
    restored.dispose();
  });
}
