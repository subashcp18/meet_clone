import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/extensions.dart';

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textStyles = context.textStyles;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacy'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Privacy',
                    style: textStyles.headlineSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Last updated: December 4, 2026',
                    style: textStyles.bodySmall,
                  ),
                  const SizedBox(height: 20),
                  const _PrivacySection(
                    heading: 'About this app',
                    paragraphs: [
                      'This is a portfolio demo app that clones the basics of a video meeting app.',
                    ],
                  ),
                  const SizedBox(height: 16),
                  const _PrivacySection(
                    heading: 'Account and stored data',
                    paragraphs: [
                      'Sign-in is with Google only. The app receives your account name, email, and profile photo, and uses them to show who is in a meeting.',
                      'Account and meeting data (profile, meeting titles, codes, who joined, and in-meeting chat messages) is stored in Supabase.',
                    ],
                  ),
                  const SizedBox(height: 16),
                  const _PrivacySection(
                    heading: 'Real-time media and permissions',
                    paragraphs: [
                      'Video and audio are sent in real time through LiveKit while you are in a meeting. The app does not record meetings, and video or audio is not stored by the app.',
                      'Camera and microphone permissions are used only while you are in a meeting or on the join screen preview. The QR scanner uses the camera only on the scan screen.',
                    ],
                  ),
                  const SizedBox(height: 16),
                  const _PrivacySection(
                    heading: 'Retention',
                    paragraphs: [
                      'Meetings and their chat messages are automatically deleted 7 days after a meeting ends.',
                    ],
                  ),
                  const SizedBox(height: 16),
                  const _PrivacySection(
                    heading: 'Ads, tracking, and service providers',
                    paragraphs: [
                      'The app has no ads and no third-party analytics or tracking.',
                      'Data is shared only with the service providers that run the app: Google (sign-in), Supabase (data), and LiveKit (real-time media).',
                    ],
                  ),
                  const SizedBox(height: 16),
                  const _PrivacySection(
                    heading: 'Deleting your data and contact',
                    paragraphs: [
                      'To ask for your data to be deleted, contact the feedback email below.',
                      'Contact: ${AppConstants.feedbackEmail}',
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PrivacySection extends StatelessWidget {
  const _PrivacySection({
    required this.heading,
    required this.paragraphs,
  });

  final String heading;
  final List<String> paragraphs;

  @override
  Widget build(BuildContext context) {
    final textStyles = context.textStyles;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              heading,
              style: textStyles.titleMedium,
            ),
            for (final paragraph in paragraphs) ...[
              const SizedBox(height: 8),
              Text(
                paragraph,
                style: textStyles.bodyMedium,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
