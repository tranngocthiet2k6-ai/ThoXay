import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:tho_xay_mobile/models/attendance.dart';
import 'package:tho_xay_mobile/screens/shift_scanner_screen.dart';
import 'package:tho_xay_mobile/services/device_photo_picker.dart';

class GalleryPicker extends DevicePhotoPicker {
  GalleryPicker(this.bytes);
  Uint8List? bytes;
  int calls = 0;
  @override
  Future<Uint8List?> pick(ImageSource source) async {
    expect(source, ImageSource.gallery);
    calls++;
    return bytes;
  }
}

Future<Uint8List> qrPhoto(String payload) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawColor(Colors.white, BlendMode.src);
  canvas.translate(32, 32);
  QrPainter(
    data: payload,
    version: QrVersions.auto,
  ).paint(canvas, const Size(636, 636));
  final picture = recorder.endRecording();
  final image = await picture.toImage(700, 700);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return bytes!.buffer.asUint8List();
}

String payload(int job, String token) => ShiftCode.fromJson({
  'jobId': job,
  'token': token,
  'expiresAt': '2040-01-01T00:00:00Z',
}).qr;

void main() {
  test('typed tokens preserve job and action and reject malformed tokens', () {
    final inToken = 'IN_${'a' * 43}', outToken = 'OUT_${'b' * 43}';
    expect(ShiftCode.parse(payload(1, outToken), 1), outToken);
    expect(ShiftCode.parse(payload(2, outToken), 1), isNull);
    expect(ShiftCode.matchesAction(inToken, false), isTrue);
    expect(ShiftCode.matchesAction(inToken, true), isFalse);
    expect(ShiftCode.matchesAction(outToken, true), isTrue);
    expect(ShiftCode.matchesAction(outToken, false), isFalse);
    expect(ShiftCode.validToken('OUT_${'b' * 44}'), isFalse);
  });

  for (final mode in [
    'valid',
    'wrong-job',
    'wrong-action',
    'cancel',
    'broken',
  ]) {
    testWidgets(
      'shift scanner gallery handles $mode without submitting another job or action',
      (tester) async {
        final token = '${mode == 'wrong-action' ? 'IN_' : 'OUT_'}${'a' * 43}';
        final bytes = mode == 'cancel'
            ? null
            : mode == 'broken'
            ? Uint8List.fromList([1, 2, 3])
            : await tester.runAsync(
                () => qrPhoto(payload(mode == 'wrong-job' ? 2 : 1, token)),
              );
        final picker = GalleryPicker(bytes);
        String? accepted;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    accepted = await Navigator.of(context).push<String>(
                      MaterialPageRoute(
                        builder: (_) => ShiftScannerScreen(
                          jobId: 1,
                          checkout: true,
                          photoPicker: picker,
                          scannerBuilder: (_) =>
                              const Center(child: Text('Camera test')),
                        ),
                      ),
                    );
                  },
                  child: const Text('Mở quét'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Mở quét'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Chọn ảnh QR từ thư viện'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)),
        );
        await tester.pumpAndSettle();
        expect(picker.calls, 1);
        if (mode == 'valid') {
          expect(accepted, token);
          expect(find.byType(ShiftScannerScreen), findsNothing);
        } else {
          expect(accepted, isNull);
          expect(find.byType(ShiftScannerScreen), findsOneWidget);
          if (mode == 'wrong-action') {
            expect(
              find.textContaining('Hãy xin mã kết thúc ca'),
              findsOneWidget,
            );
          }
          if (mode == 'wrong-job') {
            expect(find.textContaining('công trình đang chọn'), findsOneWidget);
          }
          if (mode == 'broken') {
            expect(find.textContaining('Chưa đọc được ảnh QR'), findsOneWidget);
          }
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
