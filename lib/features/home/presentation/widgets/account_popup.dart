import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/route_names.dart';
import '../../../../core/utils/extensions.dart';
import '../../../../core/widgets/app_user_avatar.dart';
import '../../../auth/providers/auth_provider.dart';

class AccountPopup extends ConsumerStatefulWidget {
  const AccountPopup({super.key});

  static Future<void> show(BuildContext context) {
    unawaited(HapticFeedback.selectionClick());
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Account',
      barrierColor: Colors.black.withValues(alpha: 0.4),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, _, _) => const AccountPopup(),
      transitionBuilder: (dialogContext, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: const Interval(
            60 / 220,
            1.0,
            curve: Curves.easeInCubic,
          ),
        );
        return ScaleTransition(
          scale: Tween<double>(begin: 0.9, end: 1.0).animate(curved),
          alignment: Alignment.topRight,
          child: FadeTransition(
            opacity: curved,
            child: child,
          ),
        );
      },
    );
  }

  @override
  ConsumerState<AccountPopup> createState() => _AccountPopupState();
}

class _AccountPopupState extends ConsumerState<AccountPopup> {
  bool _isSigningOut = false;

  void _openSettings() {
    if (_isSigningOut) {
      return;
    }
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    router.pushNamed(RouteNames.settings);
  }

  Future<void> _signOut() async {
    if (_isSigningOut) {
      return;
    }
    setState(() {
      _isSigningOut = true;
    });

    final result = await ref
        .read(authControllerProvider.notifier)
        .signOut(
          beforeRedirect: () {
            if (mounted && Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          },
        );

    if (!mounted) {
      return;
    }

    result.when(
      success: (_) {},
      failure: (exception) {
        setState(() {
          _isSigningOut = false;
        });
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(exception.message)));
      },
    );
  }

  String _firstName(String fullName, String email) {
    final trimmed = fullName.trim();
    if (trimmed.isNotEmpty) {
      return trimmed.split(RegExp(r'\s+')).first;
    }
    final prefix = email.split('@').first.trim();
    return prefix.isNotEmpty ? prefix : 'there';
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).asData?.value;
    final colors = context.colors;
    final colorScheme = context.colorScheme;
    final textStyles = context.textStyles;

    final safePadding = MediaQuery.paddingOf(context);
    final screenSize = MediaQuery.sizeOf(context);
    final cardWidth = math.min(
      340.0,
      math.max(200.0, screenSize.width - safePadding.horizontal - 32.0),
    );
    final maxCardHeight = math.max(
      180.0,
      screenSize.height -
          safePadding.top -
          safePadding.bottom -
          kToolbarHeight -
          20.0,
    );

    final email = user?.email?.trim() ?? '';
    final fullName = user?.displayName.trim() ?? '';
    final firstName = _firstName(fullName, email);
    final avatarSeed = fullName.isNotEmpty
        ? fullName
        : (email.isNotEmpty ? email : 'User');
    final showFullNameSubtitle = fullName.isNotEmpty && fullName != firstName;

    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          safePadding.left + 16,
          safePadding.top + kToolbarHeight + 4,
          safePadding.right + 16,
          safePadding.bottom + 16,
        ),
        child: Align(
          alignment: Alignment.topRight,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: cardWidth,
              maxHeight: maxCardHeight,
            ),
            child: Material(
              color: colorScheme.surfaceContainerHigh,
              elevation: 8,
              shadowColor: Colors.black.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(28),
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        const SizedBox(width: 40),
                        Expanded(
                          child: Text(
                            email.isNotEmpty ? email : avatarSeed,
                            style: textStyles.bodySmall,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        SizedBox(
                          width: 40,
                          height: 40,
                          child: IconButton(
                            onPressed: _isSigningOut
                                ? null
                                : () => Navigator.of(context).pop(),
                            tooltip: 'Close',
                            icon: const Icon(Icons.close_rounded, size: 20),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: colors.primary.withValues(alpha: 0.45),
                          width: 2,
                        ),
                      ),
                      child: AppUserAvatar(
                        nameOrEmail: avatarSeed,
                        avatarUrl: user?.avatarUrl,
                        radius: 36,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Hi, $firstName!',
                      style: textStyles.headlineSmall,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (showFullNameSubtitle) ...[
                      const SizedBox(height: 4),
                      Text(
                        fullName,
                        style: textStyles.bodyMedium.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: 16),
                    const Divider(height: 1),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: OutlinedButton.icon(
                        onPressed: _isSigningOut ? null : _openSettings,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                        icon: const Icon(Icons.settings_outlined, size: 20),
                        label: const Text('Settings'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton.tonalIcon(
                        onPressed: _isSigningOut ? null : _signOut,
                        style: FilledButton.styleFrom(
                          foregroundColor: colorScheme.error,
                          disabledForegroundColor: colorScheme.error.withValues(
                            alpha: 0.55,
                          ),
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                        icon: _isSigningOut
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colorScheme.error,
                                ),
                              )
                            : Icon(
                                Icons.logout_rounded,
                                size: 20,
                                color: colorScheme.error,
                              ),
                        label: Text(
                          'Sign out',
                          style: textStyles.labelLarge.copyWith(
                            color: colorScheme.error,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
