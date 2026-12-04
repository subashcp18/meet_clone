import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';

CupertinoPage<T> cupertinoPage<T>(GoRouterState state, Widget child) {
  return CupertinoPage<T>(
    key: state.pageKey,
    child: child,
  );
}

CustomTransitionPage<T> fadePage<T>(
  GoRouterState state,
  Widget child, {
  Duration duration = const Duration(milliseconds: 250),
}) {
  return CustomTransitionPage<T>(
    key: state.pageKey,
    transitionDuration: duration,
    reverseTransitionDuration: duration,
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      return FadeTransition(
        opacity: CurvedAnimation(
          parent: animation,
          curve: Curves.easeOut,
        ),
        child: child,
      );
    },
  );
}
