import 'package:flutter/material.dart';

import '../utils/extensions.dart';
import '../utils/formatters.dart';

class AppUserAvatar extends StatelessWidget {
  const AppUserAvatar({
    super.key,
    required this.nameOrEmail,
    this.avatarUrl,
    this.radius = 18,
    this.onTap,
    this.backgroundColor,
    this.foregroundColor,
  });

  final String nameOrEmail;
  final String? avatarUrl;
  final double radius;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textStyles = context.textStyles;
    final initials = Formatters.initialsFromName(nameOrEmail);
    final bgColor = backgroundColor ?? colorScheme.primaryContainer;
    final fgColor = foregroundColor ?? colorScheme.onPrimaryContainer;
    final trimmedUrl = avatarUrl?.trim() ?? '';
    final diameter = radius * 2;
    final cacheSize = (diameter * MediaQuery.devicePixelRatioOf(context)).round();

    Widget buildFallback() {
      return CircleAvatar(
        radius: radius,
        backgroundColor: bgColor,
        foregroundColor: fgColor,
        child: Text(
          initials,
          style: textStyles.labelMedium.copyWith(
            fontSize: radius * 0.72,
            fontWeight: FontWeight.w600,
            color: fgColor,
          ),
        ),
      );
    }

    final Widget avatar;
    if (trimmedUrl.isEmpty) {
      avatar = buildFallback();
    } else {
      avatar = SizedBox(
        width: diameter,
        height: diameter,
        child: ClipOval(
          child: Image.network(
            trimmedUrl,
            width: diameter,
            height: diameter,
            fit: BoxFit.cover,
            cacheWidth: cacheSize > 0 ? cacheSize : null,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) {
                return child;
              }
              return DecoratedBox(
                decoration: BoxDecoration(
                  color: bgColor,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: SizedBox(
                    width: radius * 0.7,
                    height: radius * 0.7,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: fgColor,
                    ),
                  ),
                ),
              );
            },
            errorBuilder: (_, _, _) => buildFallback(),
          ),
        ),
      );
    }

    if (onTap == null) {
      return avatar;
    }

    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: avatar,
    );
  }
}
