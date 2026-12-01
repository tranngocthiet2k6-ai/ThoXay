import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tho_xay_mobile/screens/contractor_home_screen.dart';
import 'package:tho_xay_mobile/screens/attendance_screen.dart';
import 'package:tho_xay_mobile/screens/notifications_screen.dart';
import 'package:tho_xay_mobile/screens/worker_lookup_screen.dart';
import 'package:tho_xay_mobile/screens/wallet_screen.dart';
import 'package:tho_xay_mobile/theme/app_theme.dart';

import 'contractor_home_test.dart' show ContractorApi;
import 'attendance_targeting_test.dart' show TargetedAttendanceApi;
import 'notifications_test.dart' show ApplicantInboxApi, FakePush;
import 'contractor_team_test.dart' show TeamApi;
import 'wallet_test.dart' show WalletApi;

void main() {
  for (final size in [const Size(360, 800), const Size(1366, 900)]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'project workspace keeps the task order and payment gate at $size $brightness',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final capture = Platform.environment['THOXAY_PROJECT_CAPTURE'] == '1';
          if (capture) {
            for (final family in ['PlusJakartaSans', 'Inter']) {
              final font = FontLoader(family)
                ..addFont(rootBundle.load('assets/fonts/$family.ttf'));
              await font.load();
            }
            final icons = FontLoader('MaterialIcons')
              ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
            await icons.load();
          }
          final api = ContractorApi()
            ..closed = true
            ..decision = 'ACCEPTED';
          final boundary = GlobalKey();
          Future<void> mount(String name, Widget page) async {
            await tester.pumpWidget(
              RepaintBoundary(
                key: boundary,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: AppTheme.forRole(
                    'ROLE_CONTRACTOR',
                    brightness: brightness,
                  ),
                  home: page,
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            if (capture) {
              await tester.runAsync(() async {
                final image =
                    await (boundary.currentContext!.findRenderObject()!
                            as RenderRepaintBoundary)
                        .toImage();
                final bytes = await image.toByteData(
                  format: ui.ImageByteFormat.png,
                );
                final file = File(
                  '../.local/app-improvements-20261201/visual/$name-${size.width.toInt()}-${brightness.name}.png',
                );
                await file.parent.create(recursive: true);
                await file.writeAsBytes(bytes!.buffer.asUint8List());
                image.dispose();
              });
            }
          }

          await mount('workspace', JobWorkspaceScreen(api: api, job: api.job));
          expect(find.text('Đang thi công'), findsOneWidget);
          expect(find.text('Đã dừng tuyển'), findsOneWidget);
          final payments = find.widgetWithText(ListTile, 'Thanh toán thu nhập');
          expect(tester.widget<ListTile>(payments).enabled, isFalse);
          expect(
            tester.getTopLeft(find.text('Duyệt thợ')).dy,
            lessThan(tester.getTopLeft(find.text('Chấm công & nghiệm thu')).dy),
          );
          expect(
            tester.getTopLeft(find.text('Chấm công & nghiệm thu')).dy,
            lessThan(tester.getTopLeft(find.text('Chốt đánh giá')).dy),
          );
          if (capture) {
            final attendance = TargetedAttendanceApi();
            await mount(
              'attendance',
              AttendanceScreen(api: attendance, job: attendance.currentJob),
            );
            expect(find.text('Chốt đánh giá'), findsNothing);
            final inbox = ApplicantInboxApi(), push = FakePush();
            await mount(
              'notifications',
              NotificationsScreen(api: inbox, push: push),
            );
            final lookup = TeamApi();
            await mount('worker-search', WorkerLookupScreen(api: lookup));
            final wallet = WalletApi();
            await mount('wallet', WalletScreen(api: wallet));
            await tester.pumpWidget(const SizedBox());
            attendance.dispose();
            inbox.dispose();
            await push.updates.close();
            lookup.dispose();
            wallet.dispose();
          }
          await tester.pumpWidget(const SizedBox());
          api.dispose();
        },
      );
    }
  }
}
