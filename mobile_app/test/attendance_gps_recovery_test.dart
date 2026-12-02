import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tho_xay_mobile/models/attendance.dart';
import 'package:tho_xay_mobile/screens/attendance_screen.dart';
import 'package:tho_xay_mobile/services/api_service.dart';
import 'package:tho_xay_mobile/services/location_service.dart';

import 'attendance_test.dart' show AttendanceApi, fixture;

class RecoveringGps extends LocationService {
  RecoveringGps(this.readings);
  final List<GeoPoint> readings;
  int calls = 0;
  @override
  Future<GeoPoint> currentPosition() async =>
      readings[(calls++).clamp(0, readings.length - 1)];
}

class ValidatingAttendanceApi extends AttendanceApi {
  int marks = 0;
  @override
  Future<AttendancePage> markAttendance(
    int id,
    bool checkout, {
    GeoPoint? position,
    String? qrToken,
  }) async {
    marks++;
    if (position != null &&
        (position.accuracyMeters ?? double.infinity) > 200) {
      throw const ApiException('GPS đang sai số quá 200m');
    }
    return super.markAttendance(
      id,
      checkout,
      position: position,
      qrToken: qrToken,
    );
  }
}

void main() {
  test(
    'persistent poor or missing accuracy is rejected with recovery guidance',
    () async {
      for (final accuracy in [1800.0, double.nan, double.infinity, 0.0]) {
        final gps = RecoveringGps([
          GeoPoint(10, 106, accuracyMeters: accuracy),
        ]);
        await expectLater(
          gps.attendancePosition(),
          throwsA(
            isA<LocationFailure>().having(
              (error) => error.message,
              'recovery',
              contains('QR'),
            ),
          ),
        );
        expect(gps.calls, 2);
      }
    },
  );

  test('a precise fix needs only one location request', () async {
    final gps = RecoveringGps([const GeoPoint(10, 106, accuracyMeters: 8)]);
    expect((await gps.attendancePosition()).accuracyMeters, 8);
    expect(gps.calls, 1);
  });

  testWidgets(
    'attendance retries an imprecise first fix before submitting GPS',
    (tester) async {
      final api = ValidatingAttendanceApi();
      final gps = RecoveringGps([
        const GeoPoint(10, 106, accuracyMeters: 1800),
        const GeoPoint(10, 106, accuracyMeters: 12),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          home: AttendanceScreen(
            api: api,
            job: fixture,
            applicationId: 3,
            location: gps,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('attendance-gps')));
      await tester.pumpAndSettle();
      expect(api.checkedIn, isTrue);
      expect(api.accuracy, 12);
      expect(gps.calls, 2);
      expect(api.marks, 1);
      await tester.pumpWidget(const SizedBox());
      api.dispose();
    },
  );
}
