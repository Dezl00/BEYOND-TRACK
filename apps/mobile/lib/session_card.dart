import 'dart:async';
import 'dart:io';
import 'api.dart' show deviceModel;
import 'package:flutter/material.dart';
import 'track_widgets.dart';

// Hardware identifiers are stable across OS updates.
const _models = <String, String>{
  '8,1': '6s',
  '8,2': '6s Plus',
  '8,4': 'SE (1st gen)',
  '9,1': '7',
  '9,3': '7',
  '9,2': '7 Plus',
  '9,4': '7 Plus',
  '10,1': '8',
  '10,4': '8',
  '10,2': '8 Plus',
  '10,5': '8 Plus',
  '10,3': 'X',
  '10,6': 'X',
  '11,2': 'XS',
  '11,4': 'XS Max',
  '11,6': 'XS Max',
  '11,8': 'XR',
  '12,1': '11',
  '12,3': '11 Pro',
  '12,5': '11 Pro Max',
  '12,8': 'SE (2nd gen)',
  '13,1': '12 mini',
  '13,2': '12',
  '13,3': '12 Pro',
  '13,4': '12 Pro Max',
  '14,2': '13 Pro',
  '14,3': '13 Pro Max',
  '14,4': '13 mini',
  '14,5': '13',
  '14,6': 'SE (3rd gen)',
  '14,7': '14',
  '14,8': '14 Plus',
  '15,2': '14 Pro',
  '15,3': '14 Pro Max',
  '15,4': '15',
  '15,5': '15 Plus',
  '16,1': '15 Pro',
  '16,2': '15 Pro Max',
  '17,1': '16 Pro',
  '17,2': '16 Pro Max',
  '17,3': '16',
  '17,4': '16 Plus',
  '17,5': '16e',
  '18,1': '17 Pro',
  '18,2': '17 Pro Max',
  '18,3': '17',
  '18,4': 'Air',
  '18,5': '17e',
  '19,2': '18 Pro',
  '19,3': '18 Pro Max',
  '19,7': '18 Pro Max',
  '19,4': 'Duo',
};

String deviceLabel(String raw) {
  if (!raw.startsWith('iPhone')) return raw;
  final suffix = _models[raw.substring(6)];
  return suffix == null ? raw : 'iPhone ' + suffix;
}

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
    loadModel();
    syncClock();
  }

  @override
  void didUpdateWidget(SessionCard old) {
    super.didUpdateWidget(old);
    if (old.current != widget.current) loadModel();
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

  String? localModel;
  Future<void> loadModel() async {
    if (!widget.current || (!Platform.isIOS && !Platform.isAndroid)) return;
    final model = await deviceModel;
    if (mounted && widget.current) setState(() => localModel = model);
  }

  String get device {
    if (widget.current &&
        localModel != null &&
        !const {'iPhone', 'Android'}.contains(localModel))
      return deviceLabel(localModel!);
    final ua = widget.session['user_agent']?.toString() ?? '';
    if (ua.startsWith('BeyondTrack/')) {
      try {
        final model = Uri.decodeComponent(ua.substring(12)).trim();
        if (model.isNotEmpty) return deviceLabel(model);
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
                  color: color.withValues(alpha: dark ? .17 : .1),
                  shape: const StadiumBorder(),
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
