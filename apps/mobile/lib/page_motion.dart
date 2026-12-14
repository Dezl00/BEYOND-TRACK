import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

// A popped sheet is still painting until its reverse transition finishes.
class GlassRouteObserver extends NavigatorObserver {
  Route<dynamic>? top;
  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    top = topRoute;
  }

  final exiting = <Route<dynamic>>{};
  final revision = ValueNotifier<int>(0);
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator != null) revision.value++;
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute == null || route is! TransitionRoute) return;
    exiting.add(route);
    revision.value++;
    route.completed.then((_) {
      if (exiting.remove(route) && navigator != null) revision.value++;
    });
  }
}

class GlassScope extends InheritedNotifier<ValueNotifier<int>> {
  GlassScope({required this.routes, required this.locked, required super.child})
    : super(notifier: routes.revision);
  final GlassRouteObserver routes;
  final bool locked;
  @override
  bool updateShouldNotify(GlassScope old) =>
      locked != old.locked || routes != old.routes;

  // Opaque pages cover their own navigator. Keep the root bar in its
  // original layout so it moves with the page during interactive returns.
  static bool navigationCovered(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<GlassScope>();
    if (scope == null) return ModalRoute.isCurrentOf(context) == false;
    bool overlay(Route<dynamic> route) => route is! PageRoute || !route.opaque;
    final top = scope.routes.top;
    return scope.locked ||
        (top != null && overlay(top)) ||
        scope.routes.exiting.any(overlay);
  }

  static bool visible(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<GlassScope>();
    final current = ModalRoute.isCurrentOf(context);
    return current != false &&
        scope?.locked != true &&
        (scope == null || scope.routes.exiting.isEmpty);
  }
}

PageRoute<T> trackPageRoute<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  RouteSettings? settings,
}) {
  if (Theme.of(context).platform == TargetPlatform.iOS) {
    return _InteractiveRoute<T>(builder: builder, settings: settings);
  }
  return MaterialPageRoute<T>(builder: builder, settings: settings);
}

// Exclude just the pointers originating on horizontal controls. Vertical
// scrolling, taps and accessibility actions still go to their usual owners.
class BackSwipeExclusion extends StatelessWidget {
  const BackSwipeExclusion({super.key, required this.child});
  final Widget child;
  static final _pointers = <int>{};
  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (e) => _pointers.add(e.pointer),
    onPointerCancel: (e) => _pointers.remove(e.pointer),
    onPointerUp: (e) => _pointers.remove(e.pointer),
    child: child,
  );
}

class _PageDrag extends HorizontalDragGestureRecognizer {
  static const edgeWidth = 48.0;
  late double Function() rightEdge;
  bool restrictToRight = false;
  @override
  bool isPointerAllowed(PointerEvent event) =>
      (!restrictToRight || event.localPosition.dx >= rightEdge() - edgeWidth) &&
      !BackSwipeExclusion._pointers.contains(event.pointer) &&
      super.isPointerAllowed(event);
}

class BackDrag extends StatefulWidget {
  const BackDrag({
    super.key,
    required this.child,
    required this.begin,
    required this.update,
    required this.finish,
  });
  final Widget child;
  final bool Function() begin;
  final ValueChanged<double> update;
  final ValueChanged<bool> finish;
  @override
  State<BackDrag> createState() => _BackDragState();
}

class _BackDragState extends State<BackDrag> {
  double signedDistance = 0, width = 1;
  bool dragging = false;
  void end(double? velocity) {
    if (!dragging) return;
    dragging = false;
    final speed = (velocity ?? 0) * signedDistance.sign / width;
    widget.finish(
      velocity != null &&
          (speed.abs() >= .9 ? speed > 0 : signedDistance.abs() >= .35),
    );
  }

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.translucent,
    excludeFromSemantics: true,
    gestures: {
      _PageDrag: GestureRecognizerFactoryWithHandlers<_PageDrag>(
        _PageDrag.new,
        (g) {
          g.rightEdge = () => context.size!.width;
          g
            ..restrictToRight = Theme.of(context).platform == TargetPlatform.iOS
            ..dragStartBehavior = DragStartBehavior.down
            ..onStart = (_) {
              width = context.size!.width;
              signedDistance = 0;
              dragging = width > 0 && widget.begin();
            }
            ..onUpdate = (d) {
              if (!dragging) return;
              final step = d.delta.dx / width;
              final next = signedDistance + step;
              signedDistance = next
                  .clamp(-.9999, g.restrictToRight ? 0.0 : .9999)
                  .toDouble();
              widget.update(signedDistance);
            }
            ..onCancel = () {
              end(null);
            }
            ..onEnd = (d) => end(d.primaryVelocity);
        },
      ),
    },
    child: widget.child,
  );
}

Duration settleDuration(double remaining) =>
    Duration(milliseconds: (135 + 165 * remaining).round());

// Both overlay entries read the same physical direction until the animation
// reaches its endpoint. Restoring normal push curves earlier causes a jump.
final _directions = Expando<ValueNotifier<double>>();
ValueNotifier<double> _direction(NavigatorState nav) =>
    _directions[nav] ??= ValueNotifier(0);

class InteractivePageMotion extends PageTransitionsBuilder {
  const InteractivePageMotion();
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final direction = _direction(route.navigator!);
    // Match the physical right-edge back gesture in both languages.
    const normal = -1.0;
    return AnimatedBuilder(
      animation: Listenable.merge([direction, animation, secondaryAnimation]),
      child: child,
      builder: (_, content) {
        final interactive = direction.value != 0;
        final sign = interactive ? direction.value : normal;
        double position(double t) =>
            interactive ? t : Curves.easeInOutCubic.transform(t);
        final offset =
            1 -
            position(animation.value) -
            .30 * position(secondaryAnimation.value);
        return FractionalTranslation(
          translation: Offset(sign * offset, 0),
          child: content,
        );
      },
    );
  }
}

class _InteractiveRoute<T> extends MaterialPageRoute<T> {
  _InteractiveRoute({required super.builder, super.settings})
    : super(allowSnapshotting: false);
  NavigatorState? owner;
  bool begin() {
    if (!isCurrent ||
        isFirst ||
        willHandlePopInternally ||
        !animation!.isCompleted ||
        !secondaryAnimation!.isDismissed ||
        navigator!.userGestureInProgress)
      return false;
    owner = navigator!;
    owner!.didStartUserGesture();
    return true;
  }

  void update(double dx) {
    if (!isCurrent || owner == null) return;
    if (dx != 0) _direction(owner!).value = dx.sign;
    controller!.value = 1 - dx.abs();
  }

  void stop() {
    final nav = owner;
    owner = null;
    if (nav == null || !nav.mounted) return;
    _direction(nav).value = 0;
    nav.didStopUserGesture();
  }

  Future<void> finish(bool commit) async {
    final nav = owner;
    if (nav == null) return;
    final move = controller!;
    final blocked = popDisposition != RoutePopDisposition.pop;
    final pop = commit && isCurrent && !blocked;
    try {
      if (pop) {
        nav.pop<T>();
        if (move.isAnimating)
          await move
              .animateBack(
                0,
                duration: settleDuration(move.value),
                curve: Curves.easeOutCubic,
              )
              .orCancel;
      } else if (isActive) {
        await move
            .animateTo(
              1,
              duration: settleDuration(1 - move.value),
              curve: Curves.easeOutCubic,
            )
            .orCancel;
      }
    } on TickerCanceled {
      return;
    } finally {
      stop();
    }
    if (commit && blocked && isCurrent && nav.mounted) await nav.maybePop();
  }

  @override
  void dispose() {
    if (owner != null)
      WidgetsBinding.instance.addPostFrameCallback((_) => stop());
    super.dispose();
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return const InteractivePageMotion().buildTransitions(
      this,
      context,
      animation,
      secondaryAnimation,
      BackDrag(begin: begin, update: update, finish: finish, child: child),
    );
  }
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
