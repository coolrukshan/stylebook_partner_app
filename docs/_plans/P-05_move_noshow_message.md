# P-05 Move / no-show / message: Implementation Plan (Rev 2, checked against the backend 2026-12-16)
- Spec: [docs/_specs/P-05_move_noshow_message.md](../_specs/P-05_move_noshow_message.md)
- PNGs: `mobile/P-05_move_booking.png`, `mobile/P-05_no_show_confirm.png`
- Backend checked: StylebookAPI `feature/partner-booking-detail`. Rev 1 is superseded in full.
- Branch: `feature/p05-move-noshow-message` (from local `dev`, which holds P-04). No pull, merge or push.

## 1. What the server really does
| Topic | Finding |
|---|---|
| Move | `POST /v1/partner/bookings/{id}/move` `{new_staff_id?, new_date?, new_start_time?}`. `confirmed` only. Does not count as a reschedule. Notifies `booking.user_id`. |
| Move checks | Other bookings and holds only. No working hours, breaks, leave, past time or specialist capability. `new_staff_id` alone runs **no** conflict check, so the app always sends date and time. |
| Move shape | Rewrites every segment back to back, and `new_staff_id` replaces the staff of every segment. |
| No-show | `POST .../no_show` `{confirm_fee: true, reason?}`. `confirm_fee` is **required**. Allowed from `confirmed` and `checked_in`. **No time rule.** Fee = salon percent, capped by a platform maximum. Records the fee; no charge is made here. |
| Slots | `POST /v1/availability/slots` accepts a staff token. The booking being moved **blocks its own time** (no exclude parameter). Times within 60 minutes and past 60 days are refused or omitted. |
| Slot length | Built from `service_id`, `option_id`, `addon_ids`; booking segments expose only `service_id`. |
| Threads | `POST /v1/threads {salon_id, user_id}`: owner and active staff with `can_chat`. `user_id` equal to the caller is treated as the client path. |
| Messages | `GET` returns `{items, next_cursor}` newest first; `POST {content, msg_type, idempotency_key}`; max 2000 characters; 30 per minute. No SMS (push only). |
| Settings, staff list | `GET /v1/partner/settings` and `/v1/partner/staff` are open to any salon member. |

## 2. Decisions
- **No-show visibility:** `allowed_actions` and role, plus spec AC 9 (start time passed, salon clock), because the server does not enforce it.
- **No-show text:** the fee line says "up to N%" (the platform cap may lower it). If settings fail, no percent.
- **Move visibility:** `allowed_actions` and role, and only for a one-person, one-specialist salon visit whose steps run back to back (not home, group or split).
- **Short slots:** if the returned `duration_minutes` is shorter than the booking, show no times and say why (add-ons or options cannot be sent).
- **Own-time block:** say that times overlapping the current booking are not listed. Do not add them client-side.
- **Specialist selector:** wide screens only (spec §3); uses the staff list; an ineligible choice shows the API message.
- **Message visibility:** `client_is_account_holder` and `user_id` is not the signed-in user. Otherwise the thread could be with a colleague or the wrong person.
- **Roles:** specialists get no Move or No-show (no "manager rights" claim exists). "Message on their own bookings only" is coded but has no effect today: the session never sets `staff_id`, so a specialist sees Message on every booking. Every non-owner, managers included, is treated as a specialist (see BACKLOG decision 25).
- **Call:** not built (no phone number in the API).
- **Toasts:** "Booking moved", inline in the sheet (a snack bar would sit under the modal sheet). No "client notified" claim.
- **Retries:** booking actions ignore `Idempotency-Key`; a lost no-show reply returns 409 and the booking is reloaded.

## 3. Files
- `lib/shared/availability/availability_repository.dart` (shared with P-06)
- `features/booking_detail/data/`: `messaging_repository.dart`, `salon_info_repository.dart` (no-show percent, staff), `booking_actions_repository.dart` (move and no-show bodies), `models/booking_action.dart` (`move`, `noShow`)
- `features/booking_detail/application/`: `move_providers.dart`, `message_controller.dart`, `booking_detail_controller.dart` (visibility, bodies, 404 drops the offline copy)
- `features/booking_detail/presentation/widgets/`: `move_panel.dart`, `no_show_panel.dart`, `message_thread.dart`; `booking_sheet.dart`
- `sb_ui`: `SbMessageBubble`, `SbComposer`, `SbSecondaryButton.compact`, `SbTextField` multi-line. Slot chips reuse `SbChoiceChip(amber: true)`.

## 4. Tests (written first)
Repositories (paths and bodies), visibility rules, controller (move, no-show, 404 cache), message controller (open, pages, retry key, offline, 403, 429), widget tests for each panel and state, roles, text at 200%, 44 px.
Goldens: `move_panel_390`, `move_panel_1280`, `no_show_confirm_390`, `message_sheet_390`.

## 5. Gaps for the backend
See BACKLOG decision 25.
