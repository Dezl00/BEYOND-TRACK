import 'package:flutter/material.dart';

final Set<int> swipeBackExcludedPointers = {};

class SwipeBackPageRoute<T> extends MaterialPageRoute<T> {
  SwipeBackPageRoute({required super.builder, super.settings});

  @override
  bool get opaque => false;
}

class DirectionalPageMotion extends PageTransitionsBuilder {
  const DirectionalPageMotion();
  @override
  Duration get transitionDuration => const Duration(milliseconds: 360);
  @override
  Duration get reverseTransitionDuration => transitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final direction = Directionality.of(context);
    final curve = CurveTween(curve: Curves.easeOutCubic);
    return _SwipeBack(
      enabled: route.navigator?.canPop() ?? false,
      onBack: () => route.navigator?.maybePop(),
      child: SlideTransition(
        textDirection: direction,
        position: animation
            .drive(curve)
            .drive(Tween(begin: const Offset(1, 0), end: Offset.zero)),
        child: SlideTransition(
          textDirection: direction,
          position: secondaryAnimation
              .drive(curve)
              .drive(Tween(begin: Offset.zero, end: const Offset(-1, 0))),
          child: child,
        ),
      ),
    );
  }
}

class _SwipeBack extends StatefulWidget {
  const _SwipeBack({
    required this.enabled,
    required this.onBack,
    required this.child,
  });
  final bool enabled;
  final VoidCallback onBack;
  final Widget child;

  @override
  State<_SwipeBack> createState() => _SwipeBackState();
}

class _SwipeBackState extends State<_SwipeBack> {
  Offset? start;
  double drag = 0;
  bool settling = false;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final width = MediaQuery.sizeOf(context).width;
    final sign = rtl ? -1.0 : 1.0;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (widget.enabled && !settling) {
          start = event.position;
          drag = 0;
        }
      },
      onPointerMove: (event) {
        if (start == null || swipeBackExcludedPointers.contains(event.pointer))
          return;
        drag = ((event.position.dx - start!.dx) * sign).clamp(0, width * .92);
        setState(() {});
      },
      onPointerUp: (event) {
        if (start == null) return;
        if (swipeBackExcludedPointers.contains(event.pointer)) {
          start = null;
          drag = 0;
          return;
        }
        if (drag > width * .28) {
          setState(() {
            drag = width;
            settling = true;
          });
          Future<void>.delayed(const Duration(milliseconds: 190), () {
            if (!mounted) return;
            widget.onBack();
          });
        } else {
          setState(() {
            drag = 0;
            settling = true;
          });
          Future<void>.delayed(const Duration(milliseconds: 220), () {
            if (mounted) setState(() => settling = false);
          });
        }
        start = null;
      },
      onPointerCancel: (_) {
        start = null;
        drag = 0;
      },
      child: AnimatedContainer(
        duration: start != null
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(sign * drag, 0, 0),
        child: widget.child,
      ),
    );
  }
}
