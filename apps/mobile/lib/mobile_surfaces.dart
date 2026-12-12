import 'dart:io' show Platform;
import 'dart:ui' show ImageFilter;
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'page_motion.dart';

const headerBadge = Color(0x2effffff);

Future<T?> showTrackSheet<T>(
  BuildContext context,
  Widget child, {
  double height = .70,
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
        maxHeight:
            ((MediaQuery.sizeOf(ctx).height -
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

class SkeletonCards extends StatefulWidget {
  const SkeletonCards({super.key, this.count = 4});
  final int count;
  @override
  State<SkeletonCards> createState() => _SkeletonCardsState();
}

class _SkeletonCardsState extends State<SkeletonCards>
    with SingleTickerProviderStateMixin {
  late final AnimationController motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  )..repeat(reverse: true);
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      motion.stop();
    } else if (!motion.isAnimating) {
      motion.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AnimatedBuilder(
      animation: motion,
      builder: (_, __) => Column(
        children: [
          for (var i = 0; i < widget.count; i++)
            Container(
              height: 72,
              margin: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: LinearGradient(
                  begin: Alignment(-1 + motion.value * 2, 0),
                  end: const Alignment(1, 1),
                  colors: [
                    Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: .035),
                    Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: .075),
                    Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: .035),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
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

class ControlGlass extends StatelessWidget {
  const ControlGlass({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ExcludeSemantics(
      child: IgnorePointer(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(100),
          child: Platform.isIOS
              ? UiKitView(
                  key: ValueKey(dark),
                  viewType: 'NativeGlassSurface',
                  creationParams: {'dark': dark},
                  creationParamsCodec: const StandardMessageCodec(),
                )
              : BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(100),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: dark
                            ? const [Color(0x30ffffff), Color(0x0fffffff)]
                            : const [Color(0xbaffffff), Color(0x38587569)],
                      ),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: dark ? .23 : .64),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _SlideToSendState extends State<SlideToSend>
    with SingleTickerProviderStateMixin {
  static const threshold = .80;
  static const handleSize = 48.0;
  static const inset = 5.0;
  double progress = 0;
  bool sending = false;
  bool dragging = false;
  late final AnimationController arrows = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1450),
  )..repeat();

  bool get available => !sending && !widget.busy;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      arrows.stop();
    } else if (!arrows.isAnimating) {
      arrows.repeat();
    }
  }

  @override
  void dispose() {
    arrows.dispose();
    super.dispose();
  }

  void reset() => setState(() {
    dragging = false;
    progress = 0;
  });

  @override
  void didUpdateWidget(SlideToSend oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.busy && dragging) {
      dragging = false;
      progress = 0;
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
    final dark = scheme.brightness == Brightness.dark;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final accent = dark ? const Color(0xff72e2ac) : const Color(0xff126746);
    final disabled = widget.busy && !sending;
    const labelInset = EdgeInsetsDirectional.fromSTEB(62, 10, 38, 10);
    return BackSwipeExclusion(
      child: Semantics(
        button: true,
        enabled: available,
        label: widget.label,
        excludeSemantics: true,
        onTap: available ? send : null,
        child: LayoutBuilder(
          builder: (context, box) {
            final travel = (box.maxWidth - handleSize - 2 * inset)
                .clamp(1.0, double.infinity)
                .toDouble();
            return TweenAnimationBuilder<double>(
              duration: dragging || reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 230),
              curve: Curves.easeOutCubic,
              tween: Tween(end: progress),
              builder: (context, position, _) => ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: handleSize + 2 * inset,
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Positioned.fill(child: ControlGlass()),
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(100),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ColoredBox(
                              color: accent.withValues(
                                alpha: disabled ? .03 : .08,
                              ),
                            ),
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: FractionallySizedBox(
                                widthFactor: position,
                                heightFactor: 1,
                                child: ColoredBox(
                                  color: accent.withValues(alpha: .20),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: labelInset,
                      child: Opacity(
                        opacity: (1 - position * 1.5)
                            .clamp(0.0, 1.0)
                            .toDouble(),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            widget.label,
                            maxLines: 1,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: disabled
                                      ? scheme.onSurfaceVariant
                                      : scheme.onSurface,
                                ),
                          ),
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      end: 13,
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: (1 - position * 1.5)
                              .clamp(0.0, 1.0)
                              .toDouble(),
                          child: AnimatedBuilder(
                            animation: arrows,
                            builder: (context, _) => Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (var index = 0; index < 2; index++)
                                  Transform.translate(
                                    offset: Offset(
                                      (rtl ? -1 : 1) * arrows.value * 3,
                                      0,
                                    ),
                                    child: Icon(
                                      rtl
                                          ? Icons.chevron_left_rounded
                                          : Icons.chevron_right_rounded,
                                      textDirection: TextDirection.ltr,
                                      size: 22,
                                      color: accent.withValues(
                                        alpha:
                                            MediaQuery.disableAnimationsOf(
                                              context,
                                            )
                                            ? .42
                                            : (.22 +
                                                      .40 *
                                                          ((arrows.value +
                                                                  index / 2) %
                                                              1))
                                                  .clamp(0.0, 1.0)
                                                  .toDouble(),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      start: inset + travel * position,
                      child: GestureDetector(
                        excludeFromSemantics: true,
                        onHorizontalDragStart: available
                            ? (_) => setState(() => dragging = true)
                            : null,
                        onHorizontalDragUpdate: available
                            ? (details) {
                                final next =
                                    (progress +
                                            details.delta.dx *
                                                (rtl ? -1 : 1) /
                                                travel)
                                        .clamp(0.0, 1.0)
                                        .toDouble();
                                if (progress < threshold && next >= threshold)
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
                        child: Container(
                          width: handleSize,
                          height: handleSize,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: disabled
                                  ? [scheme.outline, scheme.outline]
                                  : const [
                                      Color(0xff23916b),
                                      Color(0xff08563b),
                                    ],
                            ),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: .68),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: .16),
                                blurRadius: dragging ? 6 : 3,
                                offset: const Offset(0, 1),
                              ),
                            ],
                          ),
                          child: Center(
                            child: sending
                                ? (reduceMotion
                                      ? const Icon(
                                          Icons.more_horiz_rounded,
                                          color: Colors.white,
                                        )
                                      : const SizedBox.square(
                                          dimension: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.2,
                                            color: Colors.white,
                                          ),
                                        ))
                                : Icon(
                                    position >= threshold
                                        ? Icons.check_rounded
                                        : (rtl
                                              ? Icons
                                                    .keyboard_double_arrow_left_rounded
                                              : Icons
                                                    .keyboard_double_arrow_right_rounded),
                                    textDirection: TextDirection.ltr,
                                    color: Colors.white,
                                    size: 24,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
