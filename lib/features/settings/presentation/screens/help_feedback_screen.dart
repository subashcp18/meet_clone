import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/services/app_info_service.dart';
import '../../../../core/utils/extensions.dart';

class _FaqItem {
  const _FaqItem({
    required this.question,
    required this.answer,
  });

  final String question;
  final String answer;
}

class HelpFeedbackScreen extends ConsumerStatefulWidget {
  const HelpFeedbackScreen({super.key});

  static const List<_FaqItem> _faqItems = <_FaqItem>[
    _FaqItem(
      question: 'How do I join a meeting?',
      answer:
          'Tap Join with a code on Home, then type the meeting code or tap Scan QR code on the Join screen.',
    ),
    _FaqItem(
      question: 'Why do I have to wait after I ask to join?',
      answer: 'The host must admit you before you enter the meeting.',
    ),
    _FaqItem(
      question: 'What is the difference between leaving and ending a meeting?',
      answer:
          'Leaving keeps the meeting open and the host can rejoin from Home under Ongoing. Ending closes the meeting for everyone.',
    ),
    _FaqItem(
      question: 'How do I pin someone?',
      answer:
          'Open the three-dot menu on their video tile and choose Pin. Only you see the pinned tile.',
    ),
    _FaqItem(
      question: 'Camera or microphone is not working.',
      answer:
          "Check camera and microphone permissions in your phone's settings, then rejoin the meeting.",
    ),
    _FaqItem(
      question: 'How do I share my meeting?',
      answer:
          'Copy the meeting code, share it, or show the QR code from the ongoing meeting menu on Home, the lobby, or the in-call menu.',
    ),
    _FaqItem(
      question: 'How do I sign out?',
      answer: 'Tap your photo at the top right of Home, then tap Sign out.',
    ),
  ];

  @override
  ConsumerState<HelpFeedbackScreen> createState() => _HelpFeedbackScreenState();
}

class _HelpFeedbackScreenState extends ConsumerState<HelpFeedbackScreen> {
  bool _isLaunching = false;

  Future<void> _sendFeedbackByEmail() async {
    if (_isLaunching) {
      return;
    }
    setState(() {
      _isLaunching = true;
    });

    try {
      final version = await ref.read(appVersionProvider.future);
      final platformName = currentPlatformLabel();
      const subject = 'Feedback for ${AppConstants.appName}';
      final body = '\n\n---\n$version\n$platformName';
      final uri = Uri(
        scheme: 'mailto',
        path: AppConstants.feedbackEmail,
        query:
            'subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}',
      );

      final launched = await ref.read(mailLauncherProvider)(uri);
      if (!launched) {
        await Clipboard.setData(
          const ClipboardData(text: AppConstants.feedbackEmail),
        );
        if (mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(content: Text('Email address copied')),
            );
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLaunching = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Help & feedback'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: Text(
                'Frequently asked questions',
                style: textStyles.titleSmall.copyWith(color: colors.primary),
              ),
            ),
            for (final item in HelpFeedbackScreen._faqItems) ...[
              Card(
                clipBehavior: Clip.antiAlias,
                child: ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  tilePadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  title: Text(
                    item.question,
                    style: textStyles.titleSmall,
                  ),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        item.answer,
                        style: textStyles.bodyMedium.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: Text(
                'Send feedback',
                style: textStyles.titleSmall.copyWith(color: colors.primary),
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Questions or feedback? Reach us at ${AppConstants.feedbackEmail}.',
                      style: textStyles.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _isLaunching ? null : _sendFeedbackByEmail,
                      icon: _isLaunching
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.mail_outline_rounded, size: 20),
                      label: const Text('Send feedback by email'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
