import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../auth/application/providers.dart';
import '../../application/message_controller.dart';
import '../../data/messaging_repository.dart';

/// The API's limit on one message.
const _maxLength = 2000;

/// The thread with a client. Inside the wide panel it grows with the panel's own scrolling; with
/// [fill] (the phone sheet) the messages scroll above a fixed composer.
class MessageThread extends ConsumerStatefulWidget {
  const MessageThread({super.key, required this.userId, required this.name, required this.onClose, this.fill = false});
  final String userId;
  final String name;
  final VoidCallback onClose;
  final bool fill;

  @override
  ConsumerState<MessageThread> createState() => _MessageThreadState();
}

class _MessageThreadState extends ConsumerState<MessageThread> {
  final _text = TextEditingController();

  @override
  void initState() {
    super.initState();
    _text.addListener(() => ref.read(messageProvider(widget.userId).notifier).textChanged(_text.text));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final sent = _text.text;
    final ok = await ref.read(messageProvider(widget.userId).notifier).send(sent);
    // Keep anything typed while it was on its way.
    if (ok && mounted && _text.text == sent) _text.clear();
  }

  String _errorText(AppLocalizations l10n, Object error) => switch (error) {
    ApiError(isOffline: true) => l10n.messageOffline,
    ApiError(status: 403, code: 'THREAD_FORBIDDEN') => l10n.messageNotAllowed,
    ApiError(:final message) => message,
    _ => '$error',
  };

  Widget _bubble(AppLocalizations l10n, ChatMessage m) {
    final user = ref.read(currentUserProvider);
    final mine = m.senderRole == 'salon';
    final sender = switch (m.senderRole) {
      'system' => l10n.messageSystem,
      'salon' => m.senderId == user?.id ? l10n.messageYou : m.senderName ?? l10n.messageSalon,
      _ => m.senderName ?? l10n.messageClient,
    };
    return SbMessageBubble(
      key: ValueKey(m.id),
      text: m.isImage && m.content.isEmpty ? l10n.messagePhoto : m.content,
      time: SbFormat.dateTime(m.createdAt, timeZone: user?.timeZone ?? SessionUser.defaultTimeZone),
      sender: sender,
      mine: mine,
      system: m.senderRole == 'system',
      showSender: mine && m.senderId != user?.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final provider = messageProvider(widget.userId);
    ref.listen(provider, (previous, next) {
      final delivered = next.value?.delivered;
      if (delivered != null && delivered != previous?.value?.delivered && _text.text.trim() == delivered) _text.clear();
    });
    final value = ref.watch(provider);
    final state = value.isLoading ? null : value.value;

    final title = Row(
      children: [
        Expanded(
          child: Semantics(header: true, child: Text(l10n.messageTitle(widget.name), style: context.text.titleLarge)),
        ),
        IconButton(
          onPressed: widget.onClose,
          constraints: const BoxConstraints(minWidth: SbTokens.minTouch, minHeight: SbTokens.minTouch),
          icon: Icon(Icons.close, semanticLabel: l10n.close),
        ),
      ],
    );

    final Widget body;
    if (state == null) {
      body = value.hasError && !value.isLoading
          ? SbErrorBanner(
              message: _errorText(l10n, value.error!),
              retryLabel: l10n.retry,
              onRetry: () => ref.read(provider.notifier).retry(),
            )
          : Semantics(
              label: l10n.loading,
              child: const Column(
                children: [
                  SbSkeleton(height: SbTokens.buttonHeight),
                  SizedBox(height: SbTokens.gap8),
                  SbSkeleton(height: SbTokens.buttonHeight),
                ],
              ),
            );
    } else {
      // Newest first, as the list below is read from the bottom up.
      final items = <Widget>[
        if (state.messages.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: SbTokens.gap16),
            child: Text(l10n.messageEmpty, textAlign: TextAlign.center, style: context.text.bodySmall),
          ),
        for (final m in state.messages) _bubble(l10n, m),
        // The link under it is the retry.
        if (state.pageError case final error?) SbErrorBanner(message: _errorText(l10n, error)),
        if (state.nextCursor != null)
          Center(
            child: SbTextLink(
              text: l10n.messageLoadEarlier,
              enabled: !state.loadingEarlier,
              onTap: () => ref.read(provider.notifier).loadEarlier(),
            ),
          ),
      ];
      body = widget.fill
          ? ListView(reverse: true, children: items)
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: items.reversed.toList());
    }

    return Column(
      mainAxisSize: widget.fill ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title,
        const SizedBox(height: SbTokens.gap8),
        if (widget.fill) Expanded(child: body) else body,
        if (state != null) ...[
          const SizedBox(height: SbTokens.gap8),
          if (state.error case final error?) ...[
            // No Retry while the API asks to wait: it would do nothing.
            SbErrorBanner(
              message: _errorText(l10n, error),
              retryLabel: l10n.retry,
              onRetry: state.blocked ? null : _send,
            ),
            const SizedBox(height: SbTokens.gap8),
          ] else if (state.offline) ...[
            SbErrorBanner(message: l10n.messageOffline),
            const SizedBox(height: SbTokens.gap8),
          ],
          SbComposer(
            controller: _text,
            hint: l10n.messageFieldHint,
            sendLabel: l10n.messageSend,
            maxLength: _maxLength,
            sending: state.sending,
            enabled: !state.offline && !state.blocked,
            onSend: (_) => _send(),
          ),
          Text(l10n.messageHint, style: context.text.bodySmall),
        ],
      ],
    );
  }
}
