import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/router/route_names.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/extensions.dart';
import '../../../../core/utils/qr_payload.dart';
import '../../../../core/utils/route_transition_runner.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../providers/meeting_session_provider.dart';

enum _ScannerPermissionState {
  checking,
  granted,
  denied,
  permanentlyDenied,
}

class QrScannerScreen extends ConsumerStatefulWidget {
  const QrScannerScreen({super.key});

  @override
  ConsumerState<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends ConsumerState<QrScannerScreen>
    with WidgetsBindingObserver {
  MobileScannerController? _controller;
  _ScannerPermissionState _permissionState = _ScannerPermissionState.checking;
  bool _isProcessing = false;
  bool _isDisposingController = false;
  bool _didScheduleTransitionInit = false;
  VoidCallback? _cancelTransitionInit;
  String? _lastInvalidValue;
  DateTime? _lastInvalidAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didScheduleTransitionInit) {
      _didScheduleTransitionInit = true;
      _cancelTransitionInit = runAfterRouteTransition(context, () {
        if (mounted) {
          unawaited(_initCameraPermission());
        }
      });
    }
  }

  @override
  void dispose() {
    _cancelTransitionInit?.call();
    _cancelTransitionInit = null;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_releaseController());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted || _isProcessing || _isDisposingController) {
      return;
    }

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      final controller = _controller;
      if (controller != null) {
        unawaited(controller.pause());
      }
      return;
    }

    if (state == AppLifecycleState.resumed) {
      final controller = _controller;
      if (controller != null) {
        unawaited(controller.start());
      } else if (_permissionState == _ScannerPermissionState.denied ||
          _permissionState == _ScannerPermissionState.permanentlyDenied) {
        unawaited(_refreshPermissionOnResume());
      }
    }
  }

  Future<void> _initCameraPermission() async {
    if (kIsWeb) {
      _activateScanner();
      return;
    }

    try {
      var status = await Permission.camera.status;
      if (!status.isGranted &&
          !status.isLimited &&
          !status.isPermanentlyDenied) {
        status = await Permission.camera.request();
      }
      if (!mounted) {
        return;
      }
      _applyPermissionStatus(status);
    } catch (_) {
      if (mounted) {
        _activateScanner();
      }
    }
  }

  Future<void> _refreshPermissionOnResume() async {
    try {
      final status = await Permission.camera.status;
      if (!mounted) {
        return;
      }
      _applyPermissionStatus(status);
    } catch (_) {}
  }

  void _applyPermissionStatus(PermissionStatus status) {
    if (status.isGranted || status.isLimited) {
      _activateScanner();
      return;
    }
    setState(() {
      _permissionState = status.isPermanentlyDenied
          ? _ScannerPermissionState.permanentlyDenied
          : _ScannerPermissionState.denied;
    });
  }

  void _activateScanner() {
    _isDisposingController = false;
    _controller ??= MobileScannerController(
      autoStart: true,
      formats: const [BarcodeFormat.qrCode],
    );
    setState(() {
      _permissionState = _ScannerPermissionState.granted;
    });
  }

  Future<void> _releaseController() async {
    if (_isDisposingController) {
      return;
    }
    final controller = _controller;
    if (controller == null) {
      return;
    }
    _isDisposingController = true;
    _controller = null;
    try {
      await controller.stop();
    } catch (_) {}
    try {
      await controller.dispose();
    } catch (_) {}
  }

  void _onDetect(BarcodeCapture capture) {
    if (_isProcessing || !mounted || _controller == null) {
      return;
    }
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null || raw.trim().isEmpty) {
        continue;
      }
      final parsedCode = QrPayload.parse(raw);
      if (parsedCode != null) {
        unawaited(_handleValidCode(parsedCode));
        return;
      }

      final now = DateTime.now();
      final isDuplicateRecent =
          _lastInvalidValue == raw &&
          _lastInvalidAt != null &&
          now.difference(_lastInvalidAt!) < const Duration(seconds: 2);
      if (isDuplicateRecent) {
        continue;
      }
      _lastInvalidValue = raw;
      _lastInvalidAt = now;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('This is not a meeting QR code')),
        );
      return;
    }
  }

  Future<void> _handleValidCode(String code) async {
    if (_isProcessing) {
      return;
    }
    setState(() {
      _isProcessing = true;
    });

    try {
      await HapticFeedback.lightImpact();
    } catch (_) {}

    await _releaseController();
    if (!mounted) {
      return;
    }

    try {
      ref.invalidate(meetingPreviewProvider(code));
      final preview = await ref.read(meetingPreviewProvider(code).future);
      if (!mounted) {
        return;
      }
      context.pushReplacement(
        RouteNames.lobbyLocation(preview.code),
        extra: preview,
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      context.pop(ApiException.friendlyMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final controller = _controller;

    return Theme(
      data: AppTheme.callTheme,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (_permissionState == _ScannerPermissionState.granted &&
                controller != null)
              RepaintBoundary(
                child: MobileScanner(
                  controller: controller,
                  useAppLifecycleState: false,
                  fit: BoxFit.cover,
                  onDetect: _onDetect,
                  errorBuilder: (context, error) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Text(
                          error.errorDetails?.message ??
                              'Unable to start camera preview.',
                          style: textStyles.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  },
                ),
              ),
            if (_permissionState == _ScannerPermissionState.granted &&
                controller != null)
              LayoutBuilder(
                builder: (context, constraints) {
                  final shorterSide = math.min(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  final boxSize = math.min(shorterSide * 0.58, 260.0);
                  final center = Offset(
                    constraints.maxWidth / 2,
                    constraints.maxHeight / 2,
                  );
                  final scanRect = Rect.fromCenter(
                    center: center,
                    width: boxSize,
                    height: boxSize,
                  );

                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      IgnorePointer(
                        child: CustomPaint(
                          painter: _ScannerOverlayPainter(
                            scanRect: scanRect,
                            cornerColor: colors.primary,
                          ),
                        ),
                      ),
                      Positioned(
                        left: 24,
                        right: 24,
                        top: scanRect.bottom + 20,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              'Point your camera at the meeting QR code',
                              style: textStyles.bodySmall.copyWith(
                                color: Colors.white,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            if (_permissionState == _ScannerPermissionState.checking)
              const AppLoadingIndicator(message: 'Checking camera permission...')
            else if (_permissionState == _ScannerPermissionState.denied ||
                _permissionState == _ScannerPermissionState.permanentlyDenied)
              _PermissionDeniedView(
                isPermanentlyDenied:
                    _permissionState ==
                    _ScannerPermissionState.permanentlyDenied,
                onOpenSettings: openAppSettings,
                onBackToTypeCode: () => context.pop(),
              ),
            if (_isProcessing)
              Container(
                color: Colors.black.withValues(alpha: 0.7),
                child: const AppLoadingIndicator(message: 'Opening meeting...'),
              ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _OverlayCircleButton(
                        icon: Icons.arrow_back_rounded,
                        tooltip: 'Back',
                        onPressed: _isProcessing ? null : () => context.pop(),
                      ),
                      if (_permissionState == _ScannerPermissionState.granted &&
                          controller != null)
                        ValueListenableBuilder<MobileScannerState>(
                          valueListenable: controller,
                          builder: (context, state, _) {
                            final unavailable =
                                state.torchState == TorchState.unavailable;
                            final isTorchOn = state.torchState == TorchState.on;
                            return _OverlayCircleButton(
                              icon: isTorchOn
                                  ? Icons.flash_on_rounded
                                  : Icons.flash_off_rounded,
                              tooltip: isTorchOn
                                  ? 'Turn off flash'
                                  : 'Turn on flash',
                              onPressed: unavailable || _isProcessing
                                  ? null
                                  : controller.toggleTorch,
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OverlayCircleButton extends StatelessWidget {
  const _OverlayCircleButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.55),
      shape: const CircleBorder(),
      child: IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        color: Colors.white,
        icon: Icon(icon),
      ),
    );
  }
}

class _PermissionDeniedView extends StatelessWidget {
  const _PermissionDeniedView({
    required this.isPermanentlyDenied,
    required this.onOpenSettings,
    required this.onBackToTypeCode,
  });

  final bool isPermanentlyDenied;
  final Future<bool> Function() onOpenSettings;
  final VoidCallback onBackToTypeCode;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;

    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  Icons.no_photography_outlined,
                  size: 56,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(height: 16),
                Text(
                  isPermanentlyDenied
                      ? 'Camera permission was permanently denied. Enable camera access in Settings to scan QR codes.'
                      : 'Camera permission is needed to scan meeting QR codes.',
                  style: textStyles.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: onOpenSettings,
                  icon: const Icon(Icons.settings_outlined, size: 18),
                  label: const Text('Open settings'),
                ),
                if (!isPermanentlyDenied) ...[
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: onBackToTypeCode,
                    child: const Text('Type code instead'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ScannerOverlayPainter extends CustomPainter {
  const _ScannerOverlayPainter({
    required this.scanRect,
    required this.cornerColor,
  });

  final Rect scanRect;
  final Color cornerColor;

  @override
  void paint(Canvas canvas, Size size) {
    final fullPath = Path()..addRect(Offset.zero & size);
    final cutoutPath = Path()
      ..addRRect(RRect.fromRectAndRadius(scanRect, const Radius.circular(20)));
    final dimmedPath = Path.combine(
      PathOperation.difference,
      fullPath,
      cutoutPath,
    );

    canvas.drawPath(
      dimmedPath,
      Paint()..color = Colors.black.withValues(alpha: 0.58),
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(scanRect, const Radius.circular(20)),
      Paint()
        ..color = cornerColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(covariant _ScannerOverlayPainter oldDelegate) {
    return oldDelegate.scanRect != scanRect ||
        oldDelegate.cornerColor != cornerColor;
  }
}
