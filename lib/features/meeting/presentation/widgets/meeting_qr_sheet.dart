import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/utils/extensions.dart';
import '../../../../core/utils/qr_payload.dart';

class MeetingQrSheet extends StatefulWidget {
  const MeetingQrSheet({
    super.key,
    required this.code,
    required this.title,
  });

  final String code;
  final String title;

  static Future<void> show(
    BuildContext context, {
    required String code,
    required String title,
    ThemeData? theme,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) {
        final sheet = MeetingQrSheet(code: code, title: title);
        return theme != null ? Theme(data: theme, child: sheet) : sheet;
      },
    );
  }

  @override
  State<MeetingQrSheet> createState() => _MeetingQrSheetState();
}

class _MeetingQrSheetState extends State<MeetingQrSheet> {
  final GlobalKey _shareButtonKey = GlobalKey();
  bool _copied = false;

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) {
      return;
    }
    setState(() => _copied = true);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Meeting code copied to clipboard')),
      );
  }

  Future<void> _shareCode() async {
    final renderObject = _shareButtonKey.currentContext?.findRenderObject();
    Rect? origin;
    if (renderObject is RenderBox && renderObject.hasSize) {
      origin = renderObject.localToGlobal(Offset.zero) & renderObject.size;
    }

    final titleText = widget.title.trim().isNotEmpty
        ? widget.title.trim()
        : 'my meeting';
    final shareText =
        'Join "$titleText" using meeting code: ${widget.code}\nhttps://meet.clone/${widget.code}';

    try {
      await SharePlus.instance.share(
        ShareParams(
          text: shareText,
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Unable to open share sheet')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final mediaSize = MediaQuery.sizeOf(context);
    final shorterSide = math.min(mediaSize.width, mediaSize.height);
    final qrSize = math.min(shorterSide * 0.7, 280.0);
    final payload = QrPayload.encode(widget.code);
    final displayTitle = widget.title.trim().isNotEmpty
        ? widget.title.trim()
        : 'Meeting';

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: colors.outline.withValues(alpha: 0.25),
                    ),
                  ),
                  child: QrImageView(
                    data: payload,
                    version: QrVersions.auto,
                    size: qrSize,
                    padding: EdgeInsets.zero,
                    backgroundColor: Colors.white,
                    errorCorrectionLevel: QrErrorCorrectLevel.M,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: Colors.black,
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: Colors.black,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Scan this to join',
                  style: textStyles.caption,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  displayTitle,
                  style: textStyles.titleMedium,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  widget.code,
                  style: textStyles.meetingCode,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _copyCode,
                        icon: Icon(
                          _copied ? Icons.check_rounded : Icons.copy_rounded,
                          size: 18,
                        ),
                        label: Text(_copied ? 'Copied' : 'Copy code'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        key: _shareButtonKey,
                        onPressed: _shareCode,
                        icon: const Icon(Icons.share_rounded, size: 18),
                        label: const Text('Share'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
