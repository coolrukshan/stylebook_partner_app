import 'package:flutter/material.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../today_labels.dart';

/// In-place decline form: pick a reason (Other needs text), then confirm in danger style.
class DeclinePanel extends StatefulWidget {
  const DeclinePanel({
    super.key,
    required this.busy,
    required this.onConfirm,
    required this.onBack,
    this.enabled = true,
    this.errorText,
  });
  final bool busy;

  /// False while offline: the form stays, Confirm does not.
  final bool enabled;
  final ValueChanged<String> onConfirm;
  final VoidCallback onBack;
  final String? errorText;

  static const maxOtherLength = 200;

  @override
  State<DeclinePanel> createState() => _DeclinePanelState();
}

class _DeclinePanelState extends State<DeclinePanel> {
  final _other = TextEditingController();
  int? _selected;

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  static const _otherIndex = 3;

  String? _reason(List<String> reasons) {
    final i = _selected;
    if (i == null) return null;
    if (i == _otherIndex) {
      final t = _other.text.trim();
      return t.isEmpty ? null : t;
    }
    return reasons[i];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final reasons = [
      l10n.reasonFullyBooked,
      l10n.reasonSpecialistUnavailable,
      l10n.reasonServiceNotOffered,
      l10n.reasonOther,
    ];
    final reason = _reason(reasons);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.declineReasonLabel, style: context.text.labelMedium),
        const SizedBox(height: SbTokens.gap8),
        SbReasonChips(
          reasons: reasons,
          selected: _selected,
          onSelected: widget.busy ? (_) {} : (i) => setState(() => _selected = i),
        ),
        if (_selected == _otherIndex) ...[
          const SizedBox(height: SbTokens.gap12),
          SbTextField(
            controller: _other,
            hint: l10n.reasonOtherHint,
            maxLength: DeclinePanel.maxOtherLength,
            textCapitalization: TextCapitalization.sentences,
            enabled: !widget.busy,
            errorText: widget.errorText,
            onChanged: (_) => setState(() {}),
          ),
        ] else if (widget.errorText != null) ...[
          const SizedBox(height: SbTokens.gap8),
          Text(widget.errorText!, style: context.text.bodySmall!.copyWith(color: SbColors.danger)),
        ],
        const SizedBox(height: SbTokens.gap12),
        _actions(context, l10n, reason),
      ],
    );
  }

  Widget _actions(BuildContext context, AppLocalizations l10n, String? reason) {
    final confirm = SbDangerButton(
      label: l10n.confirmDecline,
      loading: widget.busy,
      onPressed: reason == null || !widget.enabled ? null : () => widget.onConfirm(reason),
    );
    final back = SbSecondaryButton(label: l10n.back, onPressed: widget.busy ? null : widget.onBack);
    if (isLargeText(context)) {
      return Column(children: [confirm, const SizedBox(height: SbTokens.gap8), back]);
    }
    return Row(
      children: [
        Expanded(child: confirm),
        const SizedBox(width: SbTokens.gap8),
        Expanded(child: back),
      ],
    );
  }
}
