import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tho_xay_mobile/services/api_service.dart';
import 'package:tho_xay_mobile/services/firebase_email_auth.dart';
import 'package:tho_xay_mobile/widgets/email_verification_dialog.dart';
import 'package:tho_xay_mobile/screens/auth_screen.dart';
import 'package:tho_xay_mobile/theme/app_theme.dart';

import 'support/fake_email_verification.dart';

class EmailApi extends ApiService with FakeEmailVerification {
  bool failSend = false;
  bool emailWasVerifiedBefore = false;
  int confirmationChecks = 0;
  @override
  Future<void> confirmEmailVerification() async {
    confirmationChecks++;
    await super.confirmEmailVerification();
  }

  @override
  Future<EmailVerificationStatus> startEmailVerification(
    String email,
    String password,
  ) async {
    if (failSend) throw const ApiException('Không kết nối được dịch vụ email');
    return emailWasVerifiedBefore
        ? EmailVerificationStatus.alreadyVerified
        : EmailVerificationStatus.sent;
  }

  @override
  Future<EmailVerificationStatus> resendVerificationEmail() async => emailReady
      ? EmailVerificationStatus.alreadyVerified
      : EmailVerificationStatus.sent;
}

void main() {
  testWidgets('already verified email explains why no new email is sent', (
    tester,
  ) async {
    final api = EmailApi()..emailWasVerifiedBefore = true;
    await tester.pumpWidget(
      MaterialApp(
        home: EmailVerificationDialog(
          api: api,
          email: 'qa@example.invalid',
          password: 'Password123',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Email này đã được xác minh'), findsOneWidget);
    expect(find.text('Gửi lại email'), findsNothing);
    expect(find.textContaining('Gửi lại sau'), findsNothing);
    expect(find.text('Tiếp tục đăng ký'), findsOneWidget);
    api.emailReady = false;
    await tester.tap(find.text('Tiếp tục đăng ký'));
    await tester.pumpAndSettle();
    expect(api.confirmationChecks, 1);
    expect(find.text('Email chưa được xác minh'), findsOneWidget);
    expect(find.byType(EmailVerificationDialog), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
  testWidgets(
    'email verification never offers OTP or approves an unverified email',
    (tester) async {
      final api = EmailApi()..emailReady = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => verifyEmail(
                context,
                api,
                'qa@example.invalid',
                'Password123',
              ),
              child: const Text('Đăng ký'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Đăng ký'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('Không cần nhập mã OTP'), findsOneWidget);
      await tester.tap(find.text('Tôi đã xác minh'));
      await tester.pumpAndSettle();
      expect(find.text('Email chưa được xác minh'), findsOneWidget);
      expect(find.byType(EmailVerificationDialog), findsOneWidget);
      api.emailReady = true;
      await tester.tap(find.text('Tôi đã xác minh'));
      await tester.pumpAndSettle();
      expect(find.byType(EmailVerificationDialog), findsNothing);
      await tester.pumpWidget(const SizedBox());
      api.dispose();
    },
  );
  testWidgets(
    'resend detects that the email link was already used and stops the countdown',
    (tester) async {
      final api = EmailApi();
      await tester.pumpWidget(
        MaterialApp(
          home: EmailVerificationDialog(
            api: api,
            email: 'qa@example.invalid',
            password: 'Password123',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 60));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gửi lại email'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Email này đã được xác minh'), findsOneWidget);
      expect(find.textContaining('Gửi lại sau'), findsNothing);
      expect(find.text('Gửi lại email'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      api.dispose();
    },
  );
  testWidgets(
    'failed send does not claim that an email was sent and blocks confirmation',
    (tester) async {
      final api = EmailApi()..failSend = true;
      await tester.pumpWidget(
        MaterialApp(
          home: EmailVerificationDialog(
            api: api,
            email: 'qa@example.invalid',
            password: 'Password123',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Chưa gửi được email xác minh.'), findsOneWidget);
      expect(find.text('Đang gửi email xác minh…'), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Tôi đã xác minh'),
            )
            .onPressed,
        isNull,
      );
      await tester.pumpWidget(const SizedBox());
      api.dispose();
    },
  );
  if (Platform.environment['THOXAY_EMAIL_CAPTURE'] == '1') {
    for (final size in [const Size(360, 800), const Size(1366, 900)]) {
      for (final brightness in Brightness.values) {
        testWidgets('email surfaces ${size.width} $brightness', (tester) async {
          for (final family in ['Inter', 'PlusJakartaSans']) {
            final loader = FontLoader(family)
              ..addFont(rootBundle.load('assets/fonts/$family.ttf'));
            await loader.load();
          }
          final icons = FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
          await icons.load();
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final api = EmailApi(), key = GlobalKey();
          Future<void> capture(
            String name,
            Widget home, {
            bool legacy = false,
          }) async {
            await tester.pumpWidget(
              RepaintBoundary(
                key: key,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: AppTheme.forRole(null, brightness: brightness),
                  home: home,
                ),
              ),
            );
            await tester.pumpAndSettle();
            await tester.runAsync(
              () => precacheImage(
                const AssetImage('assets/branding/app_icon.png'),
                key.currentContext!,
              ),
            );
            await tester.pumpAndSettle();
            if (legacy) {
              final field = find.widgetWithText(
                TextFormField,
                'Email hoặc số điện thoại',
              );
              await tester.enterText(field, '0900000003');
              await tester.pumpAndSettle();
            }
            expect(tester.takeException(), isNull);
            final boundary =
                key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            await tester.runAsync(() async {
              final image = await boundary.toImage();
              final data = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final file = File(
                '../.local/firebase-android-setup/visual/$name-${size.width.toInt()}-${brightness.name}.png',
              );
              await file.parent.create(recursive: true);
              await file.writeAsBytes(data!.buffer.asUint8List());
              image.dispose();
            });
            await tester.pumpWidget(const SizedBox());
          }

          await capture('login', AuthScreen(api: api));
          await capture('phone-login', AuthScreen(api: api), legacy: true);
          await capture('register', AuthScreen(api: api, initialTab: 1));
          await capture(
            'verify',
            EmailVerificationDialog(
              api: api,
              email: 'worker@example.invalid',
              password: 'Password123',
            ),
          );
          api.emailWasVerifiedBefore = true;
          await capture(
            'verified',
            EmailVerificationDialog(
              api: api,
              email: 'worker@example.invalid',
              password: 'Password123',
            ),
          );
          await tester.pumpWidget(const SizedBox());
          api.dispose();
        });
      }
    }
  }
}
