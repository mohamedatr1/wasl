import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../core/design_system/tokens.dart';
import '../../core/errors/api_error.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/market_models.dart';
import '../../core/widgets/common_widgets.dart';

/// Opens (creates or reuses) a buyer->seller thread and navigates to it.
/// Used from order detail ("Message seller") and store pages.
Future<void> openConversationWith(
  BuildContext context,
  WidgetRef ref, {
  String? sellerId,
  String? storeSlug,
  String? orderId,
}) async {
  try {
    final Conversation conv =
        await ref.read(messagesRepositoryProvider).startConversation(
              sellerId: sellerId,
              storeSlug: storeSlug,
              orderId: orderId,
            );
    if (!context.mounted) return;
    if (conv.id.isNotEmpty) {
      context.push('/messages/${conv.id}');
    } else {
      context.push('/messages');
    }
  } catch (_) {
    if (!context.mounted) return;
    showAppSnack(context, context.l10n.t('something_went_wrong'));
  }
}

class MessagesScreen extends ConsumerWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AsyncValue<List<Conversation>> async =
        ref.watch(conversationsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('messages_title'))),
      body: async.when(
        loading: () => const _MessagesSkeleton(),
        error: (Object e, StackTrace _) => ErrorState(
          message: e is ApiFailure
              ? e.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
          onRetry: () => ref.invalidate(conversationsProvider),
        ),
        data: (List<Conversation> items) {
          if (items.isEmpty) {
            return EmptyState(
              icon: LucideIcons.messageCircle,
              title: l10n.t('messages_empty_title'),
              body: l10n.t('messages_empty_body'),
              actionLabel: l10n.t('explore_products'),
              onAction: () => context.go('/explore'),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(conversationsProvider),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              itemCount: items.length,
              separatorBuilder: (BuildContext context, int index) =>
                  const SizedBox(height: 10),
              itemBuilder: (BuildContext context, int index) {
                final Conversation c = items[index];
                final String name = c.counterpartName.isNotEmpty
                    ? c.counterpartName
                    : c.storeName;
                return Material(
                  color: VColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: VColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => context.push('/messages/${c.id}'),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: VColors.primaryLight,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: c.sellerLogoUrl.isNotEmpty && !c.isSellerSide
                                ? AppNetworkImage(
                                    url: c.sellerLogoUrl,
                                    width: 48,
                                    height: 48,
                                    cacheWidth: 200,
                                    fallbackLabel: name,
                                  )
                                : Center(
                                    child: Text(
                                      name.isNotEmpty
                                          ? name.characters.first.toUpperCase()
                                          : '?',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: VColors.primary,
                                        fontSize: 17,
                                      ),
                                    ),
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    color: VColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  c.orderNumber.isNotEmpty
                                      ? '${c.orderNumber} · ${c.lastMessageBody}'
                                      : c.lastMessageBody,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: c.unreadCount > 0
                                        ? VColors.text
                                        : VColors.muted,
                                    fontWeight: c.unreadCount > 0
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (c.unreadCount > 0) ...<Widget>[
                            const SizedBox(width: 8),
                            Container(
                              constraints: const BoxConstraints(
                                  minWidth: 22, minHeight: 22),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              decoration: const BoxDecoration(
                                color: VColors.clay,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                '${c.unreadCount}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _MessagesSkeleton extends StatelessWidget {
  const _MessagesSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.all(16),
      children: <Widget>[
        SkeletonBox(height: 76, radius: 14),
        SizedBox(height: 10),
        SkeletonBox(height: 76, radius: 14),
        SizedBox(height: 10),
        SkeletonBox(height: 76, radius: 14),
      ],
    );
  }
}

class ConversationScreen extends ConsumerStatefulWidget {
  const ConversationScreen({super.key, required this.conversationId});

  final String conversationId;

  @override
  ConsumerState<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends ConsumerState<ConversationScreen> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  bool _sending = false;
  StreamSubscription<Map<String, dynamic>>? _streamSub;
  Timer? _typingClear;
  String? _typingName;
  int _lastTypingSentMs = 0;

  @override
  void initState() {
    super.initState();
    _streamSub = ref
        .read(messagesRepositoryProvider)
        .streamEvents()
        .listen(_onStreamEvent);
  }

  void _onStreamEvent(Map<String, dynamic> ev) {
    if (!mounted) return;
    final String cid = '${ev['conversation_id'] ?? ''}';
    if (cid != widget.conversationId) return;
    final String type = '${ev['type'] ?? ''}';
    if (type == 'message' || type == 'read') {
      ref.invalidate(conversationProvider(widget.conversationId));
      ref.invalidate(conversationsProvider);
      _jumpToBottom();
    } else if (type == 'typing') {
      final String myName = ref.read(authProvider).user?.name ?? '';
      final String name = '${ev['name'] ?? ''}';
      if (myName.isNotEmpty && name == myName) return;
      final AppLocalizations l10n = context.l10n;
      setState(() {
        _typingName = name.isEmpty
            ? l10n.t(
                'is_typing', <String, String>{'name': l10n.t('messages_title')})
            : l10n.t('is_typing', <String, String>{'name': name});
      });
      _typingClear?.cancel();
      _typingClear = Timer(const Duration(seconds: 4), () {
        if (mounted) setState(() => _typingName = null);
      });
    }
  }

  void _onInputChanged(String value) {
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (value.trim().isEmpty || now - _lastTypingSentMs < 2500) return;
    if (_lastTypingSentMs == 0 || now - _lastTypingSentMs >= 2500) {
      _lastTypingSentMs = now;
      ref
          .read(messagesRepositoryProvider)
          .sendTyping(widget.conversationId)
          .catchError((Object _) {});
    }
  }

  @override
  void dispose() {
    _streamSub?.cancel();
    _typingClear?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _jumpToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> _send() async {
    final String text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(messagesRepositoryProvider)
          .sendMessage(widget.conversationId, text);
      _input.clear();
      ref.invalidate(conversationProvider(widget.conversationId));
      ref.invalidate(conversationsProvider);
      _jumpToBottom();
    } catch (_) {
      if (mounted) {
        showAppSnack(context, context.l10n.t('something_went_wrong'));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final AsyncValue<ConversationDetail> async =
        ref.watch(conversationProvider(widget.conversationId));
    final String myId = ref.watch(authProvider).user?.id ?? '';
    return Scaffold(
      appBar: AppBar(
        title: Text(
          async.maybeWhen(
            data: (ConversationDetail d) =>
                d.conversation.counterpartName.isNotEmpty
                    ? d.conversation.counterpartName
                    : l10n.t('messages_title'),
            orElse: () => l10n.t('messages_title'),
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        bottom: async.maybeWhen(
          data: (ConversationDetail d) => d.conversation.orderNumber.isNotEmpty
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(22),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      l10n.t('order_number', <String, String>{
                        'number': d.conversation.orderNumber,
                      }),
                      style:
                          const TextStyle(color: VColors.muted, fontSize: 12.5),
                    ),
                  ),
                )
              : null,
          orElse: () => null,
        ),
      ),
      body: async.when(
        loading: () => const _MessagesSkeleton(),
        error: (Object e, StackTrace _) => ErrorState(
          message: e is ApiFailure
              ? e.friendlyMessage(l10n)
              : l10n.t('something_went_wrong'),
          onRetry: () =>
              ref.invalidate(conversationProvider(widget.conversationId)),
        ),
        data: (ConversationDetail detail) {
          _jumpToBottom();
          return Column(
            children: <Widget>[
              Expanded(
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  itemCount: detail.messages.length,
                  itemBuilder: (BuildContext context, int index) {
                    final ChatMessage m = detail.messages[index];
                    final bool mine = m.senderId == myId && myId.isNotEmpty;
                    return Align(
                      alignment: mine
                          ? AlignmentDirectional.centerEnd
                          : AlignmentDirectional.centerStart,
                      child: Container(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
                        ),
                        margin: EdgeInsetsDirectional.only(
                          bottom: 8,
                          start: mine ? 48 : 0,
                          end: mine ? 0 : 48,
                        ),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 9),
                        decoration: BoxDecoration(
                          color: mine ? VColors.primary : VColors.surfaceAlt,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: mine
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              m.body,
                              style: TextStyle(
                                color: mine ? Colors.white : VColors.text,
                                fontSize: 14,
                                height: 1.4,
                              ),
                            ),
                            if (mine) ...<Widget>[
                              const SizedBox(height: 3),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Text(
                                    l10n.t(m.readAt != null
                                        ? 'message_read'
                                        : 'message_sent'),
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(width: 3),
                                  Icon(
                                    m.readAt != null
                                        ? LucideIcons.checkCheck
                                        : LucideIcons.check,
                                    size: 11,
                                    color: Colors.white70,
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (_typingName != null)
                Container(
                  width: double.infinity,
                  color: VColors.surface,
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 2),
                  child: Text(
                    _typingName!,
                    style: const TextStyle(
                      color: VColors.muted,
                      fontSize: 12,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              Container(
                decoration: const BoxDecoration(
                  color: VColors.surface,
                  border: Border(top: BorderSide(color: VColors.border)),
                ),
                padding: EdgeInsets.fromLTRB(
                    12, 8, 12, 8 + MediaQuery.of(context).viewPadding.bottom),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _input,
                        textInputAction: TextInputAction.send,
                        onChanged: _onInputChanged,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: l10n.t('message_hint'),
                          filled: true,
                          fillColor: VColors.surfaceAlt,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: const BorderSide(
                                color: VColors.primary, width: 1.2),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 11),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: _sending ? null : _send,
                      borderRadius: BorderRadius.circular(24),
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: _sending ? VColors.mineral : VColors.primary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(LucideIcons.sendHorizontal,
                            color: Colors.white, size: 19),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
