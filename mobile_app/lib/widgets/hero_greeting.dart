import 'package:flutter/material.dart';

import '../models/models.dart';
import '../models/wallet.dart';
import '../services/api_service.dart';
import '../screens/leaderboard_screen.dart';
import '../screens/reputation_screen.dart';
import '../screens/wallet_screen.dart';
import '../theme/app_theme.dart';
import 'server_connection_notice.dart';
import 'tier_badge.dart';
import 'bouncing_button.dart';

class HeroGreeting extends StatefulWidget {
  const HeroGreeting({
    super.key,
    required this.api,
    required this.title,
    required this.subtitle,
    this.availability,
    this.onAvailabilityChanged,
    this.weather,
    this.refreshToken,
  });
  final ApiService api;
  final String title, subtitle;
  final bool? availability;
  final ValueChanged<bool>? onAvailabilityChanged;
  final Widget? weather;
  final Object? refreshToken;
  @override
  State<HeroGreeting> createState() => _HeroGreetingState();
}

class _HeroGreetingState extends State<HeroGreeting>
    with WidgetsBindingObserver {
  UserProfile? _profile;
  WalletBalance? _balance;
  bool _loading = true, _hideBalance = false, _active = true;
  int _generation = 0;
  int? _userId;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.api.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    ++_generation;
    widget.api.removeListener(_load);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _active) _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = TickerMode.valuesOf(context).enabled;
    if (active && !_active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
    _active = active;
  }

  @override
  void didUpdateWidget(covariant HeroGreeting old) {
    super.didUpdateWidget(old);
    if (old.api != widget.api) {
      old.api.removeListener(_load);
      widget.api.addListener(_load);
      _profile = null;
      _balance = null;
      _userId = null;
      _loading = false;
    }
    if (old.api != widget.api || old.refreshToken != widget.refreshToken) {
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.api.session?.userId;
    if (id != null && _loading && _userId == id) return;
    final generation = ++_generation;
    if (!mounted) return;
    setState(() {
      _loading = id != null;
      if (_userId != id) {
        _profile = null;
        _balance = null;
        _hideBalance = false;
      }
      _userId = id;
    });
    if (id == null) return;
    // Profile and wallet fail independently; never invent a zero balance.
    final results = await Future.wait<Object?>([
      widget.api
          .profile()
          .then<Object?>((value) => value)
          .catchError((_) => null),
      widget.api
          .wallet()
          .then<Object?>((value) => value)
          .catchError((_) => null),
    ]);
    if (!mounted ||
        generation != _generation ||
        widget.api.session?.userId != id) {
      return;
    }
    setState(() {
      _profile = results[0] as UserProfile?;
      _balance = results[1] as WalletBalance?;
      _loading = false;
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) await _load();
  }

  Widget _availability(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.max,
    children: [
      const Icon(Icons.work_outline, size: 20),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          widget.availability == true
              ? 'Đang nhận việc'
              : widget.availability == false
              ? 'Tạm ngưng nhận việc'
              : 'Đang đồng bộ',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
      Switch(
        key: const ValueKey('availability-switch'),
        value: widget.availability == true,
        onChanged: widget.onAvailabilityChanged == null
            ? null
            : (value) {
                AppHaptics.light();
                widget.onAvailabilityChanged!(value);
              },
      ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context), theme = Theme.of(context);
    final worker =
        widget.api.session?.role == 'ROLE_WORKER' ||
        widget.availability != null;
    final name = _profile?.fullName ?? widget.api.session?.fullName ?? 'bạn';
    final rank = _profile?.workerTier;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ServerConnectionNotice(api: widget.api),
        Container(
          key: const ValueKey('home-account-summary'),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.border),
          ),
          child: LayoutBuilder(
            builder: (context, bounds) {
              final wide = bounds.maxWidth >= 660;
              final balance = Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _open(WalletScreen(api: widget.api)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Số dư khả dụng',
                              style: theme.textTheme.bodySmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _hideBalance
                                  ? '•••••• đ'
                                  : _balance != null
                                  ? money(_balance!.main.toDouble())
                                  : _loading
                                  ? 'Đang tải…'
                                  : 'Chưa tải được',
                              key: const ValueKey('home-wallet-balance'),
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _hideBalance ? 'Hiện số dư' : 'Ẩn số dư',
                    onPressed: () =>
                        setState(() => _hideBalance = !_hideBalance),
                    icon: Icon(
                      _hideBalance
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
                  if (!_loading && _balance == null)
                    IconButton(
                      tooltip: 'Tải lại tổng quan',
                      onPressed: _load,
                      icon: const Icon(Icons.refresh),
                    ),
                ],
              );
              final metrics = Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _profile == null
                        ? null
                        : () => _open(ReputationScreen(api: widget.api)),
                    icon: const Icon(Icons.verified_user_outlined, size: 18),
                    label: Text(
                      _profile == null
                          ? 'Uy tín: …'
                          : 'Uy tín ${_profile!.reputationScore}/100',
                    ),
                  ),
                  if (worker && rank != null)
                    TierBadge(
                      tier: rank,
                      onTap: () => _open(LeaderboardScreen(api: widget.api)),
                    )
                  else
                    TextButton.icon(
                      onPressed: () =>
                          _open(LeaderboardScreen(api: widget.api)),
                      icon: const Icon(Icons.leaderboard_outlined, size: 20),
                      label: const Text('Xếp hạng thợ'),
                    ),
                ],
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Chào ${name.trim().split(' ').last}!',
                              maxLines: 2,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontSize: wide ? 28 : 22,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              name,
                              maxLines: 2,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (widget.weather != null) ...[
                        const SizedBox(width: 12),
                        SizedBox(
                          width: wide ? 280 : bounds.maxWidth * .44,
                          child: widget.weather,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: balance),
                        const SizedBox(width: 24),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              metrics,
                              if (worker) _availability(context),
                            ],
                          ),
                        ),
                      ],
                    )
                  else ...[
                    balance,
                    const SizedBox(height: 8),
                    metrics,
                    if (worker)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: _availability(context),
                      ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
