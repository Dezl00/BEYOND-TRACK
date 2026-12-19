import 'dart:ui' show ImageFilter;
import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'page_motion.dart';
import 'section_labels.dart';

export 'mobile_surfaces.dart';

const trackBlue = Color(0xff0759ea);
const trackGreen = Color(0xff198451);

class GlassSwitch extends StatefulWidget {
  const GlassSwitch({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  State<GlassSwitch> createState() => _GlassSwitchState();
}

class _GlassSwitchState extends State<GlassSwitch> {
  MethodChannel? channel;
  Map<String, bool> get config => {
    'value': widget.value,
    'enabled': widget.onChanged != null,
    'dark': Theme.of(context).brightness == Brightness.dark,
    'rtl': Directionality.of(context) == TextDirection.rtl,
  };

  @override
  void didUpdateWidget(GlassSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value ||
        (oldWidget.onChanged == null) != (widget.onChanged == null)) {
      channel?.invokeMethod<void>('update', config);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    channel?.invokeMethod<void>('update', config);
  }

  @override
  void dispose() {
    channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEnabled = widget.onChanged != null;
    final nativeIOS = defaultTargetPlatform == TargetPlatform.iOS;
    return BackSwipeExclusion(
      child: SizedBox(
        width: 68,
        height: 48,
        child: nativeIOS
            ? Semantics(
                toggled: widget.value,
                enabled: isEnabled,
                onTap: isEnabled
                    ? () => widget.onChanged!(!widget.value)
                    : null,
                excludeSemantics: true,
                child: ClipRect(
                  child: UiKitView(
                    viewType: 'NativeGlassSwitch',
                    creationParams: config,
                    creationParamsCodec: const StandardMessageCodec(),
                    onPlatformViewCreated: (id) {
                      if (!mounted) return;
                      final bridge = MethodChannel('NativeGlassControl_$id');
                      channel = bridge;
                      bridge.setMethodCallHandler((call) async {
                        if (mounted && call.method == 'changed') {
                          widget.onChanged?.call(call.arguments as bool);
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted)
                              bridge.invokeMethod<void>('update', config);
                          });
                          WidgetsBinding.instance.scheduleFrame();
                        }
                      });
                      bridge.invokeMethod<void>('update', config);
                    },
                  ),
                ),
              )
            : Center(
                child: CupertinoSwitch(
                  value: widget.value,
                  onChanged: widget.onChanged,
                ),
              ),
      ),
    );
  }
}

class GlassSwitchListTile extends StatelessWidget {
  const GlassSwitchListTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
  });
  final Widget title;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: ListTile(
      title: title,
      enabled: onChanged != null,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      trailing: GlassSwitch(value: value, onChanged: onChanged),
    ),
  );
}

class GlassCapsule extends StatelessWidget {
  const GlassCapsule({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: const ShapeDecoration(
        shape: StadiumBorder(),
        shadows: [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 14,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(40),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Material(
            shape: StadiumBorder(
              side: BorderSide(
                color: colors.onSurface.withValues(alpha: .12),
                width: .7,
              ),
            ),
            color: colors.surface.withValues(alpha: .78),
            child: child,
          ),
        ),
      ),
    );
  }
}

class GlassHeaderButton extends StatefulWidget {
  const GlassHeaderButton({
    super.key,
    required this.symbol,
    required this.onPressed,
    required this.width,
    this.title,
    this.semanticLabel,
    this.height = 40,
  });
  final String symbol;
  final String? title;
  final String? semanticLabel;
  final VoidCallback? onPressed;
  final double width, height;

  @override
  State<GlassHeaderButton> createState() => _GlassHeaderButtonState();
}

class _GlassHeaderButtonState extends State<GlassHeaderButton> {
  MethodChannel? channel;

  Map<String, Object?> get config => {
    'symbol': widget.symbol,
    'title': widget.title ?? '',
    'accessibilityLabel': widget.semanticLabel ?? widget.title ?? widget.symbol,
    'enabled': widget.onPressed != null,
    'dark': Theme.of(context).brightness == Brightness.dark,
    'rtl': Directionality.of(context) == TextDirection.rtl,
  };

  @override
  void didUpdateWidget(GlassHeaderButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    channel?.invokeMethod('update', config);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    channel?.invokeMethod('update', config);
  }

  @override
  void dispose() {
    channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.semanticLabel ?? widget.title ?? widget.symbol,
    button: true,
    enabled: widget.onPressed != null,
    excludeSemantics: true,
    onTap: widget.onPressed,
    child: SizedBox(
      width: widget.width,
      height: widget.height,
      child: defaultTargetPlatform == TargetPlatform.iOS
          ? UiKitView(
              viewType: 'NativeGlassAction',
              creationParams: config,
              creationParamsCodec: const StandardMessageCodec(),
              onPlatformViewCreated: (id) {
                if (!mounted) return;
                channel = MethodChannel('NativeGlassControl_$id');
                channel!.invokeMethod('update', config);
                channel!.setMethodCallHandler((call) async {
                  if (call.method == 'pressed') widget.onPressed?.call();
                });
              },
            )
          : widget.symbol == 'plus' && widget.title == null
          ? GlassCapsule(
              child: IconButton(
                onPressed: widget.onPressed,
                icon: const Icon(CupertinoIcons.plus, size: 26),
                color: Theme.of(context).colorScheme.onSurface,
              ),
            )
          : TextButton(
              onPressed: widget.onPressed,
              style: TextButton.styleFrom(
                backgroundColor: const Color(0x2effffff),
                foregroundColor: Colors.white,
              ),
              child: widget.title == null
                  ? const Icon(Icons.notifications_none_rounded)
                  : Text(
                      widget.title!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
            ),
    ),
  );
}

Color trackSurface(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? Theme.of(context).colorScheme.surface
    : Colors.white;

String latinDigits(String value) =>
    value.replaceAllMapped(RegExp('[٠-٩۰-۹]'), (match) {
      final code = match.group(0)!.codeUnitAt(0);
      return String.fromCharCode(
        code >= 0x06f0 ? code - 0x06f0 + 0x30 : code - 0x0660 + 0x30,
      );
    });

String quantityText(dynamic value) {
  final text = latinDigits(value?.toString() ?? '');
  return text.contains('.') && RegExp(r'^\d+\.\d+$').hasMatch(text)
      ? text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
      : text;
}

String displayDate(BuildContext context, dynamic value, {bool time = false}) {
  final raw = value?.toString() ?? '';
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return '—';
  final date = raw.length == 10
      ? parsed
      : parsed.toUtc().add(const Duration(hours: 3));
  final format = MaterialLocalizations.of(context);
  final day = format.formatCompactDate(date);
  return latinDigits(
    time
        ? '$day · ${format.formatTimeOfDay(TimeOfDay.fromDateTime(date))}'
        : day,
  );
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
          key: ObjectKey(entry),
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
      TrackToastTone.error =>
        dark
            ? (
                const Color(0xff421c20),
                const Color(0xffffb8b8),
                Icons.error_outline_rounded,
              )
            : (
                const Color(0xffffe9e9),
                const Color(0xffa92828),
                Icons.error_outline_rounded,
              ),
      TrackToastTone.success =>
        dark
            ? (
                const Color(0xff193b25),
                const Color(0xffa7e6b2),
                Icons.check_circle_outline_rounded,
              )
            : (
                const Color(0xffe8f6eb),
                const Color(0xff205f32),
                Icons.check_circle_outline_rounded,
              ),
      TrackToastTone.info =>
        dark
            ? (
                const Color(0xff1c304b),
                const Color(0xffb9d4ff),
                Icons.notifications_none_rounded,
              )
            : (
                const Color(0xffeaf2ff),
                const Color(0xff2858a5),
                Icons.notifications_none_rounded,
              ),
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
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
                                    style: TextStyle(
                                      color: foreground,
                                      fontFamily: font,
                                      fontSize: 13,
                                      height: 1.3,
                                    ),
                                  )
                                : Text(
                                    widget.message,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: foreground,
                                      fontFamily: font,
                                      fontSize: 13,
                                      height: 1.3,
                                    ),
                                  ),
                          ),
                          if (widget.actionLabel != null &&
                              widget.onAction != null) ...[
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: () {
                                widget.onAction!();
                                _dismiss();
                              },
                              style: TextButton.styleFrom(
                                foregroundColor: foreground,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 5,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                widget.actionLabel!,
                                style: TextStyle(
                                  fontFamily: font,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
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

const filterHeight = 44.0;
const filterGap = 8.0;

InputDecoration searchDecoration(BuildContext context, String hint) {
  final scheme = Theme.of(context).colorScheme;
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: BorderSide(color: scheme.outlineVariant),
  );
  return InputDecoration(
    hintText: hint,
    filled: false,
    isDense: true,
    constraints: const BoxConstraints.tightFor(height: filterHeight),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
    prefixIconConstraints: const BoxConstraints(
      minWidth: 38,
      minHeight: filterHeight,
    ),
    prefixIcon: const Icon(Icons.search_rounded, size: 18),
    border: border,
    enabledBorder: border,
    focusedBorder: border.copyWith(
      borderSide: BorderSide(color: scheme.primary),
    ),
  );
}

class LiveSearch extends StatefulWidget {
  const LiveSearch({
    super.key,
    required this.label,
    required this.changed,
    this.initialQuery = '',
    this.typed,
  });
  final String initialQuery;
  final String label;
  final ValueChanged<String> changed;
  final ValueChanged<String>? typed;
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
      textAlignVertical: TextAlignVertical.center,
      style: TextStyle(fontSize: 13, fontFamily: font),
      textInputAction: TextInputAction.search,
      onChanged: (v) {
        timer?.cancel();
        widget.typed?.call(v.trim());
        timer = Timer(
          const Duration(milliseconds: 180),
          () => widget.changed(v.trim()),
        );
      },
      decoration: searchDecoration(context, widget.label),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(
    this.status,
    this.arabic, {
    super.key,
    this.compact = false,
    this.uniform = false,
  });
  final int? status;
  final bool arabic, compact, uniform;
  List<String> get shortLabels => arabic
      ? const [
          'مسودة',
          'مراجعة فنية',
          'قيد المشتريات',
          'بانتظار الاستلام',
          'استلام جزئي',
          'بانتظار الإغلاق',
          'مغلق',
          'مرفوض',
          'ملغى',
          'مراجعة مالية',
          'اعتماد التسعير',
          'بانتظار الدفع',
          'اعتماد الإنشاءات',
          'تعليق الإنشاءات',
          'معاد للتعديل',
          'اعتماد المشاريع',
          'بانتظار الفاتورة',
        ]
      : const [
          'Draft',
          'Technical review',
          'In procurement',
          'Awaiting receipt',
          'Partial receipt',
          'Awaiting closure',
          'Closed',
          'Rejected',
          'Cancelled',
          'Finance review',
          'Quote approval',
          'Awaiting payment',
          'Construction approval',
          'Construction hold',
          'Needs revision',
          'Projects approval',
          'Awaiting invoice',
        ];

  static const _labelStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
  );
  static final _widths =
      <(bool, TextStyle, TextScaler, TextDirection), double>{};
  double labelWidth(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(_labelStyle);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    return _widths.putIfAbsent((arabic, style, scaler, direction), () {
      final painter = TextPainter(textDirection: direction, textScaler: scaler);
      double width = 0;
      for (final label in shortLabels) {
        painter.text = TextSpan(text: label, style: style);
        painter.layout();
        if (painter.width > width) width = painter.width;
      }
      painter.dispose();
      return width.ceilToDouble();
    });
  }

  @override
  Widget build(BuildContext context) {
    final labels = arabic ? statusesArabic : statusesEnglish;
    final label = status != null && status! >= 0 && status! < labels.length
        ? labels[status!]
        : '—';
    final (bg, fg, icon) = switch (status) {
      0 => (0xffeeeeef, 0xff484d55, Icons.radio_button_unchecked_rounded),
      1 ||
      10 ||
      12 ||
      13 ||
      15 => (0xffd9effb, 0xff0876bd, Icons.warning_rounded),
      2 || 4 || 14 => (0xfff0dafa, 0xff8c12b5, Icons.donut_large_rounded),
      3 || 9 || 11 || 16 => (0xffffe6c5, 0xffc96b00, Icons.schedule_rounded),
      5 || 6 => (0xffd9f5df, 0xff159447, Icons.check_circle_rounded),
      7 || 8 => (0xffffdcdc, 0xffd93636, Icons.cancel_rounded),
      _ => (0xffeeeeef, 0xff484d55, Icons.radio_button_unchecked_rounded),
    };
    final dark = Theme.of(context).brightness == Brightness.dark;
    final neutral = icon == Icons.radio_button_unchecked_rounded;
    final scheme = Theme.of(context).colorScheme;
    final background = neutral ? scheme.surfaceContainerLow : Color(bg);
    final foreground = neutral ? scheme.onSurface : Color(fg);
    return Tooltip(
      message: label,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: uniform ? 4 : 10,
          vertical: 7,
        ),
        decoration: BoxDecoration(
          color: dark && !neutral
              ? foreground.withValues(alpha: .18)
              : background,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: compact && !uniform
              ? MainAxisSize.max
              : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: foreground, size: compact ? 15 : 17),
            const SizedBox(width: 5),
            uniform
                ? SizedBox(
                    width: labelWidth(context),
                    child: Text(
                      status != null &&
                              status! >= 0 &&
                              status! < shortLabels.length
                          ? shortLabels[status!]
                          : label,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      style: _labelStyle.copyWith(
                        color: dark
                            ? Color.lerp(foreground, Colors.white, .5)
                            : foreground,
                      ),
                    ),
                  )
                : compact
                ? Expanded(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: dark
                            ? Color.lerp(foreground, Colors.white, .38)
                            : foreground,
                        fontSize: 11,
                        height: 1.18,
                        fontWeight: FontWeight.w600,
                        fontFamily: arabic
                            ? 'IBM Plex Sans Arabic'
                            : 'IBM Plex Sans',
                      ),
                    ),
                  )
                : Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: dark
                          ? Color.lerp(foreground, Colors.white, .38)
                          : foreground,
                      fontSize: 11,
                      height: 1.18,
                      fontWeight: FontWeight.w600,
                      fontFamily: arabic
                          ? 'IBM Plex Sans Arabic'
                          : 'IBM Plex Sans',
                    ),
                  ),
          ],
        ),
      ),
    );
  }
}

class StatusTabs extends StatefulWidget {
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
  State<StatusTabs> createState() => _StatusTabsState();
}

class _StatusTabsState extends State<StatusTabs> {
  final keys = <String, GlobalKey>{};
  String keyFor(int? value) => value == null ? 'all' : 'status:$value';

  @override
  void didUpdateWidget(StatusTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final active = keys[keyFor(widget.value)]?.currentContext;
        if (active != null && mounted) {
          Scrollable.ensureVisible(
            active,
            alignment: 0,
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeInOutCubic,
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).colorScheme;
    final font = widget.arabic ? 'IBM Plex Sans Arabic' : 'IBM Plex Sans';
    return BackSwipeExclusion(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final id in <int?>[null, ...widget.statuses])
              Padding(
                key: keys.putIfAbsent(keyFor(id), () => GlobalKey()),
                padding: const EdgeInsetsDirectional.only(end: 7),
                child: Builder(
                  builder: (context) {
                    final selected = widget.value == id;
                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => widget.changed(id),
                        child: AnimatedContainer(
                          height: filterHeight,
                          alignment: Alignment.center,
                          duration: const Duration(milliseconds: 190),
                          curve: Curves.easeOutCubic,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 0,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? trackBlue
                                : palette.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: selected
                                  ? trackBlue
                                  : palette.outlineVariant,
                              width: selected ? 1 : .8,
                            ),
                          ),
                          child: Text(
                            id == null
                                ? (widget.arabic ? 'الكل' : 'All')
                                : (widget.arabic
                                      ? statusesArabic
                                      : statusesEnglish)[id],
                            style: TextStyle(
                              fontFamily: font,
                              fontSize: 12,
                              height: 1.2,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: selected
                                  ? Colors.white
                                  : palette.onSurface,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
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
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => open(item['id']),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
              decoration: BoxDecoration(
                border: Border.all(color: scheme.outlineVariant),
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
                          latinDigits(item['number'].toString()),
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
                      child: StatusBadge(item['status'], arabic, compact: true),
                    ),
                  ),
                  SizedBox(
                    width: 16,
                    child: Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 11,
                      color: color.withValues(alpha: .48),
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
                  child: Center(
                    child: columnLabel(arabic ? 'التاريخ' : 'Date'),
                  ),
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
  late DateTime selected = _bounded(widget.initialDate);
  late final dayWheel = FixedExtentScrollController(
    initialItem: selected.day - _firstDay(selected.year, selected.month),
  );
  late final monthWheel = FixedExtentScrollController(
    initialItem: selected.month - _firstMonth(selected.year),
  );
  late final yearWheel = FixedExtentScrollController(
    initialItem: selected.year - widget.firstDate.year,
  );
  String get font => widget.arabic ? 'IBM Plex Sans Arabic' : 'IBM Plex Sans';
  String t(String ar, String en) => widget.arabic ? ar : en;

  DateTime _bounded(DateTime date) {
    if (date.isBefore(widget.firstDate)) return widget.firstDate;
    if (date.isAfter(widget.lastDate)) return widget.lastDate;
    return date;
  }

  int _firstMonth(int year) =>
      year == widget.firstDate.year ? widget.firstDate.month : 1;
  int _lastMonth(int year) =>
      year == widget.lastDate.year ? widget.lastDate.month : 12;
  int _firstDay(int year, int month) =>
      year == widget.firstDate.year && month == widget.firstDate.month
      ? widget.firstDate.day
      : 1;
  int _lastDay(int year, int month) =>
      year == widget.lastDate.year && month == widget.lastDate.month
      ? widget.lastDate.day
      : DateTime(year, month + 1, 0).day;

  void _changeDate({int? year, int? month, int? day}) {
    final nextYear = (year ?? selected.year)
        .clamp(widget.firstDate.year, widget.lastDate.year)
        .toInt();
    final nextMonth = (month ?? selected.month)
        .clamp(_firstMonth(nextYear), _lastMonth(nextYear))
        .toInt();
    final nextDay = (day ?? selected.day)
        .clamp(_firstDay(nextYear, nextMonth), _lastDay(nextYear, nextMonth))
        .toInt();
    final next = DateTime(nextYear, nextMonth, nextDay);
    setState(() => selected = next);
    if (day == null)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || selected != next) return;
        final index = selected.day - _firstDay(selected.year, selected.month);
        if (dayWheel.hasClients && dayWheel.selectedItem != index)
          dayWheel.jumpToItem(index);
        if (year != null && monthWheel.hasClients) {
          final m = selected.month - _firstMonth(selected.year);
          if (monthWheel.selectedItem != m) monthWheel.jumpToItem(m);
        }
      });
  }

  String _monthName(int month) {
    final year = selected.year;
    final formatted = latinDigits(
      MaterialLocalizations.of(context).formatMonthYear(DateTime(year, month)),
    );
    return formatted
        .replaceAll(year.toString(), '')
        .replaceAll(RegExp(r'[\s,/،–-]+'), ' ')
        .trim();
  }

  Widget _wheel(
    BuildContext context, {
    required FixedExtentScrollController controller,
    required int count,
    required String Function(int index) label,
    required ValueChanged<int> changed,
  }) {
    final color = Theme.of(context).colorScheme.onSurface;
    return Expanded(
      flex: controller == monthWheel ? 5 : 3,
      child: CupertinoPicker(
        scrollController: controller,
        itemExtent: MediaQuery.textScalerOf(
          context,
        ).scale(25).clamp(42.0, 70.0).toDouble(),
        useMagnifier: true,
        magnification: 1.08,
        onSelectedItemChanged: changed,
        children: [
          for (var index = 0; index < count; index++)
            Center(
              child: Text(
                latinDigits(label(index)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontFamily: font,
                  fontSize: 17,
                  height: 1.2,
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    dayWheel.dispose();
    monthWheel.dispose();
    yearWheel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateLabel = latinDigits(
      MaterialLocalizations.of(context).formatMediumDate(selected),
    );
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      child: Material(
        color: trackSurface(context),
        child: SizedBox(
          height: (390 + MediaQuery.paddingOf(context).bottom)
              .clamp(0.0, MediaQuery.sizeOf(context).height * .70)
              .toDouble(),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLow,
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
                child: Directionality(
                  textDirection: widget.arabic
                      ? TextDirection.rtl
                      : TextDirection.ltr,
                  child: Row(
                    children: [
                      if (widget.arabic) ...[
                        _wheel(
                          context,
                          controller: dayWheel,
                          count:
                              _lastDay(selected.year, selected.month) -
                              _firstDay(selected.year, selected.month) +
                              1,
                          label: (index) =>
                              '${_firstDay(selected.year, selected.month) + index}',
                          changed: (index) => _changeDate(
                            day:
                                _firstDay(selected.year, selected.month) +
                                index,
                          ),
                        ),
                        _wheel(
                          context,
                          controller: monthWheel,
                          count:
                              _lastMonth(selected.year) -
                              _firstMonth(selected.year) +
                              1,
                          label: (index) =>
                              _monthName(_firstMonth(selected.year) + index),
                          changed: (index) => _changeDate(
                            month: _firstMonth(selected.year) + index,
                          ),
                        ),
                      ] else ...[
                        _wheel(
                          context,
                          controller: monthWheel,
                          count:
                              _lastMonth(selected.year) -
                              _firstMonth(selected.year) +
                              1,
                          label: (index) =>
                              _monthName(_firstMonth(selected.year) + index),
                          changed: (index) => _changeDate(
                            month: _firstMonth(selected.year) + index,
                          ),
                        ),
                        _wheel(
                          context,
                          controller: dayWheel,
                          count:
                              _lastDay(selected.year, selected.month) -
                              _firstDay(selected.year, selected.month) +
                              1,
                          label: (index) =>
                              '${_firstDay(selected.year, selected.month) + index}',
                          changed: (index) => _changeDate(
                            day:
                                _firstDay(selected.year, selected.month) +
                                index,
                          ),
                        ),
                      ],
                      _wheel(
                        context,
                        controller: yearWheel,
                        count: widget.lastDate.year - widget.firstDate.year + 1,
                        label: (index) => '${widget.firstDate.year + index}',
                        changed: (index) =>
                            _changeDate(year: widget.firstDate.year + index),
                      ),
                    ],
                  ),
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
