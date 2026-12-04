import 'package:flutter/widgets.dart';

VoidCallback runAfterRouteTransition(
  BuildContext context,
  VoidCallback onCompleted,
) {
  var cancelled = false;
  final animation = ModalRoute.of(context)?.animation;

  void invokeSafely() {
    if (!cancelled) {
      cancelled = true;
      onCompleted();
    }
  }

  if (animation == null || animation.status == AnimationStatus.completed) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      invokeSafely();
    });
    return () {
      cancelled = true;
    };
  }

  void statusListener(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      animation.removeStatusListener(statusListener);
      invokeSafely();
    }
  }

  animation.addStatusListener(statusListener);
  return () {
    cancelled = true;
    animation.removeStatusListener(statusListener);
  };
}
