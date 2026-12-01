# Pending

Work this repo still owes: unfinished, partly done, blocked, or built but never verified. Companion to [LEARNINGS.md](LEARNINGS.md). LEARNINGS records what we learned and only grows. This file is a live list: items leave it when they are done.

**The 2026-09-25 audit findings stay in [docs/improvements.md](docs/improvements.md)** with their own `#` numbers. Don't copy them here; mark them done there when fixed. This file holds everything else: session leftovers, deferred work, things not verified.

- **Add** an item before ending any turn that leaves work owed. Take the number from "Next number" below and bump it. Never reuse a number.
- **Number clash after a pull:** the committed number wins. Move your uncommitted item to "Next number", note the old number in its Found line, and rename its references after grepping both sides (LEARNINGS → Platform, 2026-10-06).
- **Close** an item by moving it to Closed as one line: date, how it was resolved, and its LEARNINGS entry.
- **Status:** `not started` · `partial` · `blocked` · `needs verification` (built, but `flutter analyze`/`flutter test` on Flutter ≥ 3.44 or a device run not done)
- **Priority:** P1 loses field work or shows the technician something false · P2 real feature gap · P3 cleanup
- **Cross-repo:** the item lives in the repo that owns the fix. The other repo gets a one-line pointer.
- **Sweep and re-verify everything:** run `/pending-sweep` from the workspace root.

<!-- Entry template
### P-000 · <one-line title>
- **Status:** not started · **Priority:** P2 · **Area:** <module>
- **Found:** YYYY-MM-DD (<source: LEARNINGS entry, doc, session>)
- **Done so far:** <what exists already, or —>
- **Left:** <what is still owed>
- **Why deferred:** <out of scope / blocked on X / needs decision>
- **Where:** <path:line, path:line>
- **Next step:** <the first concrete action>
-->

### P-038 · Site records on the phone: never run on a device, screens untested
- **Status:** needs verification · **Priority:** P2 · **Area:** site records (admin app)
- **Found:** 2026-11-19 (built from the server contract `project-field-output.md` §2; see [docs/site-records.md](docs/site-records.md))
- **Done so far:** rules, repository, controller, 3 screens + new-record sheet (photos up to 4, custom fields), digest settings dialog, admin routes/guard/spec, EN+AR strings; `flutter analyze` (no findings in these files) and `flutter test` (1512 pass, incl. `test/site_rules_test.dart`) on Flutter 3.47.2.
- **Left:** (photos are now cached for offline viewing and date fields have a calendar; both still to check on the phone) run on a phone: sign in as a Vendor / Admin, `Make available offline`, airplane mode → create an RFI with 2 photos and a custom field → reconnect → check it arrives once with its photos; a stale move shows in the conflict log; Arabic right-to-left; the Sync Center label for a queued record; widget tests for the three screens (use an in-memory fake repository seam).
- **Why deferred:** no device in the session.
- **Where:** lib/features/site_records/, lib/data/site_records_repository.dart, lib/core/site/site_rules.dart
- **Next step:** build a debug APK pointed at the dev API with a project that has the RFI tool enabled for the test user.


### P-039 · Service on the asset and document types on a work order: never run on a device
- **Status:** needs verification · **Priority:** P2 · **Area:** maintenance orders
- **Found:** 2026-11-30 (web work order card; see [docs/maintenance-orders.md](docs/maintenance-orders.md) §1.0)
- **Done so far:** type label and key types first in `DocumentsTab`; `ServiceHistorySection` on work orders; EN+AR strings; sync manifest lists the URL (server); `flutter analyze` clean on the changed files and `test/asset_service_history_test.dart`, `test/service_history_section_test.dart` pass on Flutter 3.47.2.
- **Left:** run on a phone against a server that has `/asset-info`: open a work order, open the manual, tap the last planned service and last repair, repeat in Arabic and with no signal after a sync. Maintenance records show no service block. Version control is not planned.
- **Why deferred:** no device build in the session.
- **Where:** lib/features/order_detail/service_history_section.dart, lib/features/order_detail/documents_tab.dart
- **Next step:** debug build pointed at the dev API.


Next number: **P-041**

## Open

### P-040 · "Open Settings" on the location check-in card: not yet checked on an iPhone
- **Status:** partial · **Priority:** P2 · **Area:** location gate (`lib/widgets/location_checkin_gate.dart`, `lib/state/checkin_controller.dart`)
- **Found:** 2026-12-01.
- **Done:** button added (en + ar), tests pass, shown on an Android phone (CPH2667); the user reports testing on the phone.
- **Left:** make an iOS build and check: refuse location, Open Settings lands on the app's page, allow, return, Share Location clears the card. With Location Services off for the whole phone, iOS still opens the app's page, so the user must go to Privacy & Security → Location Services by hand.
- **Next step:** run the iOS TestFlight workflow (docs/ios-testflight.md) after the change is pushed.

### P-037 · Certification / BOC readiness inspections: verified on a phone (admin + technician, offline, Arabic) — done
- **Found:** 2026-11-14, building the Certification module (server `../fusion-eco-server/documentation/certification-boc.md`, here [docs/certification-boc.md](docs/certification-boc.md)).
- **Status:** done (2026-11-14) · **Priority:** P1
- **Done:** `boc_rules.dart` + shared vectors (`test/cert_boc_rules_test.dart`), `cert_repository.dart` (per-item queued saves, photos as `QueuedAttachment`s, local overlay), home / item pager / re-inspect screens, routes (+ `kAppRoutePatterns`), dashboard card, queue labels, en/ar keys. `flutter analyze` clean and full `flutter test` green on Flutter 3.47.2.
- **2026-11-14 (later):** the server side ran live end to end (save, defect raised, re-check verifies it, stale replay ignored, submit, sign, issue — server KB `2026-11-14-certification-live-verification`). New `test/cert_offline_queue_test.dart` (real `SyncClient` + `CertRepository`, connectivity switched off/on): with no signal 3 saves queue and nothing leaves the phone; a reload shows the cached copy + the queued answers (latest wins, the queued photo kept as pending); on reconnect the photo uploads first, then the PATCHes replay in save order with the placeholder swapped for the real URL and `attempt`/`clientSavedAt` sent; after an online reload the overlay is empty. Green, analyzer clean.
- **2026-11-14 phone walk (CPH2667, debug build, API over `adb reverse`, signed in as an Admin):** airplane + Wi-Fi + data off → 4 saves on BOC-2026-0001 (OSA-23-001 reading 8 cm, then the same item with a camera photo; OSA-23-002 Unsatisfactory + "raise defect"; FAS-03-004 re-check Satisfactory) — server had none of them; app killed + reinstalled while offline → the answers, "Within limit" and the pending photo were still shown. Signal back → server got all four in order: photo uploaded and linked, defect OSA-23-002 raised, FAS-03-004 defect **closed** (attempt 1, earlier answer in history). Second round: N/A + reason offline, list showed 2/13, reconnect → list became 3/13 with no tap. Found and fixed on the way: admin app had no way into Certification (now `/m/certification` + routes, admin-session queue); two theme crashes; list stale after sync; "1 fixed defects" plural. LEARNINGS "Certification".
- **2026-11-14 technician walk (Balaji, TECH-001):** card "2 checklists" on the technician dashboard; offline ELV-24-001 Satisfactory + ELV-24-002 Unsatisfactory/raise defect → server empty; reconnect → both saved `by Balaji`, defect raised, list 0/12 → 2/12 by itself. The check-in banner (not checked in) did not block the replay.
- **Arabic on the phone:** English workbook text was cut at the wrong end and punctuation/step numbers flipped, counter read "12 / 1" → `dataText()` / `ltrText()` in `cert_visuals.dart` (direction from the text, like web `dir="auto"`); re-checked on the phone. `test/cert_rtl_text_test.dart`.
- **Counts with queued answers:** `CertRepository.assigned()` recounts runs that still have queued writes from the cached run + overlay (`queued: true`), so the list shows 3/13 right after an offline save. Test in `cert_offline_queue_test.dart`.
- Closed. Phone left signed out, English, on the debug build pointing at `localhost:5002` (needs `adb reverse tcp:5002 tcp:5002`).

### P-036 · Arabic: rest of the RTL/typography audit (2026-11-10), plus a phone check of the translated screens
- **Status:** partial · **Priority:** P2 · **Area:** i18n, theme, inspections, sync
- **Found:** 2026-11-10 (Arabic audit of every page)
- **Done so far:** translated the inspection list + form (were all English), Sync Center / conflict panel queue labels (`core/offline/mutation_label_text.dart` translates the stored English label when drawn, so already-queued writes show Arabic too; order-group titles use `OrderType.displayLabel`), the day-card refusal text, the AI chat "no response" fallback, and added the missing `common.pull_down_to_retry`. 103 keys added to both `en.json`/`ar.json` (3513 each). `flutter analyze` on the changed files clean, related tests pass (Flutter 3.47.2). Checked: gas-verdict and AR error `message`s are never drawn (UI uses keys), so left as is.
- **2026-11-10 (later):** owner: "all the text uses the font Montserrat, no other font". Montserrat (400–900 + italic, OFL) bundled in `assets/fonts/montserrat/`, `google_fonts` dropped, both themes set `fontFamily: 'Montserrat'`, canvas text (`ar_mini_plan`, `bim_plan_view`, chart tooltips) uses `kAppFont`. Letter spacing is 0 in Arabic: themes via `AppTheme.build(rtl:)`, 40 inline sites via `context.letterSpacingFor()`. `flutter analyze` 0 errors (same 30 old infos), `flutter test` 1476 pass. Montserrat has no Arabic letters, so Arabic still draws in the phone's system font; that's the font's limit, not a bug (a matching Arabic face would be a separate font, which the owner ruled out).
- **Left:** (3) `core/utils/dates.dart` month/day names stay English (needs `initializeDateFormatting` once in `main()` and tests); (4) ~~RTL mirroring~~ done 2026-11-10: 18 `EdgeInsets.only` and 23 uneven `fromLTRB` → `EdgeInsetsDirectional`; 34 UI corner `Positioned` (badges, close/remove buttons, photo chips, toast, BIM pills) → `PositionedDirectional`; chat bubble side + tail corner, blockquote and AR-coach stripes, snag-card stripe, 10 text/row `Alignment`s → directional; direction icons (chevrons, back/next arrows, send, log in/out, undo/redo) mirror via `widgets/dir_icon.dart` (`DirIcon`, `DirIcon.auto` in shared header/badge/action widgets). `TechCard`/`GradientCard`/AR chrome `padding` widened to `EdgeInsetsGeometry`. Left physical on purpose: floor-plan/snag-plan/AR pins placed by x/y, AR workspace overlays, the before/after photo split and its labels (`snag_visuals.dart:453-474`), decorative gradients, header art, scanner corners, AR nudge arrows and the annotation arrow tool. Analyzer 0 errors, 1478 tests pass (+`test/dir_icon_test.dart`); not seen on a phone; (5) `conv.chip_remind_text`/`chip_watch_text` are still English in `ar.json` (probably parser triggers, confirm); (6) look at the inspection form, Sync Center and day card in Arabic on a phone, and check the Montserrat switch didn't overflow any English layout (wider than Poppins).
- **Why deferred:** owner asked for translations first.
- **Where:** `lib/theme/app_theme.dart:264-275`, `lib/admin/theme/app_theme.dart:292-303`, `lib/core/utils/dates.dart`
- **Next step:** dates (`initializeDateFormatting` in `main()`), then a phone pass in Arabic.

### P-035 · Admin screens moved into FieldOps (one app): built and tested, not yet run on a phone with an admin
- **Status:** needs verification · **Priority:** P1 · **Area:** sign-in, push, `lib/admin/`
- **Found:** 2026-10-31 (owner: "there will be one and only technician portal… if the admin logins we use the admin screens… if the tech logins we use the existing tech screens")
- **Done so far:** the admin app's `lib/` copied to `lib/admin/` (login screen dropped), `AppRoot` switch, two-step sign-in, admin keystore names `admin_token`/`admin_refresh_token`, one push background handler choosing the side, admin translations appended, `share_plus` added, tests moved to `test/admin/` + `unified_login_test.dart`. `flutter analyze` 0 errors (30 old infos); `flutter test` 1400+ pass on Flutter 3.47.2. The one failure, `snag_outbox_test` "iOS container move", is old (Windows `\` in a path) and not part of this change. See [docs/admin-side.md](docs/admin-side.md).
- **Phone-tested 2026-10-31 (CPH2667, live server):** technician side unchanged (Balaji's dashboard, live data); admin wrong password → "Invalid Credentials"; admin sign-in (Ragul, demo@admin.com) → admin Home, Efficiency, Alerts, Operations, More with live data; admin push registered (phone token `ejdK7g9…`), real alert pushes drawn in the background on the admin channels, a tap opens the admin side (Notifications list: escalation bells carry no alert key, same as before the move); admin sign-out → FieldOps sign-in and the push registration removed. Not yet: signing Balaji back in through the app (left to the owner), the PDF share, Raise work order (A-016). Seen: a "Critical alert" bell push lands on the `fe_alerts` channel, not `fe_alerts_critical` (old admin behaviour, not the move).
- **Left (original list):** on the phone with the server up: (1) technician sign-in still lands on FieldOps' dashboard; (2) admin sign-in (e.g. Ragul) lands on the admin Home; (3) admin sign-out → FieldOps sign-in; (4) admin wrong password shows "Invalid Credentials"; (5) admin alert push in background, tap opens the alert (first end-to-end push for the admin side, A-020); (6) the efficiency PDF share. Then the admin open items in [docs/admin/PENDING.md](docs/admin/PENDING.md) (A-005…A-020; A-016 Raise work order from Efficiency failed, probably `TECHNICIAN_NEEDED`).
- **2026-10-31:** sign-in wording made neutral ("Fusion Eco FieldOps", "Facility operations for technicians and admins", "SIGN IN TO YOUR ACCOUNT", "Username or email", building icon; the stale "24 hours" lines now say "until you sign out"). Checked by test (unified_login_test.dart), not seen on the phone (Balaji signed in).
- **Known gaps:** a device a technician signed out of keeps their push token (by design, `logout()`), so an admin signing in on that phone means both get its pushes; theme/widgets are duplicated in `lib/admin/` (fine for now, could be shared later).

### P-034 · Daily attendance for payroll (shifts, grace time, Sundays): built and unit-tested, not yet run on a phone
- **Status:** needs verification · **Priority:** P1 · **Area:** attendance, payroll
- **Found:** 2026-10-22 (owner: fixed per-day attendance for payroll even with no work orders; shifts as a master, chosen on the technician form; Sundays; grace time and an alert when it is crossed; plan in [docs/daily-attendance-shift-plan.md](docs/daily-attendance-shift-plan.md))
- **Done so far:** server (6 tables, rules engine, check-in / out, 5-minute watcher with the alerts, manager views, monthly sheet, month lock; 80 vitest in `services/attendance`); web (Masters ▸ Shifts and Public Holidays, shift fields on the technician form, Attendance ▸ Daily and Monthly, review / correct / leave, CSV); app (`DayCard`, `DayBanner`, `DayAttendanceRepository` offline outbox, soft prompt on a job check-in; 34 new tests pass).
- **Phone-tested 2026-10-22:** late start online, end of day offline then synced, off-day work on a holiday with approval. **Also tested 2026-10-22:** on-time start, forgotten end of day (auto-close + both pushes), month lock (current and previous month), holiday name, push (FCM works on dev), local offline reminder in airplane mode. **Left:** (1) Sunday weekly off (needs a Sunday); (2) iOS (incl. the local reminder); (3) a screen for bulk "assign technicians" to a shift; (4) go-live: create the shifts, give every field technician one, load the public holidays.
- **Where:** `lib/data/day_attendance_repository.dart`, `lib/core/attendance/day_rules.dart`, `lib/features/attendance/`, `lib/state/day_attendance_controller.dart`; server `src/services/attendance/`, `documentation/daily-attendance.md`; web `components/attendance/{DailyBoard,MonthlySheet,DayReviewSheet}.tsx`, `app/facility-management/masters/{shifts-tab,public-holidays-tab}.tsx`
- **Next step:** an on-time start in the morning and a Sunday; then the push alert once an FCM key is on the dev server.

### P-032 · 2026-10-10 round: snag integrity, snag AI estimate & quote, rich grouped notifications — no device run
- **Status:** needs verification · **Priority:** P1 · **Area:** snags, notifications
- **Found:** 2026-10-10 (owner: walk shot landed on another snag's after-photos; snags/metadata missing; AI should help with materials/costs/quotes, not lead with photo analysis; group notifications, route by data, rich push)
- **Done so far:** every walk shot creates its own snag; field-by-field merge of list rows, unsent photos kept, refused changes re-read, no prune of unsent work, cursor `snag.cursor.v2` forces one full pull, repair re-reads up to 25 incomplete snags, dev-only `snag_media/diag/integrity.jsonl`; "Check photo" chip (optional) + "Estimate & quote" card (scope, materials vs catalogue with stock, cost range + assumptions, quote / materials / WO on approve, DLP, similar snags); notifications grouped in tabs with swipe/mark-all/inline actions, one routing table, Android BigPicture/Inbox/group/actions/Reply, iOS categories/threads/interruption/attachments. 1250 tests pass (1 pre-existing `qr_payload_test`). Server 776b376, web e65ab93f.
- **Left:** deploy server 776b376; iPhone: 3 walk shots in a room with a same-trade snag → 3 new snags; run the read-only SQL in server `docs/kb/learnings/2026-10-10-snag-walk-shot-misfiled-and-list-merge.md` on the deployed DB to find misfiled photos; estimate card + quote landing on a real DB; push on device after APNs key + `FIREBASE_SERVICE_ACCOUNT_JSON` (`node scripts/test-push.mjs <technician>`); wire the iOS Notification Service Extension (needs its App ID + profile, docs/push-notifications.md §6); optional Time Sensitive entitlement and Android `USE_FULL_SCREEN_INTENT`.

### P-031 · Rich tray notifications + action buttons (2026-10-07): never run on a phone
- **Status:** needs verification · **Priority:** P2 · **Area:** push (`lib/core/push`, `notification_route.dart`) + server `notificationService.ts`
- **Found:** 2026-10-07 (owner: engaging technician notifications with action buttons that go to the right place)
- **Done so far:** server sends `body`/`notificationId`/`type`/`category` + real APNs alert; PM-generated WO technician link fixed; invite/SLA/PM-overdue copy reworded. App draws body + badge + tone + up to 2 buttons (`push_content.dart`), Accept/Decline/Open/My orders/Scan handled in `PushService._handleResponse`, tap marks read, routing unified. `flutter analyze` (touched files) clean, notification tests pass (Flutter 3.47.2); server tsc 0, vitest 4301 pass (1 unrelated: `conversations/__tests__/replyContinuation.test.ts`). LEARNINGS → Push 2026-10-07.
- **Left:** restart/deploy the server, then on the Android phone: invite push → Accept (online and in airplane mode: toast says queued, job opens) and → Decline (inbox opens); an invite already answered → Accept shows the server's refusal; PM-generated WO tap opens the job; SLA warning is red; snag assigned → rejected replaces one banner; Arabic labels; the notification clears after a button. iOS: foreground banners show the buttons (categories), server-drawn background alerts show title + body (no buttons: no APNs `category` sent; add one if wanted).
- **Where:** `lib/core/push/push_content.dart`, `lib/core/push/local_notifications.dart`, `lib/core/push/push_service.dart`
- **Next step:** `node scripts/test-push.mjs <technician>` in fusion-eco-server after creating a real invite, then tap each button.
- **Server pointer:** `docs/kb/pending/2026-10-07-rich-push-payload-device-check.md`

### P-030 · AR first-placement fixes, setup coach and "Place by hand" (2026-10-06): no iPhone run yet
- **Status:** needs verification · **Priority:** P1 · **Area:** AR setup
- **Found:** 2026-10-06 (owner: "That corner didn't place the model" on every try; asked for full overlay instructions and a drag/rotate/pinch placement mode)
- **Done so far:** corner shape fallback over the whole floor, per-method angle tolerance, plain mismatch card (pick another floor/model, demo room), consistent numbering, decluttered mini plan; one-status coach strip + 3-step guide + "?"; Place by hand (drag, twist, pinch 50–200 %, height, fine mode, wall/corner snap, nudge, undo, true-size badge, lock → workspace "manual", refine with a corner), CHANNEL.md rev 2 (`rayAt`, `planes`, scale in `setModelTransform`) on iOS + Android. 1085 app tests pass (1 pre-existing `qr_payload_test`); Swift typecheck, ObjC++ syntax check, Kotlin compile pass. Server 7be4cc2 puts the Demo Bedroom model on its own floor in Fusion Eco Data Center (listed first).
- **Left:** (2026-10-09) tile-residency fix for "model sometimes missing": confirm on a large floor that the model fills in after a lock while standing still and under the finger in the preview; read `ar-diag` in Console.app if it recurs. Deploy server 7be4cc2 + run Demo Data "AR demo model" on dev; on the iPhone in the bedroom: Data Center ▸ Demo Bedroom ▸ corner placement succeeds first try; Place by hand gestures/feel, wall/corner snaps on ARKit planes, re-anchor after tracking loss, scaled section plane, coach arrow + pinch plan, Sunlight; Android pulse rings/reveal still owed (P-027).

### P-029 · 2026-10-06 owner round (12 items): built and tested off-device, not run on an iPhone
- **Status:** needs verification · **Priority:** P1 · **Area:** conversations, snags, shell/sync, session, AR, field verification, scanner, inspections
- **Found:** 2026-10-06 (owner's 12-point list after the TestFlight build)
- **Done so far:** reply-to-agent continuation + Next-actions chips; snag AI defect boxes, walk-mode bottom sheet, snag 503 state removed (server relaxes `c2o_findings` at boot); safe-area sync banner + "Waiting to send" sheet with per-item reasons; global tap-outside keyboard dismiss; refresh-token sessions (+ Keychain re-login fallback); AR card on by default with demo; Verify in 3D ready-handshake fix + error states; Scans page with 500/90-day history; inspection submit states (server gate exemption). App: analyze 0 errors, 976 tests pass (1 pre-existing `qr_payload_test`, P-003). Server 44c4082: 2460 vitest, tsc 0.
- **Left:** deploy server 44c4082 to dev (then run `npm run seed:ar-demo` / Demo Data "AR demo model"); on an iPhone (incl. SE + Arabic): banner position + sheet, keyboard dismiss in chat/forms, no password prompt after 1 h and after a day, AR card + demo room, Verify in 3D open/select/Verify/Flag + lock-and-return, Scans page, snag walk sheet + boxes, reply without @ gets an answer, inspection submit after a stale check-in. Owner decision: keep or drop the Keychain password fallback. `scan_history` is kept on sign-out (per user). Web office screen doesn't draw snag boxes yet.
- **Server pointers:** `docs/kb/pending/2026-10-06-{reply-continuation-live-check,snag-boot-step-and-highlights-unverified,technician-refresh-deploy,inspection-submit-gate-deploy-and-device-check}.md`

### P-028 · iOS: first TestFlight build (`com.fusionapps.fieldops`, team `82QNNH4KJZ`), never run on a device
- **Status:** partial · **Priority:** P2 · **Area:** iOS build and release (`ios/`, `packages/fe_ar/ios`, `lib/core/push`)
- **Found:** 2026-10-05 (first Xcode build on the `a2251` Mac: 100 fe_ar link errors). Written locally as P-025; renumbered 2026-10-06 on pulling `ddd2a80`, which had already committed P-025…P-027.
- **Done so far:** iOS now mirrors Android: icon (same artwork), name, usage strings, cleartext, navy splash with the mascot, the ting sound, foreground push banners and taps (notification-center delegate), and APNs-safe token fetch. fe_ar is a static framework, which fixes the Filament link errors. Bundle id and team agree in all three Runner configurations; the Appfile default and ios-testflight.md follow. See docs/build-release-and-platform.md §6 and LEARNINGS (AR, Push, Platform; 2026-10-05).
- **Left:**
  - ~~`ios/Runner/GoogleService-Info.plist`~~ added 2026-10-07 (`BUNDLE_ID com.fusionapps.fieldops`, project `fusion-eco-technician`, committed `7e6c2e4`). **Still left:** upload the APNs `.p8` key under Firebase → Cloud Messaging for that iOS app, then prove it with `node scripts/test-push.mjs <user> --platform ios` in fusion-eco-server (prints FCM's answer per device; `messaging/third-party-auth-error` = APNs key missing). As of 2026-10-07 no iOS token has ever registered on the local DB.
  - App Store Connect app record for `com.fusionapps.fieldops`, then archive (`flutter build ipa` with both hosts, or Xcode → Product → Archive) and upload. Record the build in VERSIONING.md.
  - Device run: launch, splash, login, foreground push banner with the ting, background push, tap routing, camera / OCR / QR, the SQLCipher DB opening (ios-testflight.md §9 item 2), AR on an ARKit device.
  - Server (repo not on the `a2251` Mac): the APNs alert copy should carry `aps.sound = "notification_ting.wav"` so background pushes ting too.
  - Background sync on iOS (BGTaskScheduler); until then the queue drains only while the app is open.
  - Duplicate GoogleDataTransport classes at launch (CocoaPods via ML Kit plus SwiftPM via Firebase; ios-testflight.md §9 item 1). Move all plugins to one dependency manager, then re-check OCR and push.
- **Why deferred:** needs the user's Firebase and App Store Connect access, and a device.
- **Where:** docs/ios-testflight.md, `ios/Runner/*`, `packages/fe_ar/ios/fe_ar.podspec`, `lib/core/push/push_service.dart`
- **Next step:** drop the real plist into `ios/Runner/`, then archive.

### P-027 · iPhone AR fixes + LiDAR room scan/surface check (2026-10-06): needs a real iPhone/iPad
- **Status:** needs verification · **Priority:** P1 · **Area:** AR (iOS, Android)
- **Found:** 2026-10-06 (owner: AR not working on real iPhone; asked for LiDAR mesh animations)
- **Done so far:** thermal mapping, session-failure handling, torch, pose parity; LiDAR `surfaceResidualMm` checks for boards/corners (green/amber/blue rings); room-scan mesh (`FeArScan.swift`, `fe_scan.mat`), plane grid on non-LiDAR, model reveal (iOS). 340 AR tests pass; Swift typecheck + ObjC++ syntax check; Kotlin compiles; C core 131 + tag 91.
- **Left:** the device list in `docs/ios-testflight.md` §9 (camera feed upright, permission prompt, mesh FPS, rings/reveal, residual sizes, 10-min thermal, iPad layout); Android pulse rings + model reveal; Android never requests camera permission in Dart (`Permission.camera`). The original iPhone symptom was never seen — get a screenshot/log from the next TestFlight build.
- **Next step:** trigger the iOS TestFlight workflow, run the §9 list.

### P-026 · Snag sync fix + AI assist (2026-10-06): no device or live-server run yet
- **Status:** needs verification · **Priority:** P1 · **Area:** snags / offline sync
- **Found:** 2026-10-06 (owner: snags "saved locally" never persist on iPhone, slow load; asked for AI assist)
- **Done so far:** outbox-first snag writes, 5xx keep rule, replay follow-ups, iOS path re-root, cache-first lists + server `view=list`/`updatedSince` delta pulls, AI assist panel (`POST /api/snags/ai/assist`, self-hosted engine, 12 s deadline, on-phone dark/blur tips). analyze clean; 91 snag tests pass; server 51 vitest; one live model call returned grounded JSON. LEARNINGS 2026-10-06.
- **Left:** iPhone + Android walk-through (docs/snag-assistant.md §9.5 + AI panel); confirm `findings:promote` is applied on dev/prod (else snags wait with "not switched on for your site"); tune brightness/sharpness thresholds on real plant-room photos; duplicate query and list delta against a real DB.
- **Next step:** TestFlight build → raise 3 snags online, 2 in airplane mode, reconnect, check web.

### P-025 · Conversation fixes (2026-10-06): technician @agent, reminders, keyboard, agent activity — not run live
- **Status:** needs verification · **Priority:** P1 · **Area:** conversations
- **Found:** 2026-10-06 (owner: keyboard can't close, @agent does nothing, reminders don't work)
- **Done so far:** root cause on server (`runAsStarter.ts` role), reminder posts into thread, app activity bubble/steps, hide-keyboard; 25 new tests + 66 existing pass; server tsc 0 + 174 vitest. LEARNINGS 2026-10-06.
- **Left:** deploy the server fix; iPhone check (keyboard on SE, socket stages live, reminder line + push); Arabic layout; widget test of the full `ConversationView`. Server pointer: `docs/kb/pending/2026-10-06-stuck-queued-agent-runs.md`.

### P-024 · Conversations, @agent and schedules in the app: device + live server tests
- **Status:** built, tested offline · **Priority:** P2 · **Area:** conversations / schedules
- **Found:** 2026-09-30 (`lib/features/conversation/**`, `lib/features/schedules/my_schedules_screen.dart`, `lib/core/conversation/**`, doc `docs/conversations-and-schedules.md`; analyze clean for new code, 66 new tests pass)
- **Left:** real-device test (keyboard, 4-tab bar on small phones, socket reconnect, offline replay after airplane mode, push tap → thread, Arabic layout); live server run as a Technician (@agent, reply, schedule card, each notification type); composer attachments; edit own message; "N agents working" indicator and list badges; live refresh of My schedules; schedule history screen; edit schedule time/also-notify; thread entry points on service requests/PM/inspections/permits/assets; email for schedules (server doesn't send); date-language setup; link the doc from CLAUDE.md.

### P-023 · Permit Field Companion + Work-Front Crew Check screens (plan use cases #2/#3)
- **Status:** not started · **Priority:** P2 · **Area:** permits / FieldOps agent surface
- **Found:** 2026-09-29 (`../docs/fieldops-agentic-workforce-plan-2026-09.md` §2 #2–#3; `../docs/research/fieldops-agentic-2026-09/`R4-field-usecases.md FM05, C08)
- **Done so far:** permits flows exist (`lib/data/permit_repository.dart`), server computes readiness.
- **Left:** a co-pilot view for the permit holder (check order, 12 h clock, gas-test limits, change-of-scope stop; never signs) and a zone crew check (live permit + valid card + legal hour per person). Needs server permit read skills for agents (server P-112) and zone-to-reader mapping.
- **Next step:** after server P-112.

### P-022 · Day plan + pre-job brief (plan use case #7)
- **Status:** partial (2026-10-10: "Your day" card built — server `GET /api/fm/technicians/me/day-brief` (564d56e), rule order + grounded AI summary/reasons/"before you go", offline local planner, "How do I…?" guides; see [docs/day-brief.md](docs/day-brief.md); not run on a device or real DB; Arabic AI quality unchecked; the Flow Agents Day Planner (server P-112) is still separate) · **Priority:** P2 · **Area:** FieldOps agent surface
- **Found:** 2026-09-29 (`../docs/fieldops-agentic-workforce-plan-2026-09.md` §2 #7; `../docs/research/fieldops-agentic-2026-09/`R4-field-usecases.md FM01)
- **Done so far:** dashboard/calendar are client-side views over orders (`lib/state/dashboard_controller.dart:47`); no brief.
- **Left:** a day plan screen fed by the Day Planner agent (server P-112) and a 30-second pre-job brief (last fixes, likely cause, parts, permit/access needed).
- **Next step:** after server P-112.

### P-021 · Voice-to-record: no speech-to-text in FieldOps
- **Status:** not started · **Priority:** P2 · **Area:** voice
- **Found:** 2026-09-29 (`../docs/research/fieldops-agentic-2026-09/`R3-fieldops-integration-map.md point 2; `../docs/research/fieldops-agentic-2026-09/`R1-field-copilots-market.md §speech)
- **Done so far:** voice notes are audio files only (`lib/features/field_verification/voice_note_capture.dart:18-31` documents why on-device STT was abandoned); no `speech_to_text` plugin.
- **Left:** push-to-talk → server STT (server P-111) → read-back-and-confirm draft of the WO update.
- **Next step:** after server P-111.

### P-020 · Lone-worker check-in (ADOSH-SF CoP 30) absent
- **Status:** not started · **Priority:** P2 · **Area:** safety
- **Found:** 2026-09-29 (`../docs/research/fieldops-agentic-2026-09/`R4-field-usecases.md FM08; `../docs/research/fieldops-agentic-2026-09/`R2-agentic-workforce.md; `../docs/fieldops-agentic-workforce-plan-2026-09.md` decision 5)
- **Left:** no SOS/panic/man-down or check-in schedule anywhere in `lib/` (inventory 2026-09-29). Build as a fixed-rule feature (daily work plan, named contact + backup, check-in schedule, missed check-in → call → contact → backup). Must work on locked screens; iOS must ship before go-live (decision 4).
- **Next step:** owner decisions 4–5, then spec with server P-109.

### P-019 · Proof-of-work closeout: gallery photos allowed, QR not tied to the job (plan use case #1)
- **Status:** not started · **Priority:** P2 · **Area:** close / capture
- **Found:** 2026-09-29 (`../docs/research/fieldops-agentic-2026-09/`R4-field-usecases.md V08/V09; `../docs/fieldops-agentic-workforce-plan-2026-09.md` §2 #1, decision 12)
- **Left:** capture still offers the gallery (`lib/core/capture/capture_services.dart:132`, `:150`); closeout doesn't require a QR scan at the job's asset, has no photo fingerprint (reuse) check and no blind reading vs BMS. Server side: server P-115.
- **Why deferred:** decision 12 (block gallery by default with a per-customer toggle).
- **Next step:** owner decision 12.

### P-018 · No agent surface in FieldOps (inbox, Ask card, answers, push routing)
- **Status:** not started · **Priority:** P2 · **Area:** Flow Agents integration
- **Found:** 2026-09-29 (`../docs/research/fieldops-agentic-2026-09/`R3-fieldops-integration-map.md points 1, 6–8; `../docs/fieldops-agentic-workforce-plan-2026-09.md` §3, §5; design board `../docs/designs/orbit-cockpit-2026-09/png/FieldQueue.png`)
- **Done so far:** push (`lib/core/push/push_service.dart`), offline queue, capture exist; web preview of the queue at `fusion-eco-client/app/flow-agents/field`.
- **Left:** the app never calls `/api/flow-agents/*`; agent pushes are dropped (`lib/core/utils/notification_route.dart:27` returns null for `conversation`, and there's no route for agent drafts/asks in either routing table, `push_service.dart:110`). Build: technician inbox (assigned drafts), Ask card with reading/photo/QR answers (offline-queued), routing entries. Server: P-105–P-108.
- **Prerequisites (phase 0, findings stay in `docs/improvements.md`):** #2 replay order after 5xx, #11 queue replays under the next signed-in user, #32 silent push setup failure; P-014 CI.
- **Next step:** phase 0 fixes, then server P-105/P-106.

### P-016 · AR accuracy round (2026-09-27): built, not yet run on a device
- **Status:** built · **Priority:** P1 · **Area:** AR (Android, iOS, server, web)
- **Found:** 2026-09-27 (GAMMA research: LiDAR-only corner snap/drift correction; Android needs other methods)
- **Done so far:** Android wall-taps corner from Raw Depth (`DepthProbe.kt`, `wall_fit.dart`), long-baseline heading tap, re-anchor/drift rule (`reanchor_rule.dart`), coaching, torch, `pickMany`, typed `projectTile`, record/replay rig (docs/ar-recording-playback.md); AprilTag boards (P-015; Dart σ 0.7× applied, iOS half done); workspace floating labels, x-ray + section cut, progress palette fix, landscape AR screen, coach tips, P-006 hand-off, P-007 `isArInstall` gating, P-008 items 2–4; iOS parity incl. LiDAR mesh corner snap + TestFlight pipeline (docs/ios-testflight.md). Tests: 329 AR/snag/verify pass; server AR 266; C core 131 + tag 91.
- **Left:** device run of every item above (Raw Depth pixel alignment `TODO(slice-0)`, wall-taps accuracy, tag range/CPU); first iOS CI build (its "verify on first CI build" list); reprint boards to get tags; re-run "Prepare for AR" for element props.
- **Also done 2026-09-27:** server APNs copy is now an alert push (+ app routes FCM `onMessageOpenedApp`/`getInitialMessage` taps, Darwin local notifications); side-docked setup card for landscape phones; P-008 closed; AprilTag licence on the licence page.
- **Commit note (2026-09-27):** `lib/state/providers.dart` (the P-008 (2) `sync.onReplayed` re-read of AR progress) is NOT in the AR commit: it needs `SyncClient.onReplayed` from the offline-sync work (`sync_client.dart`, `replay_hooks.dart`), still uncommitted by that session. Commit it with or after that work.
- **Where:** packages/fe_ar (android, ios, src), lib/core/ar, lib/state/ar_*, lib/features/ar, fusion-eco-server src/services/ar/print, fusion-eco-client components/ar-markers/BoardPreview.tsx
- **Next step:** Android room test (wall taps, two tagged boards), then trigger the iOS TestFlight workflow.

> **HIGH PRIORITY — reality-check plan (2026-09-27).** On 2026-09-27 the user asked to make every recommendation in [../docs/bim-market-reality-check-2026-09.md](../docs/bim-market-reality-check-2026-09.md) a high-priority item and to start now. Items are tagged `[HIGH · Phase n]`.
>
> - **Here:** P-014 (CI), P-002 (logout wipes unsynced snags), P-008 item (2) (a queued four-eyes rejection shows a false status), P-003 (the failing tests block CI).
> - **Server:** P-044…P-061.
> - **Client:** P-035…P-039.

### P-017 · AR Sunlight mode (high-contrast chrome + model contrast): not run on a device
- **Status:** done 2026-09-27 (lead switched the tablet grid rail box to ArChromeStyle) · was: needs verification · **Priority:** P2 · **Area:** AR (`lib/features/ar/widgets/ar_sunlight.dart`, `ar_chrome.dart`, workspace rails/legend/labels/drill, `lib/state/ar_prefs_controller.dart`)
- **Found:** 2026-09-27 (field request: glass chrome unreadable in sunlight)
- **Done so far:** persisted pref `ArPrefsState.sunlight` (`ar_prefs` key `sunlight`), toggles in Menu → View, the phone's More panel and the method chooser's title row; `ArChromeStyle.of(context)` read by every camera-floating control; `ArSunlightHost` on `ArSessionScreen` and `ArMarkerScreen`. `test/ar_sunlight_test.dart` (12) + all `test/ar_*_test.dart` pass on Flutter 3.47.5; analyze clean on touched files.
- **Left:** a bright-site device check (is 92 % enough; do outlines read); the lead's native model-colour boost reading `arPrefsProvider.select((s) => s.sunlight)`; setup-overlay side buttons get the style centrally, but its own inline glass box (`ar_setup_overlay.dart:454`) was left as glass (overlay was locked to another session).
- **Where:** lib/features/ar/widgets/ar_sunlight.dart, lib/features/ar/workspace/ar_menu_panel.dart, lib/features/ar/setup/ar_method_chooser.dart
- **Next step:** run the AR demo outdoors with Sunlight on; then convert the setup overlay's leftover glass box.

### P-014 · [HIGH · Phase 0] No CI: `flutter analyze` + `flutter test` on every push
- **Status:** not started · **Priority:** P1 · **Area:** tooling
- **Found:** 2026-09-27 (no `.github/workflows`, `codemagic.yaml` or other CI config)
- **Done so far:** real runs happen by hand on the slim Flutter 3.47.5 SDK in the session scratchpad (LEARNINGS → Platform, 2026-09-26), or, since 2026-10-05, on the `a2251` Mac's own Flutter 3.47.6.
- **Left:**
  - A pipeline pinned to Flutter 3.47.5: `flutter pub get --enforce-lockfile`, `flutter analyze`, `flutter test`.
  - First fix or quarantine the three failures on HEAD and the ~10-minute hang (P-003).
  - Leave the `packages/fe_ar` native build out of CI for now.
  - Server CI is server P-047; client CI is client P-035.
- **Why deferred:** the git host is not confirmed; the user pushes the workflow file.
- **Where:** new `.github/workflows/ci.yml` (or `codemagic.yaml`)
- **Next step:** fix P-003, then write the workflow file locally.

### P-013 · Permit to Work (PTW): never run on a device, no live API run
- **Status:** needs verification · **Priority:** P2 · **Area:** Permit to Work (`lib/domain/permit.dart`, `lib/core/permit/permit_gas.dart`, `lib/data/permit_repository.dart`, `lib/state/permit_controller.dart`, `lib/features/permits/**`)
- **Found:** 2026-09-26 (PTW wiring, tests and docs pass); analyze/test run added 2026-09-27
- **Done so far:** notification/push routing fixed to match the server's actual `entityType: "PermitToWork"` stamp (both `core/utils/notification_route.dart` and `_routeForPushData` in `core/push/push_service.dart`, keeping the plain `'Permit'` spelling too); the scanner's `/permit-check/<token>` handling (`scanner_screen.dart`, `permitCheckTokenFromScan` in `core/permit/permit_gas.dart`) was already wired in ahead of this pass. Pure-Dart tests written: `test/permit_model_test.dart`, `test/permit_gas_test.dart`, `test/permit_routes_test.dart` (47 tests total). `docs/permit-to-work.md` written. **2026-09-27:** the slim Flutter 3.47.5 SDK was bootstrapped into the session scratchpad (disk allowed it this time, ~11 GB free) and this is a **real Flutter ≥ 3.44 run**: `flutter pub get --enforce-lockfile` (lockfile unchanged), `flutter analyze` (0 errors anywhere in the project; only pre-existing infos/warnings in unrelated files remain — `lib/features/permits/**`, `lib/domain/permit.dart`, `lib/core/permit/**`, `lib/data/permit_repository.dart`, `lib/state/permit_controller.dart`, `lib/theme/fe_permit_colors.dart` and the router/push/notification/scanner edits all have zero errors and zero warnings), `flutter test test/permit_model_test.dart test/permit_gas_test.dart test/permit_routes_test.dart` (47/47 pass). Getting there also required fixing: one real warning (`permits_hub_screen.dart`'s unused `permit_visuals.dart` import) and two test bugs of my own (a timezone-dependent assertion in `permit_model_test.dart`, and a `listFromJson` call shaped like a full nested envelope rather than the bare items list `PermitRepository.mine` actually passes it) — and, incidentally, two compile-blocking bugs in the unrelated `bim_viewer` module that were blocking `flutter analyze`/`test` project-wide (see P-011).
- **Left:** a device run of every screen and sheet (hub, detail, resolve, sign-on, gas test, isolation, stop-work) in EN and AR; a real server round trip for every write in §4 of the doc, including the offline-queue path and the inline-data-URL signature/photo encoding; widget tests for the screens/sheets themselves (only the pure model/gas/route logic has tests so far — `permit_detail_screen.dart` and the sheets have none); confirming `GET /api/auth/config` gates PTW visibility if/when the server adds one (none exists yet, so the module is unconditionally visible).
- **Why deferred:** no device, emulator, or reachable server in this session.
- **Where:** [docs/permit-to-work.md §6](docs/permit-to-work.md#6-verification-be-honest)
- **Next step:** widget tests for the hub/detail/sheets, then a device run.

### P-012 · AR overlay renders but is not registered to the room
- **Status:** in progress · **Priority:** P1 · **Area:** AR alignment (Dart fit ↔ fe_ar)
- **Found:** 2026-09-26 (first Android device run, demo bedroom model)
- **Diagnosis:** the Dart fit and native maths agree (same yaw sign, column-major, board normals face the room on both sides). The "random" position was the model drawn **before any fit**: tiles loaded on download, native root at identity = the session origin. Accuracy limits after a lock: one board's yaw comes from a noisy wall normal (5° ≈ 26 cm at 3 m), height came from board centres, boards are placed from the plan not measured, PnP assumes a 115 mm QR.
- **Done (2026-09-26, Android):** model hidden until the first `setModelTransform`; native `floor` event + floor-anchored height in `AlignmentEstimator.fit` (horizontal residuals, `verticalErrorsM`); green needs ≥ 2 references ≥ 1.5 m apart agreeing within 2 cm (`greenResidualM`), else amber with "add a corner or a 2nd board"; `[ar-fit]` debug log per refit (`adb logcat -s flutter`).
- **Left:** device check in the demo room with the log; iOS mirror of the hide-until-placed rule and the `floor` event (`ios/Classes/FeArController.swift`); a print-size check for PnP-only boards; make "corners first, then leave a board" the default setup path for rooms without surveyed boards.
- **Where:** `packages/fe_ar/android/src/main/kotlin/com/fusionapps/fe_ar/` (`FeArController.kt`, `TileRenderer.kt`), `lib/core/ar/alignment_estimator.dart`, `lib/state/ar_session_controller.dart`
- **Also done (2026-09-26, later):** corner snaps get an ARCore anchor (`anchorAt`), sticky largest floor plane + 12 cm agreement gate, inside corners ranked first and shape-checked on the first snap, corner plan shown on phones, camera config by largest GPU texture (1920×1080), `fe_feature.filamat` compiled (matc 1.72.1) and bundled, discipline tints + ghosted slabs.
- **Resolved 2026-09-27:** the "screen-locked overlay" was not the camera: the `camera check` debug log showed Filament's camera equal to ARCore's pose to the millimetre over ~2 m of walking. It was the model drawn at the session origin before placement (now hidden until placed). Plain painted walls still force `floorTap` corners (rough heading): prefer boards or two corners there.
- **Also done 2026-09-27:** discipline legend + filters, element card (derived facts + IFC props: Tag, Status, SiteNote, Manufacturer), Drill check (`lib/core/ar/drill_check.dart`), rough-placement warning; server sends element props with features.
- **Next step:** align in the demo room (tap the right corner on the plan, snap, Use) and measure the loft/door offsets; re-run "Prepare for AR" so the bedroom build carries props.

### P-011 · Model viewer (2D/3D): Dart side never analyzed, tested or run on a device
- **Status:** needs verification · **Priority:** P2 · **Area:** model viewer (`lib/core/bim_viewer`, `lib/features/bim_viewer`, `lib/state/bim_viewer_*`, `assets/bim_viewer`, viewer scope in `ar_repository.dart` / `offline_db.dart`)
- **Found:** 2026-09-26 (V1 build; the user said not to test this pass)
- **Done so far:** the viewer page ran in headless Chromium against real server-built tiles, 22/22 checks (`tool/bim_viewer/e2e.mjs`); `viewer_math.js` 11/11 (`node --test tool/bim_viewer/viewer_math.test.mjs`); server side 325/325 vitest. The Dart tests are written: `test/bim_view_wire_test.dart`, `bim_plan_view_math_test.dart`, `viewer_asset_server_test.dart`, `bim_viewer_controller_test.dart`, `bim_viewer_screen_test.dart`, and the viewer group in `ar_repository_test.dart` (its memory store is now scope-aware). **2026-09-27 (incidental, from an unrelated PTW pass that needed `flutter analyze`/`test` to run at all):** the slim 3.47.5 SDK found the module had **never actually compiled** — `flutter analyze`/`test` were blocked project-wide by two real bugs here, not lint noise: `lib/state/bim_viewer_controller.dart:699,718` referenced an undefined `_features` (the field is `state.features`), and the `BimViewLayout` switches in `lib/features/bim_viewer/bim_viewer_screen.dart` (`_panes`, the toolbar icon) never handled `BimViewLayout.pip`, so both were non-exhaustive. Both are fixed (`state.features`; a plain static bottom-end/medium-size PIP overlay in `_panes`, `LucideIcons.pictureInPicture2` for the icon — the `layout_pip` i18n key already existed in both locale files). With those two fixes, `flutter analyze` is error-clean project-wide (only pre-existing infos/warnings remain) and `bim_viewer_controller_test.dart` passes 13/13. `bim_viewer_screen_test.dart` now *loads* for the first time and fails 2/13 with a real `RenderFlex overflow` in `_PlanPane`'s `TechEmptyState` at the 360×239 test viewport (`lib/widgets/common.dart:67`) — a genuine, previously-uncaught bug, left as this item's problem, not fixed as part of the PTW pass.
- **Left:** `flutter pub get --enforce-lockfile` (done 2026-09-27, lockfile unchanged), `flutter analyze` (done 2026-09-27, clean) `flutter test test/bim_* test/viewer_asset_server_test.dart test/ar_repository_test.dart` on ≥ 3.44 — only `bim_viewer_controller_test.dart` and `bim_viewer_screen_test.dart` have actually been run so far (the other files in this list are still unverified); fix the `_PlanPane`/`TechEmptyState` overflow above. On a device: Android WebView (WebGL2, `EagerGestureRecognizer` over split view, loopback cleartext) and iOS WKWebView; frame rate on a large floor (60+ tiles); walk joystick in RTL; a Demo-mode walk-through. The server's `?layers=` needs a DB where `applyArGeometryTables.ts --apply` has run, plus a rebuild (server P-030). The `pip` layout is also only a static default placement — no drag gesture and no read-back of `BimViewerPrefs.pipCorner`/`pipSize`, even though the prefs model already has both plus a `cornerNearest` helper for exactly this.
- **Why deferred:** the user asked for no testing this pass (2026-09-26); the 2026-09-27 fixes were a drive-by unblock for an unrelated task, not this item's planned verification pass.
- **Where:** [docs/bim-viewer.md §8](docs/bim-viewer.md#8-verification-be-honest), `lib/state/bim_viewer_controller.dart:699,718`, `lib/features/bim_viewer/bim_viewer_screen.dart` (`_panes`, `_Toolbar`)
- **Next step:** run the remaining untested files in the list above, then fix the `_PlanPane` overflow at small widths.

### P-004 · AR (FieldOps): never analyzed or tested on Flutter ≥ 3.44, never run on a device
- **Status:** needs verification · **Priority:** P2 · **Area:** AR (`lib/core/ar`, `lib/state/ar_*`, `lib/features/ar`, `lib/data/ar_repository.dart`, OfflineDb v10)
- **Found:** 2026-09-26 (AR v1 build + fieldops-verify)
- **Done so far:** type check of all of `lib/` and `test/ar_*` on the Flutter **3.19** analyzer over a scratch copy, clean apart from known old-toolchain noise; 193 pure-Dart AR tests pass on Dart 3.3.1 (LEARNINGS → Platform, "No-download type check"); i18n script shows 528 `ar.*` keys in both files; channel keys cross-read against Kotlin/Swift. See [docs/ar-implementation.md §9](docs/ar-implementation.md#9-verification-status-be-honest).
- **Left:** `flutter pub get --enforce-lockfile`, `flutter analyze`, `flutter test test/ar_*_test.dart` on ≥ 3.44 (the `ChannelArEngine` group has never run); v9 → v10 migration on a device with a populated DB; Demo mode walked at runtime on a phone (360 px) and a tablet (≥ 900 px), in EN and AR (RTL rails); `LiveArGateway` → `ArRepository` against a server (ETag/304, tile bytes, auth on the raw Dio client, queued replays).
- **Why deferred:** no Flutter ≥ 3.44, device or emulator on this Mac this session; downloads were not allowed.
- **Where:** [docs/ar-implementation.md](docs/ar-implementation.md)
- **Next step:** run the three commands on Flutter ≥ 3.44 (the `a2251` Mac's PATH SDK is 3.47.6 since 2026-10-05; elsewhere bootstrap the slim SDK, LEARNINGS → Platform); fix what flutter_lints 6 reports.

### P-005 · `packages/fe_ar` native plugin: slice 0 (build it on devices)
- **Status:** in progress · **Priority:** P2 · **Area:** AR native (`packages/fe_ar`)
- **Found:** 2026-09-26 (fe_ar build)
- **Done so far:** path dependency added; app and plugin compile against API 37 (`android-37.0`); Android build runs on a OnePlus 7 Pro with camera, ARCore and Filament rendering (two device crashes fixed, see LEARNINGS "fe_ar first device build"). The C core passes 131 checks under ASan/UBSan.
- **Left:** overlay registration (P-012); compile `materials/*.mat` with matc 1.72.1 and commit the `.filamat` outputs; resolve the remaining `TODO(slice-0)` markers; iOS build on a LiDAR iPad (CocoaPods, Filament pod); extend `NSCameraUsageDescription`; revisit the portrait lock for tablet AR; measure QR lock time and the performance budgets.
- **Where:** [packages/fe_ar/README.md](packages/fe_ar/README.md), [CHANNEL.md](packages/fe_ar/CHANNEL.md)
- **Next step:** P-012, then materials.

### P-006 · AR hand-offs don't carry the AR context into Verify and Snags
- **Status:** not started · **Priority:** P2 · **Area:** AR ↔ field verification / Snag Assistant
- **Found:** 2026-09-26 (fieldops-ui)
- **Done so far:** the Verify mode sends `ar*` query params (`arCheck`, `arOffsetM`, `arToleranceM`, `arTagMatches`, `arBuildId`, `arGlobalId`, `arFeatureId`, `arFitMethod`, `arMaxResidualMm`, `arQuality`, `arMapping`, `arPhoto`) to `/verify/:assetId`; the Snags mode opens `Routes.snagNew` with asset, floor, building and work order.
- **Left:** the `/verify` route builder and `FieldVerificationScreen` must read those params and submit them as `arContext` (docs/ar-bim-overlay.md §8); `Routes.snagNew`/`SnagRaiseScreen` should accept the element GlobalId, the AR capture photo path and the camera pose (AR-47).
- **Why deferred:** those screens were outside the AR build's file ownership.
- **Where:** [ar_mode_panel.dart](lib/features/ar/workspace/ar_mode_panel.dart), [router.dart](lib/app/router.dart) `/verify/:assetId`, `lib/features/field_verification/field_verification_screen.dart`
- **Next step:** parse the `ar*` params in the `/verify` builder and pre-fill the form's location check.

### P-007 · AR entry points are not gated by `isArView` / `isArInstall`
- **Status:** not started · **Priority:** P2 · **Area:** AR / permissions
- **Found:** 2026-09-26 (fieldops-ui)
- **Done so far:** the server's settings schema has `isArView` (default **on**) and `isArInstall` (default **off**) (`../fusion-eco-server/src/common/redis.ts`). The app reads neither.
- **Left:** add both to `Permissions` (`session_store.dart`, `auth_repository.fetchPermissions`); hide `ArDashboardCard` and "Show in AR" when `isArView == false`; gate the install list, the dashboard install tile and spare binding on `isArInstall` (ar-markers-and-qr.md §3.3 open decision 3). Check `GET /api/auth/config` actually returns them.
- **Why deferred:** `session_store.dart` wasn't in the AR build's ownership.
- **Where:** [ar_entry_widgets.dart](lib/features/ar/widgets/ar_entry_widgets.dart), `lib/core/storage/session_store.dart`
- **Next step:** confirm the auth-config payload, then add the two flags like `isDigitalTwin`.

### P-008 · [HIGH · Phase 0, item (2)] AR offline gaps: spares, queued four-eyes rejections, tile GC, building name, ghost-spot clearance
- **Status:** partial · **Priority:** P1 for (2) — fixed in code, needs a device run; P2 for the rest · **Area:** AR data (`ar_repository.dart`, `ar_gateway_live.dart`)
- **2026-09-27 — (2) fixed in code:**
  - **Telling the user:** `SyncClient.flushQueue` logs a per-item refusal in a replayed 200 (`rejected[]` as `{globalId, reason}`, from `lib/core/offline/replay_notices.dart`) to the Sync Center as "could not be saved". A numeric `rejected` count (alignment events) is ignored. The online path still logs only `captureConflict`, because its caller shows refusals itself.
  - **Correcting the screen:** after the flush, `ReplayHooks` (`lib/core/offline/replay_hooks.dart`) re-reads each replayed `ArProgress` floor via `ArRepository.fetchProgress`, registered in `providers.dart` (`sync.onReplayed`). The server copy wins right away.
  - No edits to `ar_gateway_live.dart`, which another session is changing.
  - Tests: `replay_notices_test.dart` (5), `replay_hooks_test.dart` (4).
  - **Left:** a device run (queue a four-eyes verify offline, reconnect), and the WorkManager background engine, which builds its own `SyncClient` without hooks. There the refusal is still logged, but the floor is re-read only on the next open.
- **Found:** 2026-09-26 (fieldops-core, fieldops-ui)
- **Done so far:** local-first resolve, ETag manifests, verified tile store, queued writes with rollback on online rejection.
- **Left:**
  - (1) the manifest carries no spare codes (C5 `ManifestMarker` excludes spares), so a spare scanned offline and outside a locked session resolves as `NEEDS_SIGNAL`; either add the building's spare codes to the manifest (server) or keep treating a valid unknown code as "New board" while locked.
  - (2) a queued `setProgress` replays inside a 200 whose `rejected[]` (four-eyes) the phone never sees. The local row shows the refused status (e.g. "verified") until the next `fetchProgress` after the queue drains, which then lets the server copy win. Call `fetchProgress` when the queue flushes an `ArProgress` entity, and tell the user what was refused.
  - (3) `gcTiles` (1 GB cap) is never triggered; call it after downloads or from a storage screen.
  - (4) no `ArRepository.buildingName(buildingId)`, so the install-list eyebrow and M2 subtitle can be blank before a board resolve.
  - (5) the live `GhostSpotFinder` call gets no `FloorPlan`, so door and equipment clearance isn't applied.
- **Why deferred:** contract gaps found while building in parallel.
- **Where:** [ar_repository.dart](lib/data/ar_repository.dart), [ar_gateway_live.dart](lib/state/ar_gateway_live.dart)
- **Closed 2026-09-27:** (2)(3)(4) by the workspace pass; (5) the live gateway keeps the full plan (`LiveArGateway.cachedFloorPlan`) and the ghost-spot finder gets it; (1) inside a placed session an unresolved code offline already falls through to "register this board" — only a scan outside AR needs signal once, which is the intended message. A spare registered offline is saved as a new board, not a spare bind: revisit if spares are common offline.

### P-009 · AR tests owed, and one sample dataset for Demo mode
- **Status:** not started · **Priority:** P3 · **Area:** AR tests
- **Found:** 2026-09-26 (fieldops-ui, fieldops-verify)
- **Done so far:** 13 pure test files for `lib/core/ar`, the models and the repository.
- **Left:** tests for `ArSetupController` (corner A/B match, ambiguity, too close, board lock, register), `ArWorkspaceController` (four-eyes blockers, lasso sampling, **per-build feature state**, measure), `ArInstallController`, `DemoArGateway`/`LiveArGateway` mapping (fake `ArRepository` via `withSeams`), widget smoke tests of every AR route at 360 px and ≥ 900 px in EN and AR. Merge `ArDemoScenario` (core) and `DemoArGateway` (UI) into one sample floor so the fake's scripted story and the screens agree.
- **Why deferred:** no Flutter ≥ 3.44 to run widget tests.
- **Where:** `test/`, [fake_ar_engine.dart](lib/core/ar/fake_ar_engine.dart), [ar_demo_gateway.dart](lib/state/ar_demo_gateway.dart)
- **Next step:** controller tests with `FakeArEngine` + `DemoArGateway` (both pure).

### P-010 · AR extras not wired yet
- **Status:** not started · **Priority:** P3 · **Area:** AR UX
- **Found:** 2026-09-26 (fieldops-ui, fe_ar)
- **Done so far:** shown disabled with "Coming in a later update" where they appear in the UI.
- **Left:** torch (needs `setTorch` in C8 + fe_ar); a batched `pickMany` for lasso (today up to ~120 sequential `pick` calls); `startSession({progressEvents: true})` + `markerProgress` events to drive the M3 lock ring from real samples; `projectTile` for Flutter-drawn pin labels and grid bubbles; Android App Links / iOS universal links for `/m/<code>` so a phone-camera scan opens the app instead of the web landing; Save view (AR-61) and Share view (AR-52); a Phase filter (needs phase data).
- **Why deferred:** outside v1 scope or needing a contract change.
- **Where:** [ar_menu_panel.dart](lib/features/ar/workspace/ar_menu_panel.dart), [ar_session_controller.dart](lib/state/ar_session_controller.dart), [CHANNEL.md](packages/fe_ar/CHANNEL.md)
- **Next step:** `progressEvents` (no contract change: fe_ar already emits it).


### P-003 · [HIGH · Phase 0, CI prerequisite] Three existing tests fail on unmodified HEAD
- **Status:** not started · **Priority:** P1 (raised 2026-09-27: blocks CI, FieldOps P-014) · **Area:** tests
- **Found:** 2026-09-26 (first real `flutter test` run on Flutter 3.47.5; reproduced on a `git archive HEAD` copy)
- **Done so far:** reproduced on unmodified HEAD, so these failures come from the existing code, not from the Snag Assistant.
- **Left:**
  - (1) `dates_test` "isOverdueDate ignores earlier today" fails when run just after midnight, so it depends on the clock.
  - (2) `qr_payload_test` "one of our own public pages is offered as a record" fails and needs a look at its `Env.webBaseUrl` assumption.
  - (3) every `order_detail_test` "per-type headings" case hangs until its 10-minute timeout inside `_localizedContext` (`FlutterLocalization.ensureInitialized()` with no `SharedPreferences.setMockInitialValues`). This alone adds about 40 minutes to a full run.
- **Why deferred:** outside the Snag Assistant's scope.
- **Where:** [test/dates_test.dart](test/dates_test.dart), [test/qr_payload_test.dart](test/qr_payload_test.dart), [test/order_detail_test.dart:25](test/order_detail_test.dart#L25)
- **Next step:** add `SharedPreferences.setMockInitialValues({})` to `_localizedContext` and re-run (3). Pin a fixed `now` in (1).

### P-001 · Snag Assistant: never run on a device
- **Status:** needs verification · **Priority:** P2 · **Area:** Snag Assistant (`lib/features/snags/`)
- **Found:** 2026-09-26 (Snag Assistant build)
- **Done so far:** the full module, shown in [docs/snag-assistant.md](docs/snag-assistant.md). `dart analyze` is clean, and `flutter test` passes for the 39 snag tests (rules, model, widgets, and hub/detail/survey screens in EN and AR at 360 px). Both ran on Flutter 3.47.5, bootstrapped into the session scratchpad (LEARNINGS → Platform).
- **Left:** a device run of walk mode (live `CameraController` across 30+ shots, torch, backgrounding), the ghost camera, voice notes, the room picker on a real building tree, and offline → online replay of a full walk against a server with `findings:promote` applied. Walk, raise, verify and ghost-camera screens have no widget tests, because they need the camera plugin.
- **Why deferred:** there is no Android device or emulator on this Mac, and the server migration is not applied (server PENDING P-010).
- **Where:** [snag_walk_screen.dart](lib/features/snags/snag_walk_screen.dart), [ghost_camera_screen.dart](lib/features/snags/ghost_camera_screen.dart), [snag_repository.dart](lib/data/snag_repository.dart)
- **Next step:** apply server P-010, then run a 20-snag walk in airplane mode, go online, and check the Sync Center drains and the hub loses its "On device" badges.

### P-002 · [HIGH · Phase 0] Snag Assistant: logout wipes unsynced snags, like the queue
- **Status:** needs verification · **Priority:** P1 · **Area:** Snag Assistant / offline
- **2026-09-27 — fixed in code:**
  - `logout()` now calls `OfflineDb.wipeForSignOut()` instead of `wipe()` when the queue is empty.
  - The plan is in `lib/core/offline/sign_out_wipe.dart`. It clears server copies, but keeps `local_only=1` snags, snag surveys and AR markers, AR progress still `pending=1`, capture drafts, tag-issue reports and the conflict log.
  - `test/sign_out_wipe_test.dart` (6 tests, written first) also fails if any `CREATE TABLE` in `offline_db.dart` is left unclassified.
  - `flutter analyze` is clean on the touched files (Flutter 3.47.5).
  - **Left:**
    - A device run: raise a snag the server refuses, let the 24h session expire, sign back in, and check the snag and its photos are still there.
    - Rows kept for a *different* user are not filtered (phones are personally issued; improvements #11 owner column).
- **Found:** 2026-09-26 (Snag Assistant build)
- **Done so far:** `OfflineDb.wipe()` clears `snags` and `snag_surveys` together with the queue, which is consistent with improvements.md's queue-wipe P1.
- **Left:** fix together with that P1. A surveyor whose 24h session expires mid-walk loses every snag not yet synced (the photo files under `snag_media/own/` survive, but nothing points at them).
- **Why deferred:** the fix belongs to the platform-wide queue-wipe item, not to this module.
- **Where:** [offline_db.dart](lib/core/offline/offline_db.dart) `wipe()`
- **Next step:** when improvements.md's logout P1 is fixed, keep `local_only=1` snag rows and their surveys through a re-login by the same user.


### P-015 · Board AprilTag lock (method `tag`): never run on a device; iOS and Dart halves owed
- **Status:** needs verification · **Priority:** P2 · **Area:** AR / fe_ar markers
- **Found:** 2026-09-27 (agent B, board fiducials; docs/ar-markers-and-qr.md §2.4)
- **Done so far:** vendored AprilTag 3 (tag36h11, BSD-2) + `fe_tag.c` (ids, detector wrapper, planar PnP) with laptop tests on rendered boards (`src/test/fe_tag_test.c`, also under ASan/UBSan); JNI + CMake; `MarkerDetector.kt` tag path (20–30 samples, 10 mm spread, print-scale distrust); Gradle `compileDebugKotlin` + `externalNativeBuildDebug` pass; the server PDF rasterised at 300 dpi decodes with the right ids and 22.00 mm tags.
- **Left:** (1) device run: lock on a printed A4 board, compare `method: tag` vs `plane` centres and spread, check detection range at the phone's real CPU-image size and the tag-thread cost; (2) merge `packages/fe_ar/CHANNEL.agentB.md` into CHANNEL.md; (3) `ArSigma.forMarker` + `ar_setup_controller.dart` `_markerObs` handle `tag` (diff in agent B's report); (4) iOS: a Classes shim including `../../src/fe_tag.c` + `../../src/fe_apriltag_unity.c` and the same pipeline in `FeArMarkerDetector.swift` (podspec header path already added).
- **Why deferred:** no device install in that session; the Dart and iOS files belong to other agents.
- **Where:** packages/fe_ar/src/fe_tag.c, packages/fe_ar/android/src/main/kotlin/com/fusionapps/fe_ar/MarkerDetector.kt, lib/core/ar/alignment_estimator.dart:33
- **Next step:** print one A4 spare board at 100 %, lock it at 0.5, 1 and 1.5 m and read the `marker` events.

## Closed

- **P-033 · Job check-in / check-out (site attendance)** · 2026-10-22 · removed by owner decision ("I don't want those visits"): app, server and web code, tests, docs and tables deleted. Daily shift attendance (P-034) is the only attendance. No LEARNINGS entry.
