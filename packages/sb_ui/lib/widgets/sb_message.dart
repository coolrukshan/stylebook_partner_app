import 'package:flutter/material.dart';

import '../theme/sb_theme.dart';
import 'sb_buttons.dart';
import 'sb_text_field.dart';

/// One chat message. [mine] sits right on amber tint; [system] notes are centred and plain.
class SbMessageBubble extends StatelessWidget {
  const SbMessageBubble({
    super.key,
    required this.text,
    required this.time,
    required this.sender,
    this.mine = false,
    this.system = false,
    this.showSender = false,
  });

  final String text;
  final String time;

  /// Who wrote it; spoken, and printed above the text when [showSender] is set.
  final String sender;
  final bool mine;
  final bool system;
  final bool showSender;

  @override
  Widget build(BuildContext context) {
    final bubble = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: system
          ? CrossAxisAlignment.center
          : (mine ? CrossAxisAlignment.end : CrossAxisAlignment.start),
      children: [
        if (showSender && !system) Text(sender, style: context.text.labelSmall),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: SbTokens.gap12, vertical: SbTokens.gap8),
          decoration: system
              ? null
              : BoxDecoration(
                  color: mine ? SbColors.amberTint : SbColors.soft,
                  borderRadius: BorderRadius.circular(SbTokens.rCard),
                ),
          child: Text(
            text,
            textAlign: system ? TextAlign.center : null,
            style: system ? context.text.bodySmall : context.text.bodyMedium,
          ),
        ),
        Text(time, style: context.text.bodySmall),
      ],
    );
    return Semantics(
      container: true,
      label: '$sender: $text, $time',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: SbTokens.gap4),
        child: Align(
          alignment: system
              ? Alignment.center
              : (mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart),
          child: FractionallySizedBox(
            widthFactor: 0.85,
            child: Align(
              alignment: system
                  ? Alignment.center
                  : (mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart),
              child: bubble,
            ),
          ),
        ),
      ),
    );
  }
}

/// Text field with a Send pill. Send is off while there is nothing to send; [onSend] does not
/// clear the field, so a failed message stays for another try.
class SbComposer extends StatelessWidget {
  const SbComposer({
    super.key,
    required this.controller,
    required this.hint,
    required this.sendLabel,
    required this.onSend,
    this.enabled = true,
    this.sending = false,
    this.maxLength,
  });

  final TextEditingController controller;
  final String hint;
  final String sendLabel;
  final ValueChanged<String> onSend;
  final bool enabled;
  final bool sending;
  final int? maxLength;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: controller,
    builder: (context, value, _) {
      final field = SbTextField(
        controller: controller,
        hint: hint,
        maxLength: maxLength,
        minLines: 1,
        maxLines: 4,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
      );
      final send = SbPrimaryButton(
        label: sendLabel,
        compact: true,
        expand: false,
        loading: sending,
        onPressed: enabled && value.text.trim().isNotEmpty ? () => onSend(controller.text) : null,
      );
      // Large text: the button drops under the field instead of squeezing it.
      if (MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            field,
            const SizedBox(height: SbTokens.gap8),
            send,
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: field),
          const SizedBox(width: SbTokens.gap8),
          send,
        ],
      );
    },
  );
}
