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
    final worker =
        widget.api.session?.role == 'ROLE_WORKER' ||
        widget.availability != null;
    final role = worker ? 'ROLE_WORKER' : 'ROLE_CONTRACTOR';
    // Keep readable popup surfaces while the account card uses its role color.
    final theme = AppTheme.forRole(role, brightness: Brightness.dark);
    final roleColor = worker ? AppTheme.workerAmber : AppTheme.contractorBlue;
    final footer = Color.alphaBlend(const Color(0x29000000), roleColor);
    const muted = Color(0xfff4f7fc), white = Colors.white;
    final cardTheme = theme.copyWith(
      brightness: Brightness.dark,
      colorScheme: theme.colorScheme.copyWith(
        brightness: Brightness.dark,
        primary: white,
        onPrimary: roleColor,
        surface: roleColor,
        onSurface: white,
        onSurfaceVariant: muted,
        surfaceContainerHighest: footer,
        outline: const Color(0xff8292a9),
        error: const Color(0xffffd29b),
      ),
      textTheme: theme.textTheme
          .apply(bodyColor: white, displayColor: white)
          .copyWith(
            bodySmall: theme.textTheme.bodySmall?.copyWith(color: muted),
            labelSmall: theme.textTheme.labelSmall?.copyWith(color: muted),
          ),
      iconTheme: const IconThemeData(color: muted),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: white,
          disabledForegroundColor: muted,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? roleColor : muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? white : footer,
        ),
        trackOutlineColor: WidgetStateProperty.all(muted),
      ),
    );
    final name = _profile?.fullName ?? widget.api.session?.fullName ?? 'bạn';
    final rank = _profile?.workerTier;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ServerConnectionNotice(api: widget.api),
        Theme(
          data: cardTheme,
          child: Material(
            key: const ValueKey('home-account-summary'),
            color: roleColor,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(color: white.withValues(alpha: .65)),
            ),
            child: LayoutBuilder(
              builder: (context, bounds) {
                final wide = bounds.maxWidth >= 660;
                final text = Theme.of(context).textTheme;
                final identity = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Chào ${name.trim().split(' ').last}!',
                      maxLines: 2,
                      style: text.titleLarge?.copyWith(
                        fontSize: wide ? 26 : 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        name,
                        style: text.bodySmall?.copyWith(
                          color: roleColor,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (worker && rank != null)
                      Theme(
                        data: AppTheme.forRole(role),
                        child: TierBadge(
                          tier: rank,
                          onTap: () =>
                              _open(LeaderboardScreen(api: widget.api)),
                        ),
                      )
                    else
                      TextButton.icon(
                        onPressed: () =>
                            _open(LeaderboardScreen(api: widget.api)),
                        icon: const Icon(Icons.leaderboard_outlined, size: 18),
                        label: const Text('Xếp hạng thợ'),
                      ),
                  ],
                );
                final balance = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Số dư khả dụng', style: text.bodySmall),
                    Row(
                      children: [
                        Flexible(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => _open(WalletScreen(api: widget.api)),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Text(
                                _hideBalance
                                    ? '•••••• đ'
                                    : _balance != null
                                    ? money(_balance!.main.toDouble())
                                    : _loading
                                    ? 'Đang tải…'
                                    : 'Chưa tải được',
                                key: const ValueKey('home-wallet-balance'),
                                style: text.headlineSmall?.copyWith(
                                  fontSize: wide ? 32 : 26,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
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
                    ),
                  ],
                );
                final actions = [
                  Expanded(
                    child: TextButton.icon(
                      key: const ValueKey('home-wallet-action'),
                      onPressed: () => _open(WalletScreen(api: widget.api)),
                      icon: const Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 20,
                      ),
                      label: const Text('Ví & giao dịch'),
                    ),
                  ),
                  Expanded(
                    child: TextButton.icon(
                      onPressed: _profile == null
                          ? null
                          : () => _open(ReputationScreen(api: widget.api)),
                      icon: const Icon(Icons.verified_user_outlined, size: 20),
                      label: Text(
                        _profile == null
                            ? 'Uy tín: …'
                            : 'Uy tín ${_profile!.reputationScore}/100',
                      ),
                    ),
                  ),
                ];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.all(wide ? 20 : 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    identity,
                                    if (wide) ...[
                                      const SizedBox(height: 4),
                                      balance,
                                    ],
                                  ],
                                ),
                              ),
                              if (widget.weather != null) ...[
                                const SizedBox(width: 12),
                                SizedBox(
                                  width: wide
                                      ? 240
                                      : (bounds.maxWidth - 44) * .43,
                                  child: widget.weather,
                                ),
                              ],
                            ],
                          ),
                          if (!wide) ...[const SizedBox(height: 12), balance],
                          if (worker && !wide) _availability(context),
                        ],
                      ),
                    ),
                    ColoredBox(
                      color: footer,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Row(
                          children: [
                            ...actions,
                            if (worker && wide)
                              Expanded(child: _availability(context)),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
