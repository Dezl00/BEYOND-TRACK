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

class SkeletonCards extends StatelessWidget {
  const SkeletonCards({super.key, this.count = 4});
  final int count;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Column(
      children: [
        for (var i = 0; i < count; i++)
          Container(
            height: 72,
            margin: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(18),
            ),
          ),
      ],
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
