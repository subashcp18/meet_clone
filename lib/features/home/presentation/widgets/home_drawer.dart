import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/router/route_names.dart';
import '../../../../core/services/app_info_service.dart';
import '../../../../core/utils/extensions.dart';
import '../../../../core/widgets/app_brand_mark.dart';

class HomeDrawer extends ConsumerWidget {
  const HomeDrawer({
    super.key,
    required this.onNavigate,
  });

  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = context.colorScheme;
    final textStyles = context.textStyles;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final drawerWidth = math.min(304.0, screenWidth * 0.8);
    final versionAsync = ref.watch(appVersionProvider);
    final version = versionAsync.asData?.value ?? '1.0.0';

    return Drawer(
      width: drawerWidth,
      backgroundColor: colorScheme.surfaceContainer,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(
          right: Radius.circular(28),
        ),
      ),
      child: CustomScrollView(
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        colorScheme.primaryContainer.withValues(alpha: 0.8),
                        colorScheme.primaryContainer.withValues(alpha: 0.3),
                      ],
                    ),
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(24),
                    ),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const AppBrandMark(iconSize: 48, showLabel: false),
                        const SizedBox(height: 14),
                        Text(
                          AppConstants.appName,
                          style: textStyles.titleLarge.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Video meetings, anywhere',
                          style: textStyles.bodySmall,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _DrawerNavItem(
                  icon: Icons.settings_outlined,
                  label: 'Settings',
                  onTap: () => onNavigate(RouteNames.settingsPath),
                ),
                _DrawerNavItem(
                  icon: Icons.privacy_tip_outlined,
                  label: 'Privacy',
                  onTap: () => onNavigate(RouteNames.privacyPath),
                ),
                _DrawerNavItem(
                  icon: Icons.help_outline_rounded,
                  label: 'Help & feedback',
                  onTap: () => onNavigate(RouteNames.helpPath),
                ),
                const Spacer(),
                SafeArea(
                  top: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                      child: Text(
                        'Version $version',
                        style: textStyles.bodySmall,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DrawerNavItem extends StatelessWidget {
  const _DrawerNavItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textStyles = context.textStyles;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
      child: ListTile(
        shape: const StadiumBorder(),
        minTileHeight: 56,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
        leading: Icon(icon, color: colorScheme.onSurfaceVariant),
        title: Text(
          label,
          style: textStyles.titleSmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: onTap,
      ),
    );
  }
}
