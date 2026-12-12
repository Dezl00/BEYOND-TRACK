import 'package:flutter/material.dart';

class DirectionalPageMotion extends PageTransitionsBuilder {
  const DirectionalPageMotion();
  @override
  Duration get transitionDuration => const Duration(milliseconds: 205);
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
  double distance = 0;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (event) {
      start = event.position;
      distance = 0;
    },
    onPointerMove: (event) {
      if (start == null) return;
      distance = event.position.dx - start!.dx;
    },
    onPointerUp: (_) {
      final rtl = Directionality.of(context) == TextDirection.rtl;
      if (widget.enabled && (rtl ? distance < -80 : distance > 80))
        widget.onBack();
      start = null;
      distance = 0;
    },
    onPointerCancel: (_) {
      start = null;
      distance = 0;
    },
    child: widget.child,
  );
}
