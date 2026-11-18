# Certification / BOC readiness — FieldOps

Server reference (rules, tables, routes): `../fusion-eco-server/documentation/certification-boc.md`.
The technician walks a building's readiness checklists offline; the server decides every verdict and refusal.

```mermaid
flowchart TD
  D[Dashboard card<br/>only when assigned] --> H[/certification<br/>assigned projects + templates/]
  H --> P[/certification/inspection/:id<br/>item pager/]
  H --> Q[/certification/reinspect/:projectId<br/>fixed defects before/after/]
  Q -->|?item=| P
  P -->|saveItem: one PATCH per item| S[SyncClient.syncRequest<br/>queueOnServerError]
  S -->|offline| Z[(pending_mutations<br/>+ photo QueuedAttachments)]
  S -->|online| API[/api/certification/inspections/:id/items/:itemId/]
  Z -->|flush on signal| API
  P -->|overlay until server catches up| M[(sync_meta cert:overlay:id)]
```

| Piece | File |
|---|---|
| Rules (mirror of server `bocRules.ts`) | `lib/core/cert/boc_rules.dart` — test `test/cert_boc_rules_test.dart` on `test/fixtures/boc_rules_vectors.json` (copy of the server's vectors) |
| Data | `lib/data/cert_repository.dart` — reads via `syncGet` (the server's `/api/sync/manifest` lists assigned inspections, so `prefetchOfflineBundle` warms them); saves are per item, carry `attempt` + `clientSavedAt` (safe to replay); photos ride the queue as `QueuedAttachment`s (`__pending_cert_*__` placeholders), never `uploadMedia` |
| State | `lib/state/cert_controller.dart` |
| Screens | `lib/features/certification/` — `cert_home_screen.dart`, `cert_item_pager_screen.dart` (status buttons, numeric reading with unit + live out-of-limit chip, stamped rear-camera photos via `stampPhoto`, "Raise defect" sheet before a failing status), `cert_reinspect_screen.dart`, `cert_dashboard_card.dart`, `cert_visuals.dart` |
| Routes | `lib/app/router.dart` `Routes.certification / certInspection / certReinspect` + `kAppRoutePatterns` |
| Queue labels | `core/offline/mutation_label_text.dart` (`sync.label.cert_item`, `sync.label.cert_submit`) |

**Local overlay.** A queued save is not on the server, so the pager would show the old answer after a refresh. The last
answer per item is kept in `sync_meta` (`cert:overlay:<inspectionId>`) and laid over the server copy until a live (not
cached) read shows a server answer at least as new; then it is dropped.

## Admins on the phone (2026-11-14)

FieldOps opens the **admin app** for an Admin (lib/app/app_root.dart). The catalog's `certification` module opens the same
screens there: `lib/admin/features/modules/specs.dart` (`/m/certification`) and three routes in `lib/admin/app/router.dart`
(`/certification…`, guarded by the catalog in `catalog_guard.dart`). All of it runs inside `TechThemed` (technician theme).

```mermaid
flowchart LR
  S[Cert screens] --> R[certRepositoryProvider]
  R --> C{certSyncClientProvider}
  C -- admin signed in --> A[adminCertSyncClient<br/>admin_token · renew via admin client]
  C -- technician --> T[syncClientProvider<br/>token]
  A --> Q[(same offline queue)]
  T --> Q
  Q -->|replayed| H[certReplayRefreshProvider<br/>re-reads lists]
```

A queued write that answers 401 on replay stays queued, so whichever client holds the wrong session never drops the other's
saves. Tests: `test/admin/admin_cert_sync_test.dart`, `test/cert_offline_queue_test.dart`.

