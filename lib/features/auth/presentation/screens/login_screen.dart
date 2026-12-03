import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/asset_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/extensions.dart';
import '../../../../core/widgets/animated_login_background_grid.dart';
import '../../providers/auth_provider.dart';

class LoginScreen extends ConsumerWidget {
  const LoginScreen({super.key});

  Future<void> _continueWithGoogle(BuildContext context, WidgetRef ref) async {
    ref.read(loginControllerProvider.notifier).clearError();
    final errorMessage = await ref
        .read(loginControllerProvider.notifier)
        .signInWithGoogle();
    if (errorMessage != null && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(errorMessage)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loginState = ref.watch(loginControllerProvider);

    return Theme(
      data: AppTheme.darkTheme,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Builder(
          builder: (darkContext) {
            final textStyles = darkContext.textStyles;

            return Scaffold(
              backgroundColor: AppColors.darkSurface,
              body: Stack(
                fit: StackFit.expand,
                children: [
                  const Positioned.fill(
                    child: AnimatedLoginBackgroundGrid(),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.0, 0.35, 0.54, 0.78, 1.0],
                            colors: [
                              AppColors.darkSurface.withValues(alpha: 0.56),
                              AppColors.darkSurface.withValues(alpha: 0.74),
                              AppColors.darkSurface.withValues(alpha: 0.88),
                              AppColors.darkSurface.withValues(alpha: 0.94),
                              AppColors.darkSurface.withValues(alpha: 0.98),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  SafeArea(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: CustomScrollView(
                          slivers: [
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  24,
                                  24,
                                  24,
                                  24,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Spacer(),
                                    const _LoginVectorLogo(),
                                    const SizedBox(height: 16),
                                    Text(
                                      AppConstants.appName,
                                      style: textStyles.headlineMedium.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.darkOnSurface,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Video meetings, anywhere',
                                      style: textStyles.bodyLarge.copyWith(
                                        color: AppColors.darkOnSurfaceVariant,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                    ),
                                    const Spacer(),
                                    const SizedBox(height: 24),
                                    _ContinueWithGoogleButton(
                                      isLoading: loginState.isLoading,
                                      onPressed: () =>
                                          _continueWithGoogle(darkContext, ref),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      'By continuing you agree to use this demo app.',
                                      style: textStyles.caption.copyWith(
                                        color: AppColors.darkOnSurfaceVariant,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _LoginVectorLogo extends StatelessWidget {
  const _LoginVectorLogo();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 68,
      height: 68,
      decoration: BoxDecoration(
        color: AppColors.primaryBlue,
        borderRadius: BorderRadius.circular(18),
      ),
      alignment: Alignment.center,
      child: const Icon(
        Icons.videocam_rounded,
        size: 36,
        color: AppColors.white,
      ),
    );
  }
}

class _ContinueWithGoogleButton extends StatelessWidget {
  const _ContinueWithGoogleButton({
    required this.isLoading,
    required this.onPressed,
  });

  final bool isLoading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final textStyles = context.textStyles;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Semantics(
        button: true,
        enabled: !isLoading,
        label: 'Continue with Google',
        child: SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton(
            onPressed: isLoading ? null : onPressed,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.white,
              foregroundColor: AppColors.lightOnSurface,
              disabledBackgroundColor: AppColors.white.withValues(alpha: 0.9),
              disabledForegroundColor: AppColors.lightOnSurface.withValues(
                alpha: 0.7,
              ),
              elevation: 0,
              minimumSize: const Size(0, 52),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isLoading)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: AppColors.lightOnSurface,
                    ),
                  )
                else
                  SvgPicture.asset(
                    AssetPaths.googleLogoSvg,
                    width: 20,
                    height: 20,
                  ),
                const SizedBox(width: 12),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'Continue with Google',
                      maxLines: 1,
                      style: textStyles.labelLarge.copyWith(
                        color: AppColors.lightOnSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
