import 'dart:ui' show ImageFilter;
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
            (MediaQuery.sizeOf(ctx).height * height.clamp(0.0, .70).toDouble() -
                    MediaQuery.viewInsetsOf(ctx).bottom)
                .clamp(0.0, double.infinity)
                .toDouble(),
      ),
      child: child,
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

class _SlideToSendState extends State<SlideToSend>
    with SingleTickerProviderStateMixin {
  double progress = 0;
  bool sending = false;
  bool dragging = false;
  late final AnimationController arrows = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1350),
  )..repeat();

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

  Future<void> send() async {
    if (sending || widget.busy) return;
    setState(() {
      dragging = false;
      sending = true;
      progress = 1;
    });
    try {
      await widget.onSubmit();
    } finally {
      if (mounted) {
        setState(() => sending = false);
        reset();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final dark = Theme.of(context).brightness == Brightness.dark;
    const blue = Color(0xff0759ea);
    final ink = Theme.of(context).colorScheme.onSurface;
    return Listener(
      onPointerDown: (event) => swipeBackExcludedPointers.add(event.pointer),
      onPointerUp: (event) => swipeBackExcludedPointers.remove(event.pointer),
      onPointerCancel: (event) =>
          swipeBackExcludedPointers.remove(event.pointer),
      child: Semantics(
        label: widget.label,
        button: true,
        onTap: widget.busy || sending ? null : send,
        child: LayoutBuilder(
          builder: (context, box) {
            final travel = (box.maxWidth - 64)
                .clamp(1.0, double.infinity)
                .toDouble();
            return ClipRRect(
              borderRadius: BorderRadius.circular(30),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Container(
                  height: 68,
                  decoration: BoxDecoration(
                    color: (dark ? Colors.white : blue).withValues(
                      alpha: dark ? .12 : .08,
                    ),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(
                      color: dark
                          ? Colors.white.withValues(alpha: .28)
                          : blue.withValues(alpha: .24),
                    ),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 180),
                        opacity: (1 - progress * 1.4).clamp(0.0, 1.0),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 68),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              widget.label,
                              maxLines: 1,
                              style: TextStyle(
                                color: ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                      PositionedDirectional(
                        end: 14,
                        child: AnimatedBuilder(
                          animation: arrows,
                          builder: (context, _) => Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < 3; i++)
                                Transform.translate(
                                  offset: Offset(
                                    (rtl ? -1 : 1) * arrows.value * 5,
                                    0,
                                  ),
                                  child: Icon(
                                    rtl
                                        ? Icons.chevron_left_rounded
                                        : Icons.chevron_right_rounded,
                                    size: 22,
                                    color: blue.withValues(
                                      alpha:
                                          (.28 +
                                                  .52 *
                                                      ((arrows.value + i / 3) %
                                                          1))
                                              .clamp(0.0, 1.0),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      AnimatedPositionedDirectional(
                        duration: dragging
                            ? Duration.zero
                            : const Duration(milliseconds: 440),
                        curve: dragging ? Curves.linear : Curves.elasticOut,
                        start: 4 + progress * travel,
                        child: GestureDetector(
                          onHorizontalDragStart: widget.busy || sending
                              ? null
                              : (_) => setState(() => dragging = true),
                          onHorizontalDragUpdate: widget.busy || sending
                              ? null
                              : (d) => setState(
                                  () => progress =
                                      (progress +
                                              d.delta.dx *
                                                  (rtl ? -1 : 1) /
                                                  travel)
                                          .clamp(0.0, 1.0),
                                ),
                          onHorizontalDragCancel: reset,
                          onHorizontalDragEnd: widget.busy || sending
                              ? null
                              : (_) {
                                  if (progress >= .80) {
                                    send();
                                  } else {
                                    reset();
                                  }
                                },
                          child: Container(
                            width: 58,
                            height: 58,
                            decoration: BoxDecoration(
                              color: blue,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: .42),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: blue.withValues(alpha: .28),
                                  blurRadius: 12,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Icon(
                              sending || widget.busy
                                  ? Icons.more_horiz
                                  : rtl
                                  ? Icons.arrow_back_rounded
                                  : Icons.arrow_forward_rounded,
                              textDirection: TextDirection.ltr,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
