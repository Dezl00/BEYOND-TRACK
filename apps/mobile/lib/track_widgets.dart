import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:native_glass_navbar/native_glass_navbar.dart';
import 'section_labels.dart';

const trackBlue = Color(0xff0759ea);
const trackGreen = Color(0xff198451);

String quantityText(dynamic value) {
  final text = value?.toString() ?? '';
  return text.contains('.') && RegExp(r'^\d+\.\d+$').hasMatch(text)
      ? text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
      : text;
}

String displayDate(BuildContext context, dynamic value, {bool time = false}) {
  final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  if (date == null) return '—';
  final format = MaterialLocalizations.of(context);
  final day = format.formatCompactDate(date);
  return time
      ? '$day · ${format.formatTimeOfDay(TimeOfDay.fromDateTime(date))}'
      : day;
}

enum TrackToastTone { error, success, info }

class TrackToast {
  static OverlayEntry? _entry;

  static void error(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) => _show(
    context,
    message,
    TrackToastTone.error,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  static void success(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) => _show(
    context,
    message,
    TrackToastTone.success,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  static void info(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    bool selectable = false,
  }) => _show(
    context,
    message,
    TrackToastTone.info,
    actionLabel: actionLabel,
    onAction: onAction,
    selectable: selectable,
  );

  static void _show(
    BuildContext context,
    String message,
    TrackToastTone tone, {
    String? actionLabel,
    VoidCallback? onAction,
    bool selectable = false,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    _entry?.remove();
    final themes = InheritedTheme.capture(from: context, to: overlay.context);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => themes.wrap(
        _TrackToastBanner(
          key: UniqueKey(),
          message: message,
          tone: tone,
          actionLabel: actionLabel,
          onAction: onAction,
          selectable: selectable,
          dismissed: () {
            if (!identical(_entry, entry)) return;
            _entry = null;
            entry.remove();
          },
        ),
      ),
    );
    _entry = entry;
    overlay.insert(entry);
  }
}

class _TrackToastBanner extends StatefulWidget {
  const _TrackToastBanner({
    super.key,
    required this.message,
    required this.tone,
    required this.dismissed,
    this.actionLabel,
    this.onAction,
    this.selectable = false,
  });
  final String message;
  final TrackToastTone tone;
  final String? actionLabel;
  final VoidCallback dismissed;
  final VoidCallback? onAction;
  final bool selectable;

  @override
  State<_TrackToastBanner> createState() => _TrackToastBannerState();
}

class _TrackToastBannerState extends State<_TrackToastBanner> {
  Timer? _hideTimer, _removeTimer;
  bool _visible = false, _closing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _visible = true);
    });
    _hideTimer = Timer(const Duration(milliseconds: 1750), _dismiss);
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _removeTimer?.cancel();
    super.dispose();
  }

  void _dismiss() {
    if (_closing) return;
    _closing = true;
    if (mounted) setState(() => _visible = false);
    _removeTimer = Timer(const Duration(milliseconds: 220), widget.dismissed);
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (background, foreground, icon) = switch (widget.tone) {
      TrackToastTone.error => dark
          ? (const Color(0xff421c20), const Color(0xffffb8b8), Icons.error_outline_rounded)
          : (const Color(0xffffe9e9), const Color(0xffa92828), Icons.error_outline_rounded),
      TrackToastTone.success => dark
          ? (const Color(0xff193b25), const Color(0xffa7e6b2), Icons.check_circle_outline_rounded)
          : (const Color(0xffe8f6eb), const Color(0xff205f32), Icons.check_circle_outline_rounded),
      TrackToastTone.info => dark
          ? (const Color(0xff1c304b), const Color(0xffb9d4ff), Icons.notifications_none_rounded)
          : (const Color(0xffeaf2ff), const Color(0xff2858a5), Icons.notifications_none_rounded),
    };
    final font = Directionality.of(context) == TextDirection.rtl
        ? 'IBM Plex Sans Arabic'
        : 'IBM Plex Sans';
    final width = MediaQuery.sizeOf(context).width - 32;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width),
              child: AnimatedSlide(
                offset: _visible ? Offset.zero : const Offset(0, -.18),
                duration: const Duration(milliseconds: 190),
                curve: Curves.easeOutCubic,
                child: AnimatedOpacity(
                  opacity: _visible ? 1 : 0,
                  duration: const Duration(milliseconds: 190),
                  child: Material(
                    color: background,
                    borderRadius: BorderRadius.circular(18),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, color: foreground, size: 19),
                          const SizedBox(width: 9),
                          Flexible(
                            child: widget.selectable
                                ? SelectableText(
                                    widget.message,
                                    maxLines: 3,
                                    style: TextStyle(color: foreground, fontFamily: font, fontSize: 13, height: 1.3),
                                  )
                                : Text(
                                    widget.message,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: foreground, fontFamily: font, fontSize: 13, height: 1.3),
                                  ),
                          ),
                          if (widget.actionLabel != null && widget.onAction != null) ...[
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: () {
                                widget.onAction!();
                                _dismiss();
                              },
                              style: TextButton.styleFrom(
                                foregroundColor: foreground,
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(widget.actionLabel!, style: TextStyle(fontFamily: font, fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LiveSearch extends StatefulWidget {
  const LiveSearch({
    super.key,
    required this.label,
    required this.changed,
    this.initialQuery = '',
  });
  final String initialQuery;
  final String label;
  final ValueChanged<String> changed;
  @override
  State<LiveSearch> createState() => _LiveSearchState();
}

class _LiveSearchState extends State<LiveSearch> {
  Timer? timer;
  late final controller = TextEditingController(text: widget.initialQuery);
  @override
  void dispose() {
    timer?.cancel();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final arabic = Directionality.of(context) == TextDirection.rtl;
    final font = arabic ? 'IBM Plex Sans Arabic' : 'IBM Plex Sans';
    return TextField(
      controller: controller,
      style: TextStyle(fontSize: 13, fontFamily: font),
      textInputAction: TextInputAction.search,
      onChanged: (v) {
        timer?.cancel();
        timer = Timer(
          const Duration(milliseconds: 180),
          () => widget.changed(v.trim()),
        );
      },
      decoration: InputDecoration(
        hintText: widget.label,
        hintStyle: TextStyle(fontFamily: font),
        isDense: true,
        filled: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 36,
          minHeight: 36,
        ),
        prefixIcon: const Icon(Icons.search_rounded, size: 18),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(
    this.status,
    this.arabic, {
    super.key,
    this.compact = false,
  });
  final int? status;
  final bool arabic, compact;
  @override
  Widget build(BuildContext context) {
    final labels = arabic ? statusesArabic : statusesEnglish;
    final label = status != null && status! >= 0 && status! < labels.length
        ? labels[status!]
        : '—';
    final (bg, fg) = switch (status) {
      0 => (0xffedf0f4, 0xff485364),
      1 => (0xffe5efff, 0xff204eaa),
      2 => (0xffeee8ff, 0xff6240a0),
      3 => (0xffe2f4f2, 0xff17665e),
      4 => (0xffffefcc, 0xff815715),
      5 => (0xffdef6e8, 0xff11613e),
      6 => (0xffd9f0df, 0xff245c32),
      7 => (0xffffe7e7, 0xff993438),
      8 => (0xffffe9df, 0xff9a4b24),
      9 => (0xfffff0dc, 0xff89501a),
      10 => (0xffffe8cf, 0xff885117),
      11 => (0xffe1f3dc, 0xff376627),
      12 => (0xffe5edff, 0xff3e54a0),
      13 => (0xffffe7cf, 0xff8b4818),
      14 => (0xfffce4f0, 0xff8a3c67),
      15 => (0xffe8e6ff, 0xff51499a),
      16 => (0xffdceff0, 0xff276166),
      _ => (0xffedf0f4, 0xff485364),
    };
    final dark = Theme.of(context).brightness == Brightness.dark;
    final background = Color(bg);
    final foreground = Color(fg);
    return Tooltip(
      message: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: dark ? foreground.withValues(alpha: .24) : background,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: compact ? 2 : null,
          overflow: compact ? TextOverflow.ellipsis : null,
          style: TextStyle(
            color: dark
                ? Color.lerp(foreground, Colors.white, .38)
                : foreground,
            fontSize: 11,
            height: 1.2,
            fontWeight: FontWeight.w600,
            fontFamily: arabic ? 'IBM Plex Sans Arabic' : 'IBM Plex Sans',
          ),
        ),
      ),
    );
  }
}

class StatusTabs extends StatelessWidget {
  const StatusTabs({
    super.key,
    required this.statuses,
    required this.value,
    required this.arabic,
    required this.changed,
  });
  final List<int> statuses;
  final int? value;
  final bool arabic;
  final ValueChanged<int?> changed;
  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).colorScheme;
    final font = arabic ? 'IBM Plex Sans Arabic' : 'IBM Plex Sans';
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final id in <int?>[null, ...statuses])
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: ChoiceChip(
                showCheckmark: false,
                selected: value == id,
                selectedColor: trackBlue,
                backgroundColor: palette.onSurface.withValues(alpha: .07),
                side: BorderSide.none,
                shape: const StadiumBorder(),
                labelStyle: TextStyle(
                  fontFamily: font,
                  fontSize: 12,
                  color: value == id ? Colors.white : palette.onSurface,
                ),
                label: Text(
                  id == null
                      ? (arabic ? 'الكل' : 'All')
                      : (arabic ? statusesArabic : statusesEnglish)[id],
                  style: TextStyle(fontFamily: font),
                ),
                onSelected: (_) => changed(id),
              ),
            ),
        ],
      ),
    );
  }
}

class RequestDateFilters extends StatelessWidget {
  const RequestDateFilters({
    super.key,
    required this.arabic,
    required this.selected,
    required this.rangeLabel,
    required this.onPreset,
    required this.onCustom,
  });
  final bool arabic;
  final String selected, rangeLabel;
  final ValueChanged<String> onPreset;
  final VoidCallback onCustom;

  @override
  Widget build(BuildContext context) {
    final font = arabic ? 'IBM Plex Sans Arabic' : 'IBM Plex Sans';
    final scheme = Theme.of(context).colorScheme;
    final labels = <(String, String)>[
      ('all', arabic ? 'كل التاريخ' : 'Any date'),
      ('week', arabic ? 'آخر أسبوع' : 'Last week'),
      ('month', arabic ? 'آخر شهر' : 'Last month'),
      (
        'custom',
        selected == 'custom' && rangeLabel.isNotEmpty
            ? rangeLabel
            : (arabic ? 'فترة مخصصة' : 'Custom range'),
      ),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (key, label) in labels)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: ChoiceChip(
                showCheckmark: false,
                selected: selected == key,
                selectedColor: trackBlue,
                backgroundColor: scheme.onSurface.withValues(alpha: .07),
                side: BorderSide.none,
                shape: const StadiumBorder(),
                labelStyle: TextStyle(
                  fontFamily: font,
                  fontSize: 12,
                  color: selected == key ? Colors.white : scheme.onSurface,
                ),
                label: Text(label, style: TextStyle(fontFamily: font)),
                onSelected: (_) => key == 'custom' ? onCustom() : onPreset(key),
              ),
            ),
        ],
      ),
    );
  }
}

Future<T?> anchoredPanel<T>(
  BuildContext anchor,
  Widget child, {
  double width = 280,
}) {
  final overlay =
      Navigator.of(anchor).overlay!.context.findRenderObject() as RenderBox;
  final box = anchor.findRenderObject() as RenderBox;
  final offset = box.localToGlobal(Offset.zero, ancestor: overlay);
  final bounds = Rect.fromLTWH(
    offset.dx,
    offset.dy + box.size.height,
    box.size.width,
    0,
  );
  return showMenu<T>(
    context: anchor,
    elevation: 3,
    color: Theme.of(anchor).colorScheme.surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    menuPadding: EdgeInsets.zero,
    constraints: BoxConstraints(maxWidth: width),
    position: RelativeRect.fromRect(bounds, Offset.zero & overlay.size),
    items: [
      _PanelEntry<T>(
        child: SizedBox(width: width, child: child),
      ),
    ],
  );
}

class _PanelEntry<T> extends PopupMenuEntry<T> {
  const _PanelEntry({required this.child});
  final Widget child;
  @override
  double get height => 0;
  @override
  bool represents(T? value) => false;
  @override
  State<_PanelEntry<T>> createState() => _PanelEntryState<T>();
}

class _PanelEntryState<T> extends State<_PanelEntry<T>> {
  @override
  Widget build(BuildContext context) => widget.child;
}

class RequestTable extends StatelessWidget {
  const RequestTable({
    super.key,
    required this.items,
    required this.arabic,
    required this.open,
  });
  final List items;
  final bool arabic;
  final ValueChanged<String> open;
  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    final scheme = Theme.of(context).colorScheme;
    final direction = arabic ? TextDirection.rtl : TextDirection.ltr;
    Text columnLabel(String value) => Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: color.withValues(alpha: .62),
      ),
    );

    Widget requestRow(Map item) => Directionality(
      textDirection: direction,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: scheme.surface.withValues(alpha: .55),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => open(item['id']),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
              decoration: BoxDecoration(
                border: Border.all(color: color.withValues(alpha: .08)),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 12,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          item['number'].toString(),
                          maxLines: 1,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 10,
                    child: Center(
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          displayDate(context, item['created_at']),
                          maxLines: 1,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 19,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: StatusBadge(
                        item['status'],
                        arabic,
                        compact: true,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 16,
                    child: Transform.flip(
                      flipX: arabic,
                      child: Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 11,
                        color: color.withValues(alpha: .48),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Column(
      children: [
        Directionality(
          textDirection: direction,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 7),
            child: Row(
              children: [
                Expanded(
                  flex: 12,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: columnLabel(arabic ? 'رقم الطلب' : 'Request'),
                  ),
                ),
                Expanded(
                  flex: 10,
                  child: Center(child: columnLabel(arabic ? 'التاريخ' : 'Date')),
                ),
                Expanded(
                  flex: 19,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: columnLabel(arabic ? 'الحالة' : 'Status'),
                  ),
                ),
                const SizedBox(width: 16),
              ],
            ),
          ),
        ),
        for (final item in items) requestRow(item),
      ],
    );
  }
}

class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.changed,
  });
  final String label, value;
  final ValueChanged<String> changed;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    dense: true,
    title: Text(label),
    subtitle: Text(value.isEmpty ? '—' : value),
    leading: const Icon(Icons.event_outlined),
    trailing: value.isEmpty
        ? null
        : IconButton(
            icon: const Icon(Icons.clear, size: 16),
            onPressed: () => changed(''),
          ),
    onTap: () async {
      final date = await selectWheelDate(
        context,
        initialDate: DateTime.tryParse(value) ?? DateTime.now(),
        firstDate: DateTime(1900),
        lastDate: DateTime(2200),
        arabic: Directionality.of(context) == TextDirection.rtl,
      );
      if (date != null && context.mounted)
        changed(date.toIso8601String().split('T').first);
    },
  );
}

Future<DateTime?> selectWheelDate(
  BuildContext context, {
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  required bool arabic,
}) async {
  final initial = initialDate.isBefore(firstDate)
      ? firstDate
      : initialDate.isAfter(lastDate)
      ? lastDate
      : initialDate;
  if (Theme.of(context).platform != TargetPlatform.iOS) {
    return showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate,
      lastDate: lastDate,
    );
  }
  if (Theme.of(context).platform == TargetPlatform.iOS) {
    try {
      final value = await NativeWheelDatePicker.show(
        initialDate: initial,
        firstDate: firstDate,
        lastDate: lastDate,
        arabic: arabic,
        dark: Theme.of(context).brightness == Brightness.dark,
      );
      if (value == null) return null;
      return DateTime.tryParse(value);
    } on MissingPluginException {
      // Use the Flutter sheet if the native date-picker channel is unavailable.
    } on PlatformException {
      // Keep date selection available if native presentation fails.
    }
  }
  return showModalBottomSheet<DateTime>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _WheelDateSheet(
      initialDate: initial,
      firstDate: firstDate,
      lastDate: lastDate,
      arabic: arabic,
    ),
  );
}

class _WheelDateSheet extends StatefulWidget {
  const _WheelDateSheet({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    required this.arabic,
  });
  final DateTime initialDate, firstDate, lastDate;
  final bool arabic;
  @override
  State<_WheelDateSheet> createState() => _WheelDateSheetState();
}

class _WheelDateSheetState extends State<_WheelDateSheet> {
  late DateTime selected = widget.initialDate;
  String get font => widget.arabic ? 'IBM Plex Sans Arabic' : 'IBM Plex Sans';
  String t(String ar, String en) => widget.arabic ? ar : en;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateLabel = MaterialLocalizations.of(
      context,
    ).formatMediumDate(selected);
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      child: Material(
        color: theme.colorScheme.surface,
        child: SizedBox(
          height: 390 + MediaQuery.paddingOf(context).bottom,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: .25),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 20, 6),
                child: Text(
                  dateLabel,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontFamily: font,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.date,
                  initialDateTime: selected,
                  minimumDate: widget.firstDate,
                  maximumDate: widget.lastDate,
                  onDateTimeChanged: (date) => setState(() => selected = date),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: trackBlue,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      minimumSize: const Size.fromHeight(50),
                    ),
                    onPressed: () => Navigator.pop(context, selected),
                    child: Text(
                      t('اختيار التاريخ', 'Choose date'),
                      style: TextStyle(
                        fontFamily: font,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: MediaQuery.paddingOf(context).bottom),
            ],
          ),
        ),
      ),
    );
  }
}
