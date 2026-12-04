import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';

import '../../auth/providers/auth_provider.dart';
import '../data/models/chat_message.dart';
import '../data/repositories/chat_repository.dart';

part 'meeting_chat_provider.g.dart';

@immutable
class MeetingChatState {
  const MeetingChatState({
    this.meetingId = '',
    this.messages = const <ChatMessage>[],
    this.isLoading = false,
    this.error,
    this.unreadCount = 0,
    this.isSheetOpen = false,
  });

  final String meetingId;
  final List<ChatMessage> messages;
  final bool isLoading;
  final Object? error;
  final int unreadCount;
  final bool isSheetOpen;

  MeetingChatState copyWith({
    String? meetingId,
    List<ChatMessage>? messages,
    bool? isLoading,
    Object? error,
    bool clearError = false,
    int? unreadCount,
    bool? isSheetOpen,
  }) {
    return MeetingChatState(
      meetingId: meetingId ?? this.meetingId,
      messages: messages ?? this.messages,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
      unreadCount: unreadCount ?? this.unreadCount,
      isSheetOpen: isSheetOpen ?? this.isSheetOpen,
    );
  }
}

@Riverpod(keepAlive: true)
class MeetingChatController extends _$MeetingChatController {
  static const Uuid _uuid = Uuid();

  StreamSubscription<List<ChatMessage>>? _subscription;
  List<ChatMessage> _serverMessages = const <ChatMessage>[];
  final Map<String, ChatMessage> _optimisticMessages = <String, ChatMessage>{};
  final Set<String> _knownRemoteIds = <String>{};
  bool _hasServerBaseline = false;

  @override
  MeetingChatState build() {
    ref.onDispose(_cancelSubscription);
    return const MeetingChatState();
  }

  void _cancelSubscription() {
    unawaited(_subscription?.cancel());
    _subscription = null;
  }

  void ensureSubscribed(String meetingId) {
    if (meetingId.isEmpty) {
      return;
    }
    if (state.meetingId == meetingId && _subscription != null) {
      return;
    }
    _subscribeToMeeting(meetingId);
  }

  void retryLoad() {
    final targetId = state.meetingId;
    if (targetId.isEmpty) {
      return;
    }
    _subscribeToMeeting(targetId, force: true);
  }

  void _subscribeToMeeting(String meetingId, {bool force = false}) {
    if (!force && state.meetingId == meetingId && _subscription != null) {
      return;
    }
    _cancelSubscription();
    if (state.meetingId != meetingId) {
      _serverMessages = const <ChatMessage>[];
      _optimisticMessages.clear();
      _knownRemoteIds.clear();
      _hasServerBaseline = false;
    }

    state = MeetingChatState(
      meetingId: meetingId,
      messages: _mergeAndSort(),
      isLoading: _serverMessages.isEmpty && _optimisticMessages.isEmpty,
      isSheetOpen: state.isSheetOpen,
      unreadCount: state.meetingId == meetingId ? state.unreadCount : 0,
    );

    _subscription = ref
        .read(chatRepositoryProvider)
        .watchMessages(meetingId)
        .listen(
          (rows) {
            if (state.meetingId != meetingId) {
              return;
            }
            var addedUnread = 0;
            if (!_hasServerBaseline) {
              _hasServerBaseline = true;
              for (final msg in rows) {
                if (!msg.isSelf) {
                  _knownRemoteIds.add(msg.id);
                }
              }
            } else {
              for (final msg in rows) {
                if (!msg.isSelf && _knownRemoteIds.add(msg.id)) {
                  if (!state.isSheetOpen) {
                    addedUnread++;
                  }
                }
              }
            }

            final serverIds = <String>{};
            final normalizedServer = <ChatMessage>[];
            for (final msg in rows) {
              if (serverIds.add(msg.id)) {
                _optimisticMessages.remove(msg.id);
                normalizedServer.add(
                  msg.copyWith(deliveryStatus: ChatDeliveryStatus.sent),
                );
              }
            }
            _serverMessages = normalizedServer;

            state = state.copyWith(
              messages: _mergeAndSort(),
              isLoading: false,
              clearError: true,
              unreadCount: state.isSheetOpen
                  ? 0
                  : state.unreadCount + addedUnread,
            );
          },
          onError: (Object error, StackTrace _) {
            if (state.meetingId != meetingId) {
              return;
            }
            state = state.copyWith(isLoading: false, error: error);
          },
        );
  }

  void setSheetOpen(bool isOpen) {
    if (state.isSheetOpen == isOpen && (!isOpen || state.unreadCount == 0)) {
      return;
    }
    state = state.copyWith(
      isSheetOpen: isOpen,
      unreadCount: isOpen ? 0 : state.unreadCount,
    );
  }

  String? sendMessage(String rawBody, {String? fallbackMeetingId}) {
    final trimmed = rawBody.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final activeId = state.meetingId.isNotEmpty
        ? state.meetingId
        : (fallbackMeetingId ?? '');
    if (activeId.isEmpty) {
      return null;
    }
    ensureSubscribed(activeId);

    final id = _uuid.v4();
    final uid = ref.read(authControllerProvider).asData?.value?.id ?? 'u-self';
    final optimistic = ChatMessage(
      id: id,
      meetingId: activeId,
      userId: uid,
      body: trimmed,
      createdAt: DateTime.now(),
      senderName: 'You',
      isSelf: true,
      deliveryStatus: ChatDeliveryStatus.sending,
    );

    _optimisticMessages[id] = optimistic;
    state = state.copyWith(
      messages: _mergeAndSort(),
      isLoading: false,
      clearError: true,
    );
    unawaited(_dispatchSend(optimistic));
    return id;
  }

  Future<void> _dispatchSend(ChatMessage optimistic) async {
    final result = await ref
        .read(chatRepositoryProvider)
        .send(optimistic.meetingId, optimistic.body, id: optimistic.id);
    if (state.meetingId != optimistic.meetingId) {
      return;
    }

    result.when(
      success: (confirmed) {
        if (!_optimisticMessages.containsKey(optimistic.id)) {
          return;
        }
        if (_serverMessages.any((m) => m.id == optimistic.id)) {
          _optimisticMessages.remove(optimistic.id);
        } else {
          _optimisticMessages[optimistic.id] = confirmed.copyWith(
            senderName: 'You',
            isSelf: true,
            deliveryStatus: ChatDeliveryStatus.sent,
          );
        }
        state = state.copyWith(messages: _mergeAndSort());
      },
      failure: (_) {
        final current = _optimisticMessages[optimistic.id];
        if (current == null) {
          return;
        }
        _optimisticMessages[optimistic.id] = current.copyWith(
          deliveryStatus: ChatDeliveryStatus.failed,
        );
        state = state.copyWith(messages: _mergeAndSort());
      },
    );
  }

  void retryMessage(String messageId) {
    final existing = _optimisticMessages[messageId];
    if (existing == null || existing.meetingId != state.meetingId) {
      return;
    }
    final retrying = existing.copyWith(
      createdAt: DateTime.now(),
      deliveryStatus: ChatDeliveryStatus.sending,
    );
    _optimisticMessages[messageId] = retrying;
    state = state.copyWith(messages: _mergeAndSort());
    unawaited(_dispatchSend(retrying));
  }

  void deleteFailedMessage(String messageId) {
    if (_optimisticMessages.remove(messageId) != null) {
      state = state.copyWith(messages: _mergeAndSort());
    }
  }

  void reset() {
    _cancelSubscription();
    _serverMessages = const <ChatMessage>[];
    _optimisticMessages.clear();
    _knownRemoteIds.clear();
    _hasServerBaseline = false;
    state = const MeetingChatState();
  }

  List<ChatMessage> _mergeAndSort() {
    final byId = <String, ChatMessage>{};
    for (final msg in _serverMessages) {
      byId[msg.id] = msg;
    }
    for (final msg in _optimisticMessages.values) {
      byId.putIfAbsent(msg.id, () => msg);
    }
    final merged = byId.values.toList()
      ..sort((a, b) {
        final timeCmp = a.createdAt.compareTo(b.createdAt);
        return timeCmp != 0 ? timeCmp : a.id.compareTo(b.id);
      });
    return merged;
  }
}
