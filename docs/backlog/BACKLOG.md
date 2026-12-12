# StyleBook Partner App — Backlog

## Backlog

| ID | Title | Priority | Phase | Status | Branch | Blockers | Owner |
|---|---|---|---|---|---|---|---|
| P-01a | Sign in core (tokens, session, interceptors, formatters, router guard) | M | 1 | done (committed fb2042f) | feature/p01-sign-in | None | dev |
| P-01b | Step-up OTP, role table, Email tab removal, token/ARB fixes | M | 1 | done (folded into P-01d, fdf406f) | feature/p01-sign-in | None | dev |
| P-01d | Username + password sign-in, backend-enforced OTP step-up, forced password change (plan Rev 3) | M | 1 | done (merged to dev bbdf050) | feature/p01-sign-in | Follow-ups: Retry on offline verify re-sends SMS; multi-salon picker; older `sb_theme.dart` literals | pm |
| P-01c | Hand-off: update P-02/P-03/P-04 specs for worker-first landing, inline Accept/Decline, Day-view default (step 9b) | M | 1 | done (specs updated; plans P-02/03/04 still contradict, see Decisions 6) | docs only | None | pm |
| P-02a | Today: adaptive shell (sidebar/floating nav) + `sb_ui` components (SbStatCard, SbSecondaryButton, SbDangerButton, SbCountPill, SbSectionHeader, SbSkeleton, SbEmptyState, SbAvatar) | M | 1 | in-review | feature/p02-today | None | pm |
| P-02b | Today: data layer (`/v1/partner/today`, booking actions repo, idempotency key per attempt), controller, polling | M | 1 | in-review | feature/p02-today | Gap 1 (action wire values are assumed) | pm |
| P-02c | Today: phone UI to PNG, request card, accept/decline panel, states | M | 1 | in-review | feature/p02-today | Decline disabled (`kDeclineReasonSupported = false`) until Gap 1 | pm |
| P-02d | Today: tablet layout, offline cache banner, goldens 390/1280, ARB | M | 1 | in-review | feature/p02-today | None | pm |
| P-02e | Today: specialist "My bookings" + All staff / Me switch (behind `staffId != null`) | M | 1 | blocked | feature/p02-today | Partly built; Backend Gap A (`staff_id`, `member_type` in `PartnerUserOut`) | dev |
| P-03 | Calendar (Day/week/list, staff columns) | M | 1 | todo | feature/p03-calendar | P-01, P-02 | dev |
| P-04 | Booking detail (Side panel / bottom sheet) | M | 1 | todo | feature/p04-booking-detail | P-02 | dev |
| P-05 | Move / no-show / message | M | 1 | todo | feature/p05-move-noshow-message | P-04 | dev |
| P-06 | New booking (Walk-in/client modal/sheet) | M | 1 | todo | feature/p06-new-booking | P-03 | dev |
| P-09 | Staff list (Today's status) | M | 2 | todo | feature/p09-staff | P-01 | dev |
| P-10 | Add staff | M | 2 | todo | feature/p10-add-staff | P-09 | dev |
| P-11 | Staff detail (Hours, breaks, services) | M | 2 | todo | feature/p11-staff-detail | P-09 | dev |
| P-12 | Leave requests (Approve/decline) | M | 2 | todo | feature/p12-leave-requests | P-09 | dev |
| P-08 | Services and prices | M | 2 | todo | feature/p08-services-and-prices | P-01 | dev |
| P-21 | Settings (Booking rules, hours, holidays) | M | 2 | todo | feature/p21-settings | P-01 | dev |
| P-13 | Gallery (Grid, specialist filter, upload) | M | 3 | todo | feature/p13-gallery | P-01 | dev |
| P-14 | Photo detail (Tags, salon visibility, delete) | M | 3 | todo | feature/p14-photo-detail | P-13 | dev |
| P-15 | Orders (Fulfillment pipeline, pickup code) | M | 3 | todo | feature/p15-orders | P-01 | dev |
| P-16 | Inventory (Stock table, alerts, adjustments) | M | 3 | todo | feature/p16-inventory | P-01 | dev |
| P-17 | Earnings (Gross/fee/commission/net, chart) | M | 4 | todo | feature/p17-earnings | P-01 | dev |
| P-18 | Reviews (Rating, reply with AI draft) | M | 4 | todo | feature/p18-reviews | P-01 | dev |
| P-07 | Clients (Record, spend, visits, notes) | S | 4 | todo | feature/p07-clients | P-01 | dev |
| P-19 | AI Studio (Post builder, captions) | S | 5 | todo | feature/p19-ai-studio | P-01 | dev |
| P-20 | Clients due back (Nudge list) | S | 5 | todo | feature/p20-clients-due-back | P-07 | dev |
| P-22 | More (Phone navigation hub) | M | 1 | todo | feature/p22-more-phone | P-01 | dev |

---

## Decisions and Risks

1. **Gap 1 (closed by decision, plan Rev 2):** No email/password login and no sign-up. Accounts are admin-created on request. Remove `kEmailSignInEnabled` and all Email tab code (P-01b). Open: confirm admin request process with backend.
1b. **Decision (product owner, 2026-11-21): sign-in is username + password.** Reverses plan Rev 2 (OTP-only). Verified against openapi.json: no partner username/password endpoint, no `username` field, no password reset/change. `/v1/admin/auth/login` is admin-only (TOTP) and must not be used. Spec assumes proposed `POST /v1/partner/auth/login`. **Backend must provide:** endpoint + request/response, error codes (invalid credentials, locked, 429 `retry_after`, no salon access), who creates credentials, password policy, first-login/reset flow, lockout thresholds, and OTP verify for a signed-in user without issuing new tokens (step-up). Also: instructions doc lines 21, 59 and US-P-00a still say OTP/email; `UserOut.phone` is nullable so step-up fails for users without a phone. Do not build P-01d until the contract is confirmed; P-01b (step-up, role table, cleanup) can proceed.
1c. **Update 2026-11-21: backend contract now live** (`docs/api/openapi.json` refreshed; only additions). `POST /v1/partner/auth/login` (username+password) returns a LIMITED session (calendar view only); `POST /v1/partner/auth/otp/send` + `/otp/verify` upgrade to a FULL session with a NEW token pair (replace stored tokens); `POST /v1/partner/auth/password/change` (full session; forced when `must_change_password`). Accounts and temp passwords are admin-created (`/v1/admin/salons/{id}/accounts`). Consequences: step-up is now backend-enforced (closes Gap 7 below; replaces local `stepUpUntil`); new first-login change-password screen; error branching by `code` (INVALID_CREDENTIALS, ACCOUNT_LOCKED, NOT_SALON_MEMBER, OTP_INVALID/EXPIRED...). Decision 1b blocker is lifted. Still to confirm: refresh keeps tier?, role granularity (owner|staff vs manager/specialist), `staff_id` in `PartnerUserOut`.
1a. **Gap 7 (superseded by 1c) (step-up enforcement):** Step-up OTP gate is UX-only until backend adds a step-up token/claim. SMS cost per step-up to be confirmed.
2. **Gap 2 (Salon Role & Staff ID in User Response):** `/v1/me` role string defaults to `client` and lacks explicit salon tenancy/role claims. Plan falls back to checking `owner|manager|specialist` strings; non-salon roles yield `NoSalonAccess`.
3. **Gap 3 (Salon Context):** Using `/v1/partner/settings` to bootstrap salon ID, name, and timezone.
4. **Idempotency Header:** Not documented in openapi.json. Client will add standard `Idempotency-Key` (UUIDv4) on mutation calls.
6. **Plans vs specs (from P-01c):** `docs/_plans/P-02`, `P-03`, `P-04` still say specialists have no Accept/Decline, P-02 has no All staff / Me switch or "My bookings" title, P-03 defaults to Everyone and has no phone Week/List switch. Plans must be updated before dev starts those items.
7. **New API gaps:** (a) own `staff_id` + salon role is a HARD blocker for P-02/03/04 (Gap 2); (b) `/v1/partner/today` `staff_id` filter semantics (does it filter `needs_action`?); (c) can a specialist call `POST /v1/partner/bookings/{id}/{action}` (accept/decline)? Specs handle 403; (d) phone Week/List layout has no design, needs UX input.
5. **Token Refresh Rotation:** Refresh response issues both new access and refresh tokens; `TokenStorage` persists both.
8. **P-01 dev report (2026-11-21):** built per Rev 3; commits 65ba6fd, c914199, dba649a, fdf406f. Deviations: shows `phone_masked` from the OTP send response (spec) although the plan said none; "Forgot password?" is a muted line (plan) not a sheet (spec); Cancel on Verify only fails the parked call until the limited-route list (Gap E) exists; time zone fixed to `Asia/Colombo` (Gap C). Not done: offline-disabled buttons, OTP wrong-code shake, backspace focus, push registration. Minor: a few formatting-only diffs; leftover border/alpha literals in `sb_ui`; `/v1/partner/auth/password/change` has no security scheme in openapi though spec says Bearer.
9. **Open backend asks:** A `staff_id`+`member_type` in `PartnerUserOut` (blocks P-02/03/04); B tier after refresh; C salon time zone for staff; D manager vs specialist; E limited-session endpoint list; 409 no-phone needs a `code`.
10. **P-01 review (2026-11-21): approve with changes, 0 blockers.** Fix list for dev (P-01e): **M1** `signOut` must clear tokens + cached user BEFORE the best-effort logout POST (offline sign-out can restore the session; a late clear can wipe a new sign-in); m1 `expire()` no-op unless signed in; m2 missing refresh token on cold start -> unauthenticated; m3 shared refresh path or comment; m4 password-change retry loses the snackbar and typed values when step-up replaces the screen; m5 sync spec AC 11 with the plan ("Forgot password?" muted line) or build the sheet; m6 delete `Phone.toE164` + tests; m7 delete 12 stale golden `failures/` PNGs, ignore `**/failures/`; m8 add 1280 goldens for verify and change-password; m10 font weights/opacity/alpha/border/gradient literals -> tokens, stale `confirmError`, disabled Retry, `late final` in controllers, unawaited `saveCachedUser`. Add tests: failed/offline sign-out, late 401 after sign-out, step-up during password change.
11. **Multi-salon (m9):** app always uses `salons.first` for `X-Salon-Id`; a multi-salon user silently works in the wrong salon. Hard dependency before any multi-salon rollout; salon picker needs a PM decision.
12. **Generated l10n:** `app_localizations*.dart` are tracked but regenerated on every build (format-only diff). Decision: untrack and gitignore them (derived from `app_en.arb`).
13. **P-02 plan Rev 2 (2026-11-21):** aligned to spec + P-01 Rev 3 names. Branch `feature/p02-today` from `dev` AFTER P-01 merges (never from the P-01 branch). Decisions needed: (a) interim specialist view when `staffId == null`: proposed blocking "My bookings is not available yet" empty state instead of salon-wide data; (b) one branch with one review per sub-task, or separate branches. Backend asks: Gap A, Gap 1 (action wire values + decline reason body), Gap 11 (`staff_id` filter vs `needs_action`), Gap 12 (specialist 403 on accept/decline). P-03/P-04 plans still contradict their specs (decision 6).
14. **P-02 status (2026-12-10):** P-02a-d are built with tests and 390/1280 goldens on `feature/p02-today`, awaiting one code review of the branch. `flutter analyze` clean, 309 tests pass. Not yet checked: goldens against the `mobile/` PNGs, and the rest of the definition of done. P-02e stays blocked on Gap A. Decline remains off until the backend defines the action values and decline reason body.
15. **P-02 code review (2026-12-10): rejected.** To fix: B1 sidebar unreadable (white on light); M1 failed scope switch leaves endless skeleton; M2 idempotency key shared across actions; M3 late refresh overwrites newer data; M4 AC 7a sort/highlight incomplete; M5 phone UI differs from design; M6 weak tests; plus decline form wiped on failed refresh and Confirm enabled offline. Minor findings remain open. Open question: Check in has no button (defer to P-04?).
16. **P-02 review fixes (2026-12-12):** B1, M1-M6, decline form wipe and offline Confirm are fixed in the working tree (uncommitted). `flutter analyze` clean, 343 tests pass. Awaiting re-review. Minor findings and the Check in question remain open.
17. **P-02 re-review (2026-12-12): rejected.** B1, M1, M2, M4-M6 and the decline fixes pass. To fix: superseded load overwrites newer data (M3); offline fallback restores a removed card; no gap under stat cards on wide screens; skeleton flash when polling in error state; weak large-text test; untested cache guard; highlight corners in the Up next card (unverified).
18. **P-02 re-review fixes (2026-12-12):** all seven fixed; analyze clean, 361 tests pass. Before merge: check Today with real fonts against the `mobile/` PNGs.
