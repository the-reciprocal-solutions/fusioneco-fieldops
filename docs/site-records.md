# Site records on the phone (RFI, daily log, observation, task)

Built 2026-11-19. The phone side of the Procore-benchmark "mobile and offline" item. Server contract and the web
partner screens: `../fusion-eco-server/documentation/project-field-output.md` §2 (and the web `lib/offline/site-records.ts`).

**Who sees it.** The catalog module `site_records` (gate: construction handover) is drawn in the **admin app**
(`lib/admin/`): an Admin or a Vendor (a contractor) signed in there. In-house technicians are not project members, and partner
accounts are refused at the technician login, so there is no technician-side entry. Like certification, the screens are
FieldOps widgets (`lib/features/site_records/`) wrapped in `TechThemed` and run on the offline queue of the signed-in
admin session (`certSyncClientProvider`, `lib/admin/cert/admin_cert_sync.dart`; the name is historical, it is the one
"field" queue).

```mermaid
flowchart LR
  M[GET /api/projects/mobile/manifest] --> H[SiteHomeScreen: projects, tools, Make available offline]
  H --> R[SiteRegisterScreen: open items, New]
  R --> D[SiteRecordScreen: record, photos, conversation, moves]
  R -->|New| S[NewSiteRecordSheet: form + custom fields + up to 4 photos]
  S --> Q[(offline queue: client UUID id, __site_photo_N__ placeholders)]
  D --> Q
  Q -->|signal back, oldest first| API[(POST /api/projects/:pid/records/...)]
  H -.warm.-> C[(read cache: manifest urls, records, record-types, custom-field definitions)]
```

## Files

| Layer | File |
| --- | --- |
| Pure rules (tested) | `lib/core/site/site_rules.dart`, `lib/core/site/site_errors.dart`, `test/site_rules_test.dart` |
| Data | `lib/data/site_records_repository.dart` (manifest, types, list, detail, warm, create, move, comment, pending, digest settings) |
| State | `lib/state/site_records_controller.dart` |
| Screens | `lib/features/site_records/{site_home,site_register,site_record}_screen.dart`, `new_site_record_sheet.dart`, `site_widgets.dart` |
| Wiring | `Routes.site*` in `lib/app/router.dart`; `/site…` routes in `lib/admin/app/router.dart`; guard in `lib/admin/catalog/catalog_guard.dart`; `'site_records'` in `lib/admin/features/modules/specs.dart` |
| Words | `site.*` in `assets/i18n/{en,ar}.json` |

## Offline behaviour

- **Reads** go through `syncGet` (24 h cache). `Make available offline` (`SiteRecordsRepository.warm`) reads every URL the
  manifest lists, the first 30 open records of each tool, `/api/projects/record-types` and the custom-field definitions
  (`/api/custom-fields/definitions?entityType=projectRecord`, 7 days), four at a time; one failure never stops the rest.
  The register URL **must stay the exact string** `recordListUrl` returns (`?open=1&limit=50`): the cache key is the URL.
- **Create**: the record id is a client-minted UUID v4 (`SiteRecordsRepository.newId`), sent as `id`, so a replay never creates it
  twice (the server also dedupes on `X-Client-Mutation-Id`). Until the server numbers it the record is `RFI-DRAFT-9F3A` (same
  rule as the web and the server's `draftLabel`).
- **Photos**: up to 4 (`siteMaxPhotos`), picked with the shared `photoPickerProvider` (camera or gallery, 1600 px, quality 80).
  Each is a `QueuedAttachment` whose `__site_photo_N__` placeholder sits in the body's `attachments[].url`; the flush uploads
  each file to `/api/upload/file` and swaps in its address before the record or comment is sent. A comment can carry photos too.
- **Custom fields**: the form shows the admin-defined fields that apply to the type (`fieldsFor`: scope on `type`, not archived,
  sort order). Types: text, long text, number / currency, yes-no, select; date fields open a calendar and send `YYYY-MM-DD`; url, email and phone are plain text fields.
  The phone checks only "required"; the server validates the rest and its `fieldErrors` are shown under the field.
- **Photos already on a record** are saved as files (`FloorPlanImageCache(folder: 'site_photos')`, the same store floor plans use) by "Make available offline" and by every online open of a record, so they show with no signal; one that was never saved loads from its address. Cleared on admin sign-out.
- **Moves and comments** are queued too. A move the record already left is refused by the server's state machine (4xx) and lands
  in the conflict log (Sync Center). A move that needs a signature or starts an approval chain is **disabled on the phone**
  (done on the desk).
- **Waiting to be sent**: `pending()` reads the queue and recognises record URLs (`pendingFromMutation`); shown on the home and register screens.
- **Daily summary**: the bell on the home screen opens a dialog for the person's own morning summary (on/off, hour 05:30–20:30
  Dubai time, and the days of the week), `GET|PUT /api/projects/digest-settings`.

## Not done / not verified

- Never run on a device or in airplane mode; the screens have no widget tests (only the pure rules are tested).
- The technician-side app has no entry; if in-house technicians ever become project members, add `Routes.site` routes to `lib/app/router.dart`.
