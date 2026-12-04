import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../constants/asset_paths.dart';
import '../theme/app_colors.dart';

sealed class _LoginTileSpec {
  const _LoginTileSpec(this.key);

  final String key;
}

final class _ImageTileSpec extends _LoginTileSpec {
  const _ImageTileSpec({required String key, required this.assetPath})
    : super(key);

  final String assetPath;
}

final class _PaletteTileSpec extends _LoginTileSpec {
  const _PaletteTileSpec({
    required String key,
    required this.startColor,
    required this.endColor,
    required this.foregroundColor,
    this.icon,
    this.initials,
  }) : super(key);

  final Color startColor;
  final Color endColor;
  final Color foregroundColor;
  final IconData? icon;
  final String? initials;
}

class AnimatedLoginBackgroundGrid extends StatefulWidget {
  const AnimatedLoginBackgroundGrid({super.key});

  static const List<String> backgroundImageAssets = <String>[];
  static const int maxBundledImages = 8;

  static List<String> get resolvedImageAssetPaths => backgroundImageAssets
      .take(maxBundledImages)
      .where((name) => name.trim().isNotEmpty)
      .map(
        (name) => name.startsWith('assets/')
            ? name.trim()
            : '${AssetPaths.loginBgDir}/${name.trim()}',
      )
      .toList(growable: false);

  @override
  State<AnimatedLoginBackgroundGrid> createState() =>
      _AnimatedLoginBackgroundGridState();
}

class _AnimatedLoginBackgroundGridState
    extends State<AnimatedLoginBackgroundGrid>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const double _tiltRadians = -12 * math.pi / 180;
  static const double _tileAspectRatio = 3 / 4;
  static const double _tileRadius = 16;
  static const int _patternCycleLength = 8;
  static const List<double> _rowSpeedsPxPerSec = <double>[
    22,
    34,
    27,
    41,
    24,
    38,
    30,
    44,
    25,
    36,
  ];

  static const List<_PaletteTileSpec> _generatedTiles = <_PaletteTileSpec>[
    _PaletteTileSpec(
      key: 'g-video-blue',
      startColor: AppColors.primaryContainerDark,
      endColor: AppColors.primaryBlue,
      foregroundColor: AppColors.onPrimaryContainerDark,
      icon: Icons.videocam_rounded,
    ),
    _PaletteTileSpec(
      key: 'g-init-am',
      startColor: Color(0xFF1F3B36),
      endColor: Color(0xFF134D25),
      foregroundColor: AppColors.joinGreenDark,
      initials: 'AM',
    ),
    _PaletteTileSpec(
      key: 'g-mic-slate',
      startColor: AppColors.darkSurfaceContainer,
      endColor: AppColors.tileSurface,
      foregroundColor: AppColors.darkOnSurface,
      icon: Icons.mic_rounded,
    ),
    _PaletteTileSpec(
      key: 'g-init-sr',
      startColor: Color(0xFF3E2B1E),
      endColor: Color(0xFF5A3D20),
      foregroundColor: AppColors.warningAmber,
      initials: 'SR',
    ),
    _PaletteTileSpec(
      key: 'g-people-navy',
      startColor: Color(0xFF182A46),
      endColor: Color(0xFF284574),
      foregroundColor: AppColors.primaryBlueDark,
      icon: Icons.groups_rounded,
    ),
    _PaletteTileSpec(
      key: 'g-init-kl',
      startColor: Color(0xFF422222),
      endColor: Color(0xFF662926),
      foregroundColor: AppColors.endCallRedDark,
      initials: 'KL',
    ),
    _PaletteTileSpec(
      key: 'g-qr-charcoal',
      startColor: AppColors.darkSurfaceLow,
      endColor: AppColors.darkSurfaceHigh,
      foregroundColor: AppColors.primaryBlueDark,
      icon: Icons.qr_code_2_rounded,
    ),
    _PaletteTileSpec(
      key: 'g-init-tw',
      startColor: Color(0xFF203846),
      endColor: Color(0xFF1A5276),
      foregroundColor: AppColors.primaryContainerLight,
      initials: 'TW',
    ),
    _PaletteTileSpec(
      key: 'g-init-np',
      startColor: Color(0xFF17442A),
      endColor: AppColors.joinGreen,
      foregroundColor: AppColors.white,
      initials: 'NP',
    ),
    _PaletteTileSpec(
      key: 'g-video-teal',
      startColor: Color(0xFF1A3A3A),
      endColor: Color(0xFF235C58),
      foregroundColor: AppColors.joinGreenDark,
      icon: Icons.videocam_rounded,
    ),
    _PaletteTileSpec(
      key: 'g-init-rk',
      startColor: Color(0xFF2E2942),
      endColor: Color(0xFF463C66),
      foregroundColor: AppColors.primaryContainerLight,
      initials: 'RK',
    ),
    _PaletteTileSpec(
      key: 'g-people-warm',
      startColor: Color(0xFF4A341C),
      endColor: Color(0xFF705024),
      foregroundColor: AppColors.warningAmber,
      icon: Icons.groups_rounded,
    ),
  ];

  late final Ticker _ticker;
  final ValueNotifier<double> _elapsedSeconds = ValueNotifier<double>(0);
  Duration _lastTick = Duration.zero;
  bool _assetsPrecached = false;
  bool _didSchedulePrecache = false;
  bool _appResumed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_onTick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didSchedulePrecache) {
      _didSchedulePrecache = true;
      final imagePaths = AnimatedLoginBackgroundGrid.resolvedImageAssetPaths;
      if (imagePaths.isEmpty) {
        _assetsPrecached = true;
      } else {
        unawaited(_precacheAssets(imagePaths));
      }
    }
    _syncTickerState();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (_appResumed != resumed) {
      _appResumed = resumed;
      _syncTickerState();
    }
  }

  Future<void> _precacheAssets(List<String> imagePaths) async {
    for (final path in imagePaths) {
      if (!mounted) {
        return;
      }
      try {
        await precacheImage(AssetImage(path), context);
      } catch (_) {}
    }
    if (!mounted) {
      return;
    }
    _assetsPrecached = true;
    _syncTickerState();
  }

  void _syncTickerState() {
    if (!mounted) {
      return;
    }
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final tickerEnabled = TickerMode.of(context);
    final routeCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    final shouldRun =
        _assetsPrecached &&
        _appResumed &&
        tickerEnabled &&
        routeCurrent &&
        !disableAnimations;

    if (shouldRun) {
      if (!_ticker.isActive) {
        _lastTick = Duration.zero;
        _ticker.start();
      }
    } else if (_ticker.isActive) {
      _ticker.stop();
      _lastTick = Duration.zero;
    }
  }

  void _onTick(Duration elapsed) {
    if (_lastTick == Duration.zero) {
      _lastTick = elapsed;
      return;
    }
    final dtSeconds = (elapsed - _lastTick).inMicroseconds / 1000000.0;
    _lastTick = elapsed;
    if (dtSeconds > 0 && dtSeconds < 0.25) {
      _elapsedSeconds.value += dtSeconds;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _elapsedSeconds.dispose();
    super.dispose();
  }

  List<List<_LoginTileSpec>> _buildRowPatterns(int rowCount) {
    final imageSpecs = AnimatedLoginBackgroundGrid.resolvedImageAssetPaths
        .map((path) => _ImageTileSpec(key: 'img:$path', assetPath: path))
        .toList(growable: false);
    final pool = <_LoginTileSpec>[...imageSpecs, ..._generatedTiles];
    final rng = math.Random(20261203);
    final rows = <List<_LoginTileSpec>>[];

    for (var row = 0; row < rowCount; row++) {
      final cycle = <_LoginTileSpec>[];
      final prevRow = row > 0 ? rows[row - 1] : null;

      for (var col = 0; col < _patternCycleLength; col++) {
        final leftKey = col > 0 ? cycle[col - 1].key : null;
        final topKey = prevRow != null ? prevRow[col].key : null;
        final seamKey = col == _patternCycleLength - 1 ? cycle[0].key : null;

        final candidates = <_LoginTileSpec>[];
        for (final item in pool) {
          if (item.key != leftKey &&
              item.key != topKey &&
              item.key != seamKey) {
            candidates.add(item);
          }
        }
        final picked = candidates.isNotEmpty
            ? candidates[rng.nextInt(candidates.length)]
            : pool[(row * 5 + col * 3) % pool.length];
        cycle.add(picked);
      }
      rows.add(cycle);
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return RepaintBoundary(
      child: ColoredBox(
        color: AppColors.darkSurface,
        child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 400.0;
          final height = constraints.maxHeight.isFinite
              ? constraints.maxHeight
              : 800.0;
          final shortestSide = math.min(width, height);
          final isTablet = shortestSide >= 600;
          final isLandscape = width > height;

          final tileWidth = isTablet
              ? 124.0
              : isLandscape
              ? 98.0
              : 108.0;
          final tileHeight = tileWidth / _tileAspectRatio;
          final gap = isTablet
              ? 14.0
              : isLandscape
              ? 10.0
              : 12.0;

          final cosA = math.cos(_tiltRadians.abs());
          final sinA = math.sin(_tiltRadians.abs());
          final neededWidth = width * cosA + height * sinA + tileWidth * 2;
          final neededHeight = width * sinA + height * cosA + tileHeight * 1.4;

          final rowCount = ((neededHeight + gap) / (tileHeight + gap))
              .ceil()
              .clamp(4, 12);
          final cacheWidth = math.max(1, (tileWidth * dpr).round());
          final rowPatterns = _buildRowPatterns(rowCount);

          return ClipRect(
            child: OverflowBox(
              alignment: Alignment.center,
              maxWidth: neededWidth,
              maxHeight: double.infinity,
              child: Transform.rotate(
                angle: _tiltRadians,
                child: SizedBox(
                  width: neededWidth,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var row = 0; row < rowCount; row++) ...[
                        if (row > 0) SizedBox(height: gap),
                        _ScrollingTileRow(
                          cycleTiles: rowPatterns[row],
                          rowWidth: neededWidth,
                          tileWidth: tileWidth,
                          tileHeight: tileHeight,
                          gap: gap,
                          tileRadius: _tileRadius,
                          cacheWidth: cacheWidth,
                          speedPxPerSec:
                              _rowSpeedsPxPerSec[row %
                                  _rowSpeedsPxPerSec.length],
                          scrollRight: row.isEven,
                          elapsedSeconds: _elapsedSeconds,
                          isStatic: disableAnimations,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
      ),
    );
  }
}

class _ScrollingTileRow extends StatelessWidget {
  const _ScrollingTileRow({
    required this.cycleTiles,
    required this.rowWidth,
    required this.tileWidth,
    required this.tileHeight,
    required this.gap,
    required this.tileRadius,
    required this.cacheWidth,
    required this.speedPxPerSec,
    required this.scrollRight,
    required this.elapsedSeconds,
    required this.isStatic,
  });

  final List<_LoginTileSpec> cycleTiles;
  final double rowWidth;
  final double tileWidth;
  final double tileHeight;
  final double gap;
  final double tileRadius;
  final int cacheWidth;
  final double speedPxPerSec;
  final bool scrollRight;
  final ValueNotifier<double> elapsedSeconds;
  final bool isStatic;

  @override
  Widget build(BuildContext context) {
    final stride = tileWidth + gap;
    final cycleWidth = cycleTiles.length * stride;
    final totalTiles = ((rowWidth + cycleWidth) / stride).ceil() + 1;

    final strip = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < totalTiles; i++) ...[
          if (i > 0) SizedBox(width: gap),
          _MosaicTile(
            spec: cycleTiles[i % cycleTiles.length],
            width: tileWidth,
            height: tileHeight,
            radius: tileRadius,
            cacheWidth: cacheWidth,
            fallbackSpec: AnimatedLoginBackgroundGrid.resolvedImageAssetPaths.isNotEmpty
                ? _fallbackForIndex(i)
                : null,
          ),
        ],
      ],
    );

    return RepaintBoundary(
      child: SizedBox(
        width: rowWidth,
        height: tileHeight,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.centerLeft,
            maxWidth: double.infinity,
            minHeight: tileHeight,
            maxHeight: tileHeight,
            child: isStatic
                ? strip
                : AnimatedBuilder(
                    animation: elapsedSeconds,
                    child: strip,
                    builder: (context, child) {
                      final travelled =
                          (elapsedSeconds.value * speedPxPerSec) % cycleWidth;
                      final dx = scrollRight
                          ? -(cycleWidth - travelled)
                          : -travelled;
                      return Transform.translate(
                        offset: Offset(dx, 0),
                        child: child,
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }

  _PaletteTileSpec _fallbackForIndex(int index) {
    return _AnimatedLoginBackgroundGridState._generatedTiles[index %
        _AnimatedLoginBackgroundGridState._generatedTiles.length];
  }
}

class _MosaicTile extends StatelessWidget {
  const _MosaicTile({
    required this.spec,
    required this.width,
    required this.height,
    required this.radius,
    required this.cacheWidth,
    this.fallbackSpec,
  });

  final _LoginTileSpec spec;
  final double width;
  final double height;
  final double radius;
  final int cacheWidth;
  final _PaletteTileSpec? fallbackSpec;

  @override
  Widget build(BuildContext context) {
    final current = spec;
    return SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: switch (current) {
          _ImageTileSpec() => Image.asset(
            current.assetPath,
            width: width,
            height: height,
            fit: BoxFit.cover,
            cacheWidth: cacheWidth,
            errorBuilder: (_, _, _) => _buildPaletteTile(
              fallbackSpec ??
                  _AnimatedLoginBackgroundGridState._generatedTiles.first,
            ),
          ),
          _PaletteTileSpec() => _buildPaletteTile(current),
        },
      ),
    );
  }

  Widget _buildPaletteTile(_PaletteTileSpec tile) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tile.startColor, tile.endColor],
        ),
        border: Border.all(
          color: AppColors.darkOutlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Center(
        child: tile.initials != null
            ? Container(
                width: width * 0.48,
                height: width * 0.48,
                decoration: BoxDecoration(
                  color: tile.foregroundColor.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: tile.foregroundColor.withValues(alpha: 0.45),
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  tile.initials!,
                  style: TextStyle(
                    color: tile.foregroundColor,
                    fontSize: width * 0.18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
              )
            : Container(
                width: width * 0.44,
                height: width * 0.44,
                decoration: BoxDecoration(
                  color: tile.foregroundColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(width * 0.14),
                ),
                child: Icon(
                  tile.icon ?? Icons.videocam_rounded,
                  size: width * 0.24,
                  color: tile.foregroundColor,
                ),
              ),
      ),
    );
  }
}
