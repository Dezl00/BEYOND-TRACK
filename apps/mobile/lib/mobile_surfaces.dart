import 'package:flutter/material.dart';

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
        maxHeight: (MediaQuery.sizeOf(ctx).height * height.clamp(0.0, .70).toDouble() - MediaQuery.viewInsetsOf(ctx).bottom).clamp(0.0, double.infinity).toDouble(),
      ),
      child: child,
    ),
  ),
);

Color trackSurfaceColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white;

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

class _SlideToSendState extends State<SlideToSend> {
  double progress = 0;
  bool sending = false;
  Future<void> send() async {
    if (sending || widget.busy) return;
    setState(() => sending = true);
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
    return Semantics(
      label: widget.label,
      button: true,
      onTap: widget.busy || sending ? null : send,
      child: LayoutBuilder(
        builder: (context, box) {
          final travel = (box.maxWidth - 64).clamp(1.0, double.infinity);
          return Container(
            height: 60,
            decoration: BoxDecoration(
              color: const Color(0xffe8f0ff),
              borderRadius: BorderRadius.circular(30),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Opacity(
                  opacity: (1 - progress).clamp(0.0, 1.0),
                  child: Text(
                    widget.label,
                    style: const TextStyle(
                      color: Color(0xff0759ea),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                PositionedDirectional(
                  end: 18,
                  child: Icon(
                    rtl
                        ? Icons.keyboard_double_arrow_left
                        : Icons.keyboard_double_arrow_right,
                    color: const Color(0x550759ea),
                  ),
                ),
                PositionedDirectional(
                  start: 4 + progress * travel,
                  child: GestureDetector(
                    onHorizontalDragUpdate: widget.busy || sending
                        ? null
                        : (d) => setState(
                            () => progress =
                                (progress +
                                        d.delta.dx * (rtl ? -1 : 1) / travel)
                                    .clamp(0.0, 1.0),
                          ),
                    onHorizontalDragCancel: () => setState(() => progress = 0),
                    onHorizontalDragEnd: widget.busy || sending
                        ? null
                        : (_) {
                            if (progress >= .92) {
                              send();
                            } else {
                              setState(() => progress = 0);
                            }
                          },
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: const BoxDecoration(
                        color: Color(0xff0759ea),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        sending || widget.busy
                            ? Icons.more_horiz
                            : rtl
                            ? Icons.arrow_back_rounded
                            : Icons.arrow_forward_rounded,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
