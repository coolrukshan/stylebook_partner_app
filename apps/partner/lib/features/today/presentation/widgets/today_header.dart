import 'package:flutter/material.dart';
import 'package:sb_core/sb_core.dart';
import 'package:sb_ui/sb_ui.dart';

import '../../../../l10n/app_localizations.dart';

/// Eyebrow (salon name), title and the account avatar. Specialists see "My bookings".
class TodayHeader extends StatelessWidget {
  const TodayHeader({super.key, required this.user, required this.title, this.trailing});
  final SessionUser user;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(user.salonName, style: context.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: SbTokens.gap4),
              Semantics(header: true, child: Text(title, style: context.text.headlineMedium)),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: SbTokens.gap12), trailing!],
        const SizedBox(width: SbTokens.gap12),
        SbAvatar(name: user.fullName, semanticLabel: '${l10n.semAvatar}, ${user.fullName}'),
      ],
    );
  }
}
