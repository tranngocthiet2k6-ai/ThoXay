import 'package:flutter/material.dart';

import '../services/api_service.dart';
import 'phone_verification_dialog.dart';

class PhoneVerificationNotice extends StatefulWidget {
  const PhoneVerificationNotice({
    super.key,
    required this.api,
    required this.child,
  });
  final ApiService api;
  final Widget child;
  @override
  State<PhoneVerificationNotice> createState() =>
      _PhoneVerificationNoticeState();
}

class _PhoneVerificationNoticeState extends State<PhoneVerificationNotice> {
  bool _busy = false;
  Future<void> _verify() async {
    final session = widget.api.session;
    if (session == null || _busy) return;
    setState(() => _busy = true);
    try {
      if (await verifyPhoneNumber(
        context,
        widget.api,
        session.phoneNumber,
        'VERIFY_PHONE',
      )) {
        await widget.api.confirmCurrentPhone();
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.api,
    builder: (context, _) => Column(
      children: [
        if (widget.api.session case final session?
            when !session.phoneVerified && !session.emailVerified)
          MaterialBanner(
            content: const Text(
              'Xác minh số điện thoại để đăng việc hoặc ứng tuyển.',
            ),
            actions: [
              TextButton(
                onPressed: _busy ? null : _verify,
                child: Text(_busy ? 'Đang xác minh…' : 'Xác minh OTP'),
              ),
            ],
          ),
        Expanded(child: widget.child),
      ],
    ),
  );
}
