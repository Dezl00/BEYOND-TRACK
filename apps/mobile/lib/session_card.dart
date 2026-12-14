import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'track_widgets.dart';

class SessionCard extends StatefulWidget {
  const SessionCard({
    super.key,
    required this.session,
    required this.current,
    required this.arabic,
    required this.busy,
    required this.onClose,
  });
  final Map session;
  final bool current, arabic, busy;
  final Future<void> Function()? onClose;
  @override
  State<SessionCard> createState() => _SessionCardState();
}

class _SessionCardState extends State<SessionCard> {
  Timer? clock;
  String t(String ar, String en) => widget.arabic ? ar : en;
  DateTime? date(String key) =>
      DateTime.tryParse(widget.session[key]?.toString() ?? '');
  bool get active =>
      widget.session['closed'] != true &&
      (date('expires_at')?.isAfter(DateTime.now()) ?? false);
  @override
  void initState() {
    super.initState();
    syncClock();
  }

  @override
  void didUpdateWidget(SessionCard old) {
    super.didUpdateWidget(old);
    syncClock();
  }

  void syncClock() {
    if (!active) {
      clock?.cancel();
      clock = null;
      return;
    }
    clock ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (!active) syncClock();
      setState(() {});
    });
  }

  @override
  void dispose() {
    clock?.cancel();
    super.dispose();
  }

  String get device {
    final ua = widget.session['user_agent']?.toString() ?? '';
    if (ua.startsWith('BeyondTrack/')) {
      try {
        final model = Uri.decodeComponent(ua.substring(12)).trim();
        if (model.isNotEmpty) return model;
      } on FormatException {
      } on ArgumentError {}
    }
    for (final name in [
      'iPad',
      'iPhone',
      'Android',
      'Windows',
      'Macintosh',
      'Linux',
    ]) {
      if (ua.contains(name)) return name == 'Macintosh' ? 'Mac' : name;
    }
    if (widget.current && Platform.isIOS) return 'iPhone';
    if (widget.current && Platform.isAndroid) return 'Android';
    return t('جهاز غير معروف', 'Unknown device');
  }

  String elapsed(DateTime start) {
    final d = DateTime.now().difference(start);
    String two(int n) => n.toString().padLeft(2, '0');
    return d.isNegative
        ? '00:00:00'
        : [d.inHours, d.inMinutes % 60, d.inSeconds % 60].map(two).join(':');
  }

  Future<void> confirm() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('إغلاق الجلسة؟', 'Close session?')),
        content: Text(
          widget.current
              ? t(
                  'سيتم تسجيل خروجك من هذا الجهاز.',
                  'You will be signed out on this device.',
                )
              : t('سيتم تسجيل الخروج من هذا الجهاز', 'Sign out this device?') +
                    ' ($device)',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(t('إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(t('إغلاق الجلسة', 'Close session')),
          ),
        ],
      ),
    );
    if (ok == true && mounted && active && !widget.busy)
      await widget.onClose?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), live = active, start = date('created_at');
    final dark = theme.brightness == Brightness.dark;
    final color = live
        ? (dark ? Colors.greenAccent : Colors.green.shade800)
        : (dark ? Colors.redAccent.shade100 : Colors.red.shade800);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Row(
            textDirection: TextDirection.ltr,
            children: [
              if (live && widget.onClose != null)
                PopupMenuButton<int>(
                  enabled: !widget.busy,
                  icon: const Icon(Icons.more_horiz_rounded),
                  position: PopupMenuPosition.under,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  onSelected: (_) => confirm(),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 1,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.logout_rounded,
                            color: theme.colorScheme.error,
                            size: 19,
                          ),
                          const SizedBox(width: 8),
                          Text(t('إغلاق الجلسة', 'Close session')),
                        ],
                      ),
                    ),
                  ],
                ),
              DecoratedBox(
                decoration: ShapeDecoration(
                  shape: StadiumBorder(side: BorderSide(color: color)),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  child: Text(
                    live ? t('نشط', 'Active') : t('غير نشط', 'Inactive'),
                    style: theme.textTheme.labelMedium?.copyWith(color: color),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  textDirection: TextDirection.ltr,
                  children: [
                    Text(
                      device,
                      textAlign: TextAlign.right,
                      style: theme.textTheme.titleMedium,
                    ),
                    if (widget.current)
                      Text(
                        t('هذا الجهاز', 'This device'),
                        style: theme.textTheme.labelSmall,
                      ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t('تاريخ تسجيل الدخول', 'Sign-in date'),
                      style: theme.textTheme.labelMedium,
                    ),
                    Text(
                      displayDate(
                        context,
                        widget.session['created_at'],
                        time: true,
                      ),
                    ),
                  ],
                ),
              ),
              if (live && start != null)
                Column(
                  children: [
                    Text(
                      t('مدة الجلسة', 'Session duration'),
                      style: theme.textTheme.labelMedium,
                    ),
                    Text(
                      elapsed(start),
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}
