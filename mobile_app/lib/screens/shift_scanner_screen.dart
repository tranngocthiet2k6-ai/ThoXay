import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/attendance.dart';
import '../services/api_service.dart';
import '../services/device_photo_picker.dart';
import '../services/qr_image_decoder.dart';
import '../widgets/qr_camera.dart';

class ShiftScannerScreen extends StatefulWidget {
  const ShiftScannerScreen({
    super.key,
    required this.jobId,
    this.checkout,
    this.photoPicker,
    this.scannerBuilder,
  });
  final int jobId;
  final bool? checkout;
  final DevicePhotoPicker? photoPicker;
  final Widget Function(ValueChanged<String>)? scannerBuilder;
  @override
  State<ShiftScannerScreen> createState() => _ShiftScannerScreenState();
}

class _ShiftScannerScreenState extends State<ShiftScannerScreen> {
  bool _done = false, _busy = false;
  String? _error;

  void _accept(String raw) {
    if (_done || !mounted) return;
    final token = ShiftCode.parse(raw, widget.jobId);
    if (token == null) {
      setState(
        () => _error = 'Mã này không thuộc ca làm của công trình đang chọn.',
      );
      return;
    }
    if (widget.checkout != null &&
        !ShiftCode.matchesAction(token, widget.checkout!)) {
      setState(
        () => _error = widget.checkout!
            ? 'Đây là mã vào ca. Hãy xin mã kết thúc ca từ chủ thầu.'
            : 'Đây là mã kết thúc ca. Hãy xin mã vào ca từ chủ thầu.',
      );
      return;
    }
    _done = true;
    Navigator.pop(context, token);
  }

  Future<void> _gallery() async {
    if (_busy || _done) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bytes = await (widget.photoPicker ?? DevicePhotoPicker()).pick(
        ImageSource.gallery,
      );
      if (bytes == null || !mounted) return;
      final raw = await decodeQrImage(bytes);
      if (!mounted) return;
      if (raw == null) {
        setState(
          () => _error =
              'Không tìm thấy mã QR trong ảnh. Chọn ảnh rõ nét, đủ bốn góc mã.',
        );
      } else {
        _accept(raw);
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Chưa đọc được ảnh QR. Hãy chọn ảnh khác hoặc quay lại để nhập mã ca làm.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _cameraCode(String raw) {
    if (!_busy) _accept(raw);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.checkout == true ? 'Quét QR kết thúc ca' : 'Quét QR ca làm',
      ),
      actions: [
        IconButton(
          tooltip: 'Chọn ảnh QR từ thư viện',
          onPressed: _busy ? null : _gallery,
          icon: const Icon(Icons.photo_library_outlined),
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child:
                widget.scannerBuilder?.call(_cameraCode) ??
                QrCamera(
                  onCode: _cameraCode,
                  onGallery: _busy ? null : _gallery,
                ),
          ),
          if (_busy) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              _error ?? 'Quét mã chủ thầu cung cấp hoặc chọn ảnh QR từ thư viện. Mã có hiệu lực 5 phút.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _error == null
                    ? null
                    : Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
