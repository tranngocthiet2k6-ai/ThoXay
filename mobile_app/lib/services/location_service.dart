import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../models/attendance_policy.dart';

class GeoPoint {
  const GeoPoint(this.latitude, this.longitude, {this.accuracyMeters});
  final double latitude, longitude;
  final double? accuracyMeters;
}

class LocationFailure implements Exception {
  const LocationFailure(this.message);
  final String message;
}

class LocationService {
  Future<GeoPoint> attendancePosition() async {
    double? bestAccuracy;
    for (var attempt = 0; attempt < 2; attempt++) {
      final point = await currentPosition();
      final accuracy = point.accuracyMeters;
      if (accuracy != null && accuracy.isFinite && accuracy > 0) {
        if (accuracy <= attendanceAccuracyMeters) return point;
        if (bestAccuracy == null || accuracy < bestAccuracy) {
          bestAccuracy = accuracy;
        }
      }
    }
    final detail = bestAccuracy == null
        ? 'Thiết bị chưa cung cấp độ chính xác GPS.'
        : 'Sai số GPS tốt nhất khoảng ±${bestAccuracy.ceil()} m, vượt mức 200 m.';
    throw LocationFailure(
      '$detail Đã lấy lại vị trí nhưng chưa đủ chính xác. Bật vị trí chính xác hoặc thử trên điện thoại ở nơi thoáng; bạn có thể quét QR, chọn ảnh QR hoặc nhập mã ca làm từ chủ thầu.',
    );
  }

  Future<GeoPoint> currentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationFailure('Hãy bật dịch vụ vị trí GPS trên thiết bị.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const LocationFailure(
        kIsWeb ? 'Cho phép vị trí trong trình duyệt rồi thử lại.' : 'Cho phép Thợ Xây truy cập vị trí trong cài đặt thiết bị rồi thử lại.',
      );
    }
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      return GeoPoint(
        position.latitude,
        position.longitude,
        accuracyMeters: position.accuracy,
      );
    } on TimeoutException {
      throw const LocationFailure(
        'Chưa lấy được GPS. Hãy thử lại ở nơi thoáng. Khi chấm công, bạn có thể dùng QR hoặc mã ca làm từ chủ thầu.',
      );
    } on LocationServiceDisabledException {
      throw const LocationFailure('Dịch vụ GPS đang tắt.');
    } on PermissionDeniedException {
      throw const LocationFailure('Quyền truy cập vị trí đã bị từ chối.');
    }
  }
}
