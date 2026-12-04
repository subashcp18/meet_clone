import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';

import '../../../../../core/utils/date_time_utils.dart';
import '../../../../../core/utils/extensions.dart';
import '../../../../../core/widgets/app_user_avatar.dart';
import '../../../data/models/meeting_participant.dart';

enum _TileMenuAction { togglePin }

class ParticipantVideoTile extends StatelessWidget {
  const ParticipantVideoTile({
    super.key,
    required this.participant,
    this.videoTrack,
    this.mirrorVideo = false,
    this.isSpeaking = false,
    this.isCompact = false,
    this.isPinned = false,
    this.showMenuButton = false,
    this.onTap,
    this.onTogglePin,
    this.onMenuOpened,
    this.onMenuClosed,
  });

  final MeetingParticipant participant;
  final VideoTrack? videoTrack;
  final bool mirrorVideo;
  final bool isSpeaking;
  final bool isCompact;
  final bool isPinned;
  final bool showMenuButton;
  final VoidCallback? onTap;
  final VoidCallback? onTogglePin;
  final VoidCallback? onMenuOpened;
  final VoidCallback? onMenuClosed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = context.colorScheme;
    final textStyles = context.textStyles;

    final speakingActive = isSpeaking || participant.isSpeaking;
    final showLiveVideo = participant.isVideoOn && videoTrack != null;
    final radius = BorderRadius.circular(16);

    final content = Container(
      decoration: BoxDecoration(
        color: colors.callBackground,
        borderRadius: radius,
      ),
      clipBehavior: Clip.hardEdge,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (showLiveVideo)
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final dpr = MediaQuery.devicePixelRatioOf(context);
                  final snappedW = snapLogicalToPhysicalPixels(
                    constraints.maxWidth,
                    dpr,
                  );
                  final snappedH = snapLogicalToPhysicalPixels(
                    constraints.maxHeight,
                    dpr,
                  );
                  if (snappedW <= 0 || snappedH <= 0) {
                    return const SizedBox.shrink();
                  }
                  return ColoredBox(
                    color: colors.callBackground,
                    child: Center(
                      child: ClipRRect(
                        borderRadius: radius,
                        clipBehavior: Clip.hardEdge,
                        child: SizedBox(
                          width: snappedW,
                          height: snappedH,
                          child: VideoTrackRenderer(
                            videoTrack!,
                            fit: VideoViewFit.cover,
                            mirrorMode: mirrorVideo
                                ? VideoViewMirrorMode.mirror
                                : VideoViewMirrorMode.off,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            )
          else
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.tileSurface,
                  borderRadius: radius,
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final maxW = constraints.maxWidth.isFinite
                        ? constraints.maxWidth
                        : 120.0;
                    final maxH = constraints.maxHeight.isFinite
                        ? constraints.maxHeight
                        : 120.0;
                    final shortestSide = math.min(maxW, maxH);
                    final minRadius = isCompact ? 16.0 : 22.0;
                    final maxRadius = isCompact ? 32.0 : 56.0;
                    final avatarRadius = (shortestSide * 0.24).clamp(
                      minRadius,
                      maxRadius,
                    );

                    return Center(
                      child: AppUserAvatar(
                        nameOrEmail: participant.name,
                        avatarUrl: participant.avatarUrl,
                        radius: avatarRadius,
                        backgroundColor: colorScheme.primaryContainer,
                        foregroundColor: colorScheme.onPrimaryContainer,
                      ),
                    );
                  },
                ),
              ),
            ),
          if (isPinned)
            Positioned(
              top: 8,
              left: 8,
              child: _TileBadge(
                icon: Icons.push_pin_rounded,
                backgroundColor: colors.primary,
                iconColor: colorScheme.onPrimary,
              ),
            ),
          Positioned(
            top: 8,
            right: 8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (participant.isHandRaised) ...[
                  _TileBadge(
                    icon: Icons.back_hand_rounded,
                    backgroundColor: colors.warningAmber,
                    iconColor: colorScheme.onSecondary,
                  ),
                  const SizedBox(width: 6),
                ],
                if (participant.isMuted)
                  _TileBadge(
                    icon: Icons.mic_off_rounded,
                    backgroundColor:
                        colors.callBackground.withValues(alpha: 0.72),
                    iconColor: colors.endCallRed,
                  )
                else if (speakingActive)
                  _TileBadge(
                    icon: Icons.graphic_eq_rounded,
                    backgroundColor: colors.primary,
                    iconColor: colorScheme.onPrimary,
                  ),
                if (showMenuButton && onTogglePin != null) ...[
                  const SizedBox(width: 4),
                  Material(
                    color: colors.callBackground.withValues(alpha: 0.65),
                    shape: const CircleBorder(),
                    child: PopupMenuButton<_TileMenuAction>(
                      tooltip: 'Tile options',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      icon: Icon(
                        Icons.more_vert_rounded,
                        size: 16,
                        color: colors.onSurface,
                      ),
                      onOpened: onMenuOpened,
                      onCanceled: onMenuClosed,
                      onSelected: (action) {
                        onMenuClosed?.call();
                        if (action == _TileMenuAction.togglePin) {
                          onTogglePin?.call();
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem<_TileMenuAction>(
                          value: _TileMenuAction.togglePin,
                          child: Row(
                            children: [
                              Icon(
                                isPinned
                                    ? Icons.push_pin_outlined
                                    : Icons.push_pin_rounded,
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              Text(isPinned ? 'Unpin' : 'Pin'),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: colors.callBackground.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  participant.isHost && !isCompact
                      ? '${participant.name} (Host)'
                      : participant.name,
                  style: textStyles.participantName.copyWith(
                    fontSize: isCompact ? 11 : 13,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
          if (speakingActive)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(
                      color: colors.primary,
                      width: 2.5,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    if (onTap == null) {
      return RepaintBoundary(child: content);
    }

    return RepaintBoundary(
      child: Material(
        color: colors.callBackground,
        borderRadius: radius,
        clipBehavior: Clip.hardEdge,
        child: InkWell(
          onTap: onTap,
          child: content,
        ),
      ),
    );
  }
}

class _TileBadge extends StatelessWidget {
  const _TileBadge({
    required this.icon,
    required this.backgroundColor,
    required this.iconColor,
  });

  final IconData icon;
  final Color backgroundColor;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: backgroundColor,
        shape: BoxShape.circle,
      ),
      child: Icon(
        icon,
        size: 14,
        color: iconColor,
      ),
    );
  }
}
