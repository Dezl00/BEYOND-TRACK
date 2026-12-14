import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'page_motion.dart';

const headerBadge = Color(0x2effffff);

Future<T?> showTrackSheet<T>(
  BuildContext context,
  Widget child, {
  double height = .70,
  bool screenFraction = false,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: trackSurfaceColor(context),
  barrierColor: Colors.black.withValues(alpha: .32),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  clipBehavior: Clip.antiAlias,
  showDragHandle: false,
  builder: (ctx) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: screenFraction
            ? MediaQuery.sizeOf(ctx).height * height.clamp(0.0, .90)
            : ((MediaQuery.sizeOf(ctx).height -
                              MediaQuery.viewInsetsOf(ctx).bottom -
                              MediaQuery.paddingOf(ctx).top -
                              MediaQuery.paddingOf(ctx).bottom)
                          .clamp(0.0, double.infinity) *
                      height.clamp(0.0, .90))
                  .toDouble(),
      ),
      child: SafeArea(top: false, child: child),
    ),
  ),
);

Color trackSurfaceColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? Colors.black
    : Colors.white;

enum SkeletonLayout { request, detail, settings, options, table, form }

class SkeletonCards extends StatefulWidget {
  const SkeletonCards({
    super.key,
    this.count = 4,
    this.layout = SkeletonLayout.request,
  });
  final int count;
  final SkeletonLayout layout;
  @override
  State<SkeletonCards> createState() => _SkeletonCardsState();
}

class _SkeletonCardsState extends State<SkeletonCards>
    with SingleTickerProviderStateMixin {
  late final AnimationController sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2100),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled) {
      sweep.stop();
    } else if (!sweep.isAnimating) {
      sweep.repeat();
    }
  }

  @override
  void dispose() {
    sweep.dispose();
    super.dispose();
  }

  Widget shape(double width, double height, {bool outline = false}) =>
      Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: outline ? null : Colors.white,
          border: outline ? Border.all(color: Colors.white, width: 1.4) : null,
          borderRadius: BorderRadius.circular(height / 2),
        ),
      );
  Widget line(double fraction, {double height = 10}) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: FractionallySizedBox(
      widthFactor: fraction,
      child: shape(double.infinity, height),
    ),
  );
  Widget row(int i) {
    final layout = widget.layout;
    final detail = layout == SkeletonLayout.detail;
    final form = layout == SkeletonLayout.form;
    final option = layout == SkeletonLayout.options;
    final setting = layout == SkeletonLayout.settings;
    final table = layout == SkeletonLayout.table;
    final fraction = [.69, .48, .79, .58][i % 4];
    if (form)
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line(.30),
          const SizedBox(height: 12),
          Container(
            height: i == 0 ? 72 : 44,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 1.5),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: AlignmentDirectional.centerStart,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: line(fraction * .7),
          ),
        ],
      );
    if (table)
      return Row(
        children: [
          Expanded(flex: 2, child: line(fraction, height: 12)),
          Expanded(child: line(.65)),
          shape(34, 20),
          const SizedBox(width: 16),
          shape(18, 18, outline: true),
        ],
      );
    return Column(
      children: [
        Row(
          children: [
            if (!option && layout != SkeletonLayout.request) ...[
              shape(setting ? 32 : 38, setting ? 32 : 38),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                children: [
                  line(fraction, height: option ? 11 : 13),
                  if (!option) ...[
                    const SizedBox(height: 9),
                    line(.96 - fraction * .65, height: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (option)
              shape(20, 20, outline: true)
            else if (setting)
              shape(42, 25)
            else ...[
              shape(i.isEven ? 68 : 54, 24),
              if (!detail) ...[const SizedBox(width: 12), shape(8, 13)],
            ],
          ],
        ),
        if (detail) ...[
          const SizedBox(height: 20),
          line(.91),
          const SizedBox(height: 10),
          line(fraction),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = Theme.of(context).colorScheme;
    final base = Color.lerp(
      palette.surface,
      palette.primary,
      dark ? .12 : .035,
    )!;
    final glow = Color.lerp(
      palette.surface,
      palette.primary,
      dark ? .20 : .075,
    )!;
    final flat = [
      SkeletonLayout.table,
      SkeletonLayout.options,
      SkeletonLayout.form,
    ].contains(widget.layout);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: sweep,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < widget.count; i++)
                Container(
                  margin: EdgeInsets.symmetric(vertical: flat ? 3 : 6),
                  padding: EdgeInsets.symmetric(
                    horizontal: flat ? 6 : 16,
                    vertical: flat ? 12 : 16,
                  ),
                  decoration: flat
                      ? null
                      : BoxDecoration(
                          border: Border.all(color: Colors.white70),
                          borderRadius: BorderRadius.circular(18),
                        ),
                  child: row(i),
                ),
            ],
          ),
          builder: (context, child) {
            final center =
                (sweep.isAnimating ? sweep.value * 4 - 2 : 0.0) *
                (rtl ? -1 : 1);
            return ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (bounds) => LinearGradient(
                begin: Alignment(center - .95, -.12),
                end: Alignment(center + .95, .12),
                colors: [
                  base,
                  Color.lerp(base, glow, .28)!,
                  glow,
                  Color.lerp(base, glow, .28)!,
                  base,
                ],
                stops: const [0, .28, .5, .72, 1],
              ).createShader(bounds),
              child: child,
            );
          },
        ),
      ),
    );
  }
}

class SlideToSend extends StatefulWidget {
  const SlideToSend({
    super.key,
    required this.onSubmit,
    required this.label,
    this.busy = false,
  });
  final Future<void> Function() onSubmit;
  final String label;
  final bool busy;
  @override
  State<SlideToSend> createState() => _SlideToSendState();
}

class _SlideToSendState extends State<SlideToSend> {
  static const threshold = .8;
  double progress = 0;
  bool sending = false, dragging = false;
  bool get available => !sending && !widget.busy;
  @override
  void didUpdateWidget(SlideToSend old) {
    super.didUpdateWidget(old);
    if (widget.busy && !sending) {
      progress = 0;
      dragging = false;
    }
  }

  Future<void> send() async {
    if (!available) return;
    setState(() {
      sending = true;
      dragging = false;
      progress = 1;
    });
    try {
      await widget.onSubmit();
    } finally {
      if (mounted)
        setState(() {
          sending = false;
          progress = 0;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final scheme = Theme.of(context).colorScheme;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final accent = scheme.primary;
    return Center(
      heightFactor: 1,
      child: FractionallySizedBox(
        widthFactor: .93,
        child: BackSwipeExclusion(
          child: Semantics(
            button: true,
            enabled: available,
            label: widget.label,
            excludeSemantics: true,
            onTap: available ? send : null,
            child: LayoutBuilder(
              builder: (context, box) {
                final travel = (box.maxWidth - 54)
                    .clamp(1.0, double.infinity)
                    .toDouble();
                void reset() => setState(() {
                  dragging = false;
                  progress = 0;
                });
                return TweenAnimationBuilder<double>(
                  duration: dragging || reduce
                      ? Duration.zero
                      : const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  tween: Tween(end: progress),
                  builder: (context, p, _) {
                    final done = p >= threshold;
                    final offset = travel * p;
                    final blend = Curves.easeInOut.transform(
                      ((p - .36) / .28).clamp(0.0, 1.0).toDouble(),
                    );
                    return Container(
                      height: 54,
                      clipBehavior: Clip.antiAlias,
                      decoration: ShapeDecoration(
                        color: scheme.surface,
                        shape: StadiumBorder(
                          side: BorderSide(color: scheme.outlineVariant),
                        ),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          PositionedDirectional(
                            start: 0,
                            top: 0,
                            bottom: 0,
                            width: offset + 27,
                            child: ColoredBox(
                              color: accent.withValues(alpha: .13),
                            ),
                          ),
                          for (final behind in [
                            if (blend < 1) false,
                            if (blend > 0) true,
                          ])
                            PositionedDirectional(
                              key: ValueKey(behind),
                              start: behind ? 10 : offset + 54,
                              end: behind ? travel - offset + 54 : 10,
                              top: 6,
                              bottom: 6,
                              child: Opacity(
                                opacity: behind ? blend : 1 - blend,
                                child: Center(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: AnimatedSwitcher(
                                      duration: reduce
                                          ? Duration.zero
                                          : const Duration(milliseconds: 130),
                                      child: Text(
                                        sending
                                            ? (rtl
                                                  ? 'جارٍ التنفيذ…'
                                                  : 'Processing…')
                                            : done
                                            ? (rtl
                                                  ? 'أفلت للتأكيد'
                                                  : 'Release to confirm')
                                            : widget.label,
                                        key: ValueKey((sending, done)),
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: available || sending
                                              ? accent
                                              : scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          PositionedDirectional(
                            start: offset + 4,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onHorizontalDragStart: available
                                  ? (_) => setState(() {
                                      dragging = true;
                                      progress = p;
                                    })
                                  : null,
                              onHorizontalDragUpdate: available
                                  ? (d) {
                                      final next =
                                          (progress +
                                                  d.delta.dx *
                                                      (rtl ? -1 : 1) /
                                                      travel)
                                              .clamp(0.0, 1.0)
                                              .toDouble();
                                      if (progress < threshold &&
                                          next >= threshold)
                                        HapticFeedback.selectionClick();
                                      setState(() => progress = next);
                                    }
                                  : null,
                              onHorizontalDragCancel: reset,
                              onHorizontalDragEnd: available
                                  ? (_) {
                                      if (progress >= threshold) {
                                        send();
                                      } else {
                                        reset();
                                      }
                                    }
                                  : null,
                              child: CircleAvatar(
                                radius: 23,
                                backgroundColor: available || sending
                                    ? accent
                                    : scheme.surfaceContainerHighest,
                                foregroundColor: available || sending
                                    ? scheme.onPrimary
                                    : scheme.onSurfaceVariant,
                                child: sending
                                    ? SizedBox.square(
                                        dimension: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: scheme.onPrimary,
                                        ),
                                      )
                                    : Icon(
                                        done
                                            ? Icons.check_rounded
                                            : Icons.arrow_forward_rounded,
                                      ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
