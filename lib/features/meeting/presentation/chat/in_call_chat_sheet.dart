import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/extensions.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_error_state.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../data/models/chat_message.dart';
import '../../providers/meeting_chat_provider.dart';
import '../../providers/meeting_session_provider.dart';

class InCallChatSheet extends ConsumerStatefulWidget {
  const InCallChatSheet({
    super.key,
    required this.code,
  });

  final String code;

  static Future<void> show(
    BuildContext context, {
    required String code,
  }) {
    final container = ProviderScope.containerOf(context, listen: false);
    final controller = container.read(meetingChatControllerProvider.notifier);
    controller.setSheetOpen(true);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => Theme(
        data: AppTheme.callTheme,
        child: InCallChatSheet(code: code),
      ),
    ).whenComplete(() {
      try {
        controller.setSheetOpen(false);
      } catch (_) {}
    });
  }

  @override
  ConsumerState<InCallChatSheet> createState() => _InCallChatSheetState();
}

class _InCallChatSheetState extends ConsumerState<InCallChatSheet> {
  final TextEditingController _messageController = TextEditingController();
  ScrollController? _listController;

  @override
  void initState() {
    super.initState();
    _messageController.addListener(_onTextChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      ref.read(meetingChatControllerProvider.notifier)
        ..ensureSubscribed(_meetingTargetId)
        ..setSheetOpen(true);
    });
  }

  @override
  void dispose() {
    _messageController
      ..removeListener(_onTextChanged)
      ..dispose();
    super.dispose();
  }

  String get _meetingTargetId {
    final sessionId = ref.read(meetingSessionProvider).meetingId;
    return sessionId.isNotEmpty ? sessionId : widget.code;
  }

  void _onTextChanged() {
    setState(() {});
  }

  void _send() {
    final text = _messageController.text.trim();
    if (text.isEmpty) {
      return;
    }

    _messageController.clear();
    final sentId = ref
        .read(meetingChatControllerProvider.notifier)
        .sendMessage(text, fallbackMeetingId: _meetingTargetId);
    if (sentId == null) {
      return;
    }

    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final controller = _listController;
      if (controller != null && controller.hasClients) {
        controller.animateTo(
          controller.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  Future<void> _showFailedActions(ChatMessage message) async {
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => Theme(
        data: AppTheme.callTheme,
        child: AlertDialog(
          title: const Text('Message not sent'),
          content: const Text(
            'Do you want to retry sending this message or delete it?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop('delete'),
              child: Text(
                'Delete',
                style: TextStyle(color: dialogContext.colorScheme.error),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop('retry'),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) {
      return;
    }
    final notifier = ref.read(meetingChatControllerProvider.notifier);
    if (action == 'retry') {
      notifier.retryMessage(message.id);
      _scrollToBottom();
    } else if (action == 'delete') {
      notifier.deleteFailedMessage(message.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionId = ref.watch(
      meetingSessionProvider.select((s) => s.meetingId),
    );
    final targetId = sessionId.isNotEmpty ? sessionId : widget.code;
    final chatState = ref.watch(meetingChatControllerProvider);
    final colors = context.colors;
    final textStyles = context.textStyles;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final canSend = _messageController.text.trim().isNotEmpty;

    if (chatState.meetingId != targetId && targetId.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref
              .read(meetingChatControllerProvider.notifier)
              .ensureSubscribed(targetId);
        }
      });
    }

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (context, scrollController) {
          _listController = scrollController;
          return SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'In-call messages',
                        style: textStyles.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: colors.callControlSurface,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Messages are visible only to people in this call.',
                          style: textStyles.caption,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _buildBody(chatState, scrollController),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 12, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _messageController,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: const InputDecoration(
                            hintText: 'Send a message to everyone',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: canSend ? _send : null,
                        tooltip: 'Send',
                        icon: const Icon(Icons.send_rounded),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildBody(
    MeetingChatState chatState,
    ScrollController scrollController,
  ) {
    if (chatState.isLoading && chatState.messages.isEmpty) {
      return const AppLoadingIndicator(message: 'Loading messages...');
    }
    if (chatState.error != null && chatState.messages.isEmpty) {
      return AppErrorState(
        message: ApiException.friendlyMessage(chatState.error!),
        onRetry: () =>
            ref.read(meetingChatControllerProvider.notifier).retryLoad(),
      );
    }
    if (chatState.messages.isEmpty) {
      return const AppEmptyState(
        icon: Icons.chat_bubble_outline_rounded,
        title: 'No messages yet',
        subtitle: 'Send a message to everyone in the call.',
      );
    }
    return ListView.separated(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      itemCount: chatState.messages.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final message = chatState.messages[index];
        return _ChatBubble(
          key: ValueKey<String>(message.id),
          message: message,
          onTapFailed: message.deliveryStatus == ChatDeliveryStatus.failed
              ? () => _showFailedActions(message)
              : null,
        );
      },
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({
    super.key,
    required this.message,
    this.onTapFailed,
  });

  final ChatMessage message;
  final VoidCallback? onTapFailed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final colorScheme = context.colorScheme;
    final textStyles = context.textStyles;
    final use24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
    final locale = Localizations.maybeLocaleOf(context)?.toLanguageTag();
    final isSelf = message.isSelf;
    final isFailed = message.deliveryStatus == ChatDeliveryStatus.failed;

    final bubbleColor = isSelf
        ? colorScheme.primaryContainer
        : colors.tileSurface;
    final textColor = isSelf
        ? colorScheme.onPrimaryContainer
        : colors.onSurface;
    final metaColor = textColor.withValues(alpha: 0.72);
    final timeText = Formatters.formatTime(
      message.createdAt,
      use24Hour: use24Hour,
      locale: locale,
    );

    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(16),
      topRight: const Radius.circular(16),
      bottomLeft: Radius.circular(isSelf ? 16 : 4),
      bottomRight: Radius.circular(isSelf ? 4 : 16),
    );

    final bubble = Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 8),
      decoration: BoxDecoration(
        color: bubbleColor,
        borderRadius: borderRadius,
        border: isFailed
            ? Border.all(color: colorScheme.error.withValues(alpha: 0.85))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            message.displaySender,
            style: textStyles.labelMedium.copyWith(
              color: textColor,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            message.body,
            style: textStyles.bodyMedium.copyWith(color: textColor),
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  timeText,
                  style: textStyles.caption.copyWith(color: metaColor),
                ),
                if (isSelf) ...[
                  const SizedBox(width: 4),
                  _DeliveryStatusIcon(
                    messageId: message.id,
                    status: message.deliveryStatus,
                    metaColor: metaColor,
                    errorColor: colorScheme.error,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    return Align(
      alignment: isSelf ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300),
        child: onTapFailed != null
            ? Material(
                color: Colors.transparent,
                borderRadius: borderRadius,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTapFailed,
                  borderRadius: borderRadius,
                  child: bubble,
                ),
              )
            : bubble,
      ),
    );
  }
}

class _DeliveryStatusIcon extends StatelessWidget {
  const _DeliveryStatusIcon({
    required this.messageId,
    required this.status,
    required this.metaColor,
    required this.errorColor,
  });

  final String messageId;
  final ChatDeliveryStatus status;
  final Color metaColor;
  final Color errorColor;

  @override
  Widget build(BuildContext context) {
    return switch (status) {
      ChatDeliveryStatus.sending => Icon(
        Icons.access_time_rounded,
        key: ValueKey<String>('chat_status_sending_$messageId'),
        size: 13,
        color: metaColor,
      ),
      ChatDeliveryStatus.sent => Icon(
        Icons.check_rounded,
        key: ValueKey<String>('chat_status_sent_$messageId'),
        size: 13,
        color: metaColor,
      ),
      ChatDeliveryStatus.failed => Icon(
        Icons.error_outline_rounded,
        key: ValueKey<String>('chat_status_failed_$messageId'),
        size: 14,
        color: errorColor,
      ),
    };
  }
}
