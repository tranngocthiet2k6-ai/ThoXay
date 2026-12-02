import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tho_xay_mobile/models/models.dart';
import 'package:tho_xay_mobile/models/wallet.dart';
import 'package:tho_xay_mobile/models/reputation.dart';
import 'package:tho_xay_mobile/models/weather.dart';
import 'package:tho_xay_mobile/services/api_service.dart';
import 'package:tho_xay_mobile/screens/leaderboard_screen.dart';
import 'package:tho_xay_mobile/screens/worker_home_screen.dart';
import 'package:tho_xay_mobile/screens/contractor_home_screen.dart';
import 'package:tho_xay_mobile/services/location_service.dart';
import 'package:tho_xay_mobile/widgets/figma_job_map.dart';
import 'package:tho_xay_mobile/theme/app_theme.dart';
import 'package:tho_xay_mobile/widgets/hero_greeting.dart';
import 'package:tho_xay_mobile/widgets/weather_card.dart';
import 'package:tho_xay_mobile/widgets/tier_badge.dart';

class SummaryApi extends ApiService {
  bool contractor = false, failWallet = false;
  String? fullName;
  int weatherCode = 3;
  Completer<WalletBalance>? pending;
  @override
  AuthSession? get session => AuthSession(
    token: 'qa',
    userId: contractor ? 2 : 3,
    fullName: fullName ?? (contractor ? 'Trần Văn Anh Vũ' : 'Trần Ngọc Thiết'),
    phoneNumber: contractor ? '0900000002' : '0900000003',
    role: contractor ? 'ROLE_CONTRACTOR' : 'ROLE_WORKER',
    expiresAt: DateTime(2040),
    emailVerified: true,
  );
  @override
  Future<UserProfile> profile() async => UserProfile(
    id: session!.userId,
    fullName: session!.fullName,
    phoneNumber: session!.phoneNumber,
    role: session!.role,
    verified: false,
    rating: 5,
    reputationScore: 88,
    workerTier: contractor ? null : 'BRONZE',
  );
  WalletBalance get balance => WalletBalance.fromJson({
    'mainBalance': contractor ? 5000000 : 2000000,
    'escrowBalance': 0,
    'heldBalance': 0,
    'minimumEscrow': 200000,
    'lowEscrow': true,
  });
  @override
  Future<WalletBalance> wallet() async {
    if (failWallet) throw const ApiException('Không tải được ví');
    return pending?.future ?? balance;
  }

  @override
  Future<List<WorkerRank>> leaderboard() async => [];
  Job get job => const Job(
    id: 1,
    contractorId: 2,
    contractorName: 'Trần Văn Anh Vũ',
    contractorPhone: null,
    title: 'Công trình gần nhà',
    description: 'Xây tường và hoàn thiện',
    jobType: 'Thợ chính',
    salaryPerDay: 350000,
    address: 'Huế',
    latitude: 16.46,
    longitude: 107.59,
    requiredWorkers: 1,
    status: 'OPEN',
  );
  @override
  Future<List<Job>> contractorJobs() async => [job];
  @override
  Future<List<Job>> nearby(
    double lat,
    double lng,
    double radius, {
    String? jobType,
    String sort = 'DISTANCE',
  }) async => [job];
  @override
  Future<List<JobApplication>> workerApplications() async => [];
  @override
  Future<bool> availability() async => true;
  @override
  Future<AreaWeather> weather(double lat, double lng) async => AreaWeather(
    available: true,
    stale: false,
    temperature: 28,
    code: weatherCode,
  );
  void switchAccount() {
    contractor = true;
    pending = null;
    notifyListeners();
  }
}

class SummaryLocation extends LocationService {
  @override
  Future<GeoPoint> currentPosition() async => const GeoPoint(16.46, 107.59);
}

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'small summary supports large text and rainy weather dark=$dark',
      (tester) async {
        tester.view.physicalSize = const Size(320, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final api = SummaryApi()
          ..fullName = 'Nguyễn Trần Hoàng Ngọc Thiết'
          ..weatherCode = 51;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.forRole(
              'ROLE_WORKER',
              brightness: dark ? Brightness.dark : Brightness.light,
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(1.6)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: HeroGreeting(
                  api: api,
                  title: '',
                  subtitle: '',
                  availability: true,
                  onAvailabilityChanged: (_) {},
                  weather: WeatherCard(
                    api: api,
                    latitude: 16,
                    longitude: 107,
                    areaLabel: 'Khu vực đang tìm việc',
                    summary: true,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final frame = find.byKey(const ValueKey('home-account-summary'));
        final background = tester.widget<Material>(frame).color!;
        final bodyTheme = Theme.of(tester.element(find.text('Số dư khả dụng')));
        double contrast(Color a, Color b) =>
            (math.max(a.computeLuminance(), b.computeLuminance()) + .05) /
            (math.min(a.computeLuminance(), b.computeLuminance()) + .05);
        expect(
          contrast(bodyTheme.textTheme.bodySmall!.color!, background),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(bodyTheme.colorScheme.primary, background),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(bodyTheme.colorScheme.error, background),
          greaterThanOrEqualTo(4.5),
        );
        await tester.tap(find.byKey(const ValueKey('header-weather')));
        await tester.pumpAndSettle();
        expect(
          find.text('Mưa/ẩm ướt: chú ý bề mặt trơn và thiết bị điện.'),
          findsOneWidget,
        );
        final advice = tester.element(
          find.text('Mưa/ẩm ướt: chú ý bề mặt trơn và thiết bị điện.'),
        );
        final popupTheme = Theme.of(advice);
        expect(
          contrast(
            popupTheme.textTheme.bodySmall!.color!,
            popupTheme.cardTheme.color!,
          ),
          greaterThanOrEqualTo(4.5),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        api.dispose();
      },
    );
  }
  for (final width in [320.0, 390.0, 1366.0]) {
    for (final contractor in [false, true]) {
      testWidgets(
        'account summary fits $width contractor=$contractor with live metrics and weather on the right',
        (tester) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final capture = Platform.environment['THOXAY_HOME_CAPTURE'] == '1';
          if (capture) {
            final f = FontLoader('PlusJakartaSans')
              ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans.ttf'));
            await f.load();
            final icons = FontLoader('MaterialIcons')
              ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
            await icons.load();
          }
          final api = SummaryApi()..contractor = contractor,
              boundary = GlobalKey();
          bool? availability;
          await tester.pumpWidget(
            RepaintBoundary(
              key: boundary,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: AppTheme.forRole(api.session!.role),
                home: Scaffold(
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: HeroGreeting(
                      api: api,
                      title: 'Tổng quan',
                      subtitle: '',
                      availability: contractor ? null : true,
                      onAvailabilityChanged: (v) => availability = v,
                      weather: WeatherCard(
                        api: api,
                        latitude: 16,
                        longitude: 107,
                        areaLabel: 'Huế',
                        summary: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.text(contractor ? '5.000.000 đ' : '2.000.000 đ'),
            findsOneWidget,
          );
          expect(find.text('Uy tín 88/100'), findsOneWidget);
          expect(
            tester
                .widget<Material>(
                  find.byKey(const ValueKey('home-account-summary')),
                )
                .color,
            contractor ? AppTheme.contractorBlue : AppTheme.workerAmber,
          );
          expect(find.text('28°C'), findsOneWidget);
          final greeting = find.text(contractor ? 'Chào Vũ!' : 'Chào Thiết!');
          expect(
            tester.getTopLeft(find.byKey(const ValueKey('header-weather'))).dx,
            greaterThan(tester.getTopRight(greeting).dx),
          );
          if (!contractor) {
            expect(
              tester
                  .getTopLeft(find.byKey(const ValueKey('availability-switch')))
                  .dy,
              greaterThan(tester.getBottomLeft(greeting).dy),
            );
          }
          expect(tester.takeException(), isNull);
          if (capture) {
            await tester.runAsync(() async {
              final pic =
                  await (boundary.currentContext!.findRenderObject()!
                          as RenderRepaintBoundary)
                      .toImage();
              final bytes = await pic.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final file = File(
                '../.local/home-summary-20261202/${contractor ? 'contractor' : 'worker'}-${width.toInt()}.png',
              );
              await file.parent.create(recursive: true);
              await file.writeAsBytes(bytes!.buffer.asUint8List());
              pic.dispose();
            });
          }
          await tester.tap(find.byTooltip('Ẩn số dư'));
          await tester.pumpAndSettle();
          expect(find.text('•••••• đ'), findsOneWidget);
          expect(
            find.text(contractor ? '5.000.000 đ' : '2.000.000 đ'),
            findsNothing,
          );
          if (!contractor) {
            await tester.tap(find.byKey(const ValueKey('availability-switch')));
            await tester.pumpAndSettle();
            expect(availability, isFalse);
          }
          await tester.tap(
            contractor
                ? find.text('Xếp hạng thợ')
                : find.widgetWithText(TierBadge, 'Bậc Đồng'),
          );
          await tester.pumpAndSettle();
          expect(find.byType(LeaderboardScreen), findsOneWidget);
          await tester.pumpWidget(const SizedBox());
          api.dispose();
        },
      );
    }
  }
  testWidgets(
    'wallet failure never displays a fabricated zero and supports retry',
    (tester) async {
      final api = SummaryApi()..failWallet = true;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HeroGreeting(api: api, title: '', subtitle: ''),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Chưa tải được'), findsOneWidget);
      expect(find.text('0 đ'), findsNothing);
      expect(find.text('Uy tín 88/100'), findsOneWidget);
      api.failWallet = false;
      await tester.tap(find.byTooltip('Tải lại tổng quan'));
      await tester.pumpAndSettle();
      expect(find.text('2.000.000 đ'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      api.dispose();
    },
  );
  for (final contractor in [false, true]) {
    for (final width in [390.0, 1366.0]) {
      testWidgets(
        'full home keeps weather inside the summary and shows map preview contractor=$contractor width=$width',
        (tester) async {
          tester.view.physicalSize = Size(width, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final capture = Platform.environment['THOXAY_HOME_CAPTURE'] == '1';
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
          final api = SummaryApi()..contractor = contractor,
              boundary = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: boundary,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: AppTheme.forRole(api.session!.role),
                home: contractor
                    ? ContractorHomeScreen(api: api)
                    : WorkerHomeScreen(api: api, location: SummaryLocation()),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.runAsync(
            () => precacheImage(
              const AssetImage('assets/branding/app_icon.png'),
              boundary.currentContext!,
            ),
          );
          await tester.pumpAndSettle();
          final frame = find.byKey(const ValueKey('home-account-summary'));
          expect(
            find.descendant(
              of: frame,
              matching: find.byKey(const ValueKey('header-weather')),
            ),
            findsOneWidget,
          );
          expect(
            find.text(contractor ? '5.000.000 đ' : '2.000.000 đ'),
            findsOneWidget,
          );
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
                '../.local/home-summary-20261202/full-${contractor ? 'contractor' : 'worker'}-${width.toInt()}.png',
              );
              await file.parent.create(recursive: true);
              await file.writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          await tester.scrollUntilVisible(
            find.byType(JobMapPreview),
            180,
            scrollable: find.byType(Scrollable).first,
          );
          expect(
            tester
                .widget<JobMapPreview>(find.byType(JobMapPreview))
                .showPreview,
            isTrue,
          );
          expect(
            tester.widget<JobMapPreview>(find.byType(JobMapPreview)).expanded,
            isFalse,
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          api.dispose();
        },
      );
    }
  }
  testWidgets('a delayed wallet response cannot cross account boundaries', (
    tester,
  ) async {
    final api = SummaryApi(), old = Completer<WalletBalance>();
    api.pending = old;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HeroGreeting(api: api, title: '', subtitle: ''),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final oldBalance = api.balance;
    api.switchAccount();
    await tester.pumpAndSettle();
    expect(find.text('5.000.000 đ'), findsOneWidget);
    old.complete(oldBalance);
    await tester.pumpAndSettle();
    expect(find.text('2.000.000 đ'), findsNothing);
    expect(find.text('Chào Vũ!'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
}
