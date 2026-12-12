import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Selects the platform route so iOS gets Flutter's coordinated, interactive
/// edge-swipe transition and Android keeps the app's directional slide.
PageRoute<T> trackPageRoute<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  RouteSettings? settings,
}) {
  if (Theme.of(context).platform == TargetPlatform.iOS) {
    return CupertinoPageRoute<T>(builder: builder, settings: settings);
  }
  return SwipeBackPageRoute<T>(builder: builder, settings: settings);
}

/// Compatibility wrapper for existing controls; the route gesture recognizer
/// now owns edge swipes, so controls no longer need pointer bookkeeping.
class BackSwipeExclusion extends StatelessWidget {
  const BackSwipeExclusion({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

class SwipeBackPageRoute<T> extends MaterialPageRoute<T> {
  SwipeBackPageRoute({required super.builder, super.settings});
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
    return SlideTransition(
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
    );
  }
}
