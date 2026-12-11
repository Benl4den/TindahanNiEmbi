# TindaSari PH — project status

- Last reviewed: **2026-12-12** (Asia/Manila)
- Baseline: `main` at `3186815` (2026-11-10). The app work described below is committed; check Git status for newer local changes.
- Purpose: the starting point for future work, feature tracking, and recommendations.

## How to read this file

- **Present** means a working implementation exists in the repository; it does not promise every edge case is complete.
- **Partial / defect** means an implementation exists but has a verified gap.
- **Not implemented** means the specific capability is absent in the inspected code.
- **Recommendation** is a proposed next step, not an approved feature or product decision.
- **Source: code** means checked against the current repository. **Source: conversation** means discussed in this thread. Recheck both after later changes.

This initial review used the conversation available in this thread, the current files, tests, and Git history. It cannot recover requirements from separate chats that are not present here. Add any such requirements when they become available. The code and tests are the source of truth for implemented behavior; a conversation alone is not proof that something shipped.

## Current snapshot

- The local Restock screen opens on **All** active products. Out-of-stock items come first, then low-stock items, then stocked items. Within each group, products are ranked by the number of completed cash and UTANG sales they appeared in over the past 30 days. The Needs Restock filter was removed. Deployment is pending.
- **Existing UTANG View Details** uses the approved local redesign. It groups the amount added and both balances in one card, shows the saved note below, and wraps the footer actions on narrow screens. Entries saved before the update are supported without a database migration. Deployment to the store tablet is pending.
- The local Existing UTANG modal header shows the customer name and timestamp. Customer history shows the time and a one-line preview of the saved note when present. Stored references remain available internally.
- Product sales in customer UTANG history use the saved product name as the row title. Sales with multiple line items show the first product and the count of additional lines. View Details lists all items. This local change reads existing sales without a migration.
- **UTANG Sale View Details** uses the approved local redesign with saved product line items, a balance card, and a compact footer. It reads existing records without a migration. Production deployment is pending.
- The local Dashboard **New UTANG** total now includes existing balances recorded in the selected period and their reversals. **Total Sales** still counts product sales and **UTANG Payments** tracks collections separately. The fix reads existing ledger entries without a migration.
- The local Sales screen **Today's Sales** card excludes existing UTANG amounts from both its total and count, matching the sales-only scope of its history. Existing UTANG remains visible in customer history and the Dashboard New UTANG metric.
- The local Sales card, sales history and details, and other screens using the shared record formatter now show plain transaction labels without internal record numbers. Saved references and external payment references are preserved.

### Important: production tablet and store data

- The DBR-W09 tablet is operating in the sari-sari store in the province. The **Sunday, December 6, 2026 build** is the last verified production installation. It includes **Change Owner PIN** and digit-only input validation. That installation came from the working tree and is tracked separately from the Git baseline above.
- The December 6 update installed over the existing app and reused its database. The backup was kept for recovery. The app launched and the verified customer and UTANG tables matched the pre-update backup.
- Develop and test future changes on the Android emulator with test data. When preparing the next APK, verify it can upgrade the December 6 build in place. Test any database migration from the production schema with existing records. The updated app must open the live database directly, preserving products, stock, customer profiles, UTANG balances, and payments, including entries added after December 6.
- When the owner returns to the store, verify a fresh backup before updating and check that the existing records are intact after launch. Record the verified installation as the next production baseline.

- Integer-only entry fields now reject non-digit characters in stock quantities, package counts, low-stock levels, unit conversions, and PIN entry. Money and measurements keep decimal entry. This change is installed on the DBR-W09 tablet from the uncommitted working tree.
- The DBR-W09 tablet holds live UTANG records. On 2026-12-06 it received an in-place update from the current working tree with **Change Owner PIN**. The installed APK checksum matches the verified debug build (1.0.0+1), and the original installation date was preserved. After launch, all rows in the customer profiles, UTANG transactions, items, payments, and ledger tables matched the integrity-checked pre-update backup on the Mac. The owner PIN itself was not changed during deployment.
- Flutter/Dart app with an Android project and local SQLite database at schema version 28 (`lib/database/app_database.dart`). No iOS or desktop project is in this repository.
- The Android shell uses bottom navigation below 900dp of window width and a sidebar at 900dp and above. The local responsive update allows rotation and split screen. Each embedded page receives the width available after navigation and safe areas. Sales, Products, and UTANG product grids also account for Android text size.
- Main areas present: cash sales and transaction history; UTANG and customer accounts; GCash and Maya services; products, categories, stock, and restock; consignment and managed brands; supplier contacts; expenses and loans; reports and daily closing; owner/staff security and activity logs; backup/restore; Tindahan Profile. Source: `lib/features/` and corresponding repositories/services.
- The owner chose to make the app completely free. PLAN-02 is resolved in the current **uncommitted** tree: the Free/Pro controller, test switch, gates, previews, upsell copy, badges, and wallet-data filters are removed. GCash/Maya, loans, brands, consignment, inventory values, and product insights remain available under the existing owner/staff rules. No billing or entitlement integration was found in the inspected code/configuration.
- The recent navigation cleanup, security and backup fixes, tablet store identity, and Tindahan Profile photo action are in commit `3186815`. This commit is not evidence of a release build or device verification.
- Latest local verification (2026-12-06). All **314 Flutter tests** passed and static analysis found no issues. The owner PIN change passed at phone and tablet widths, including validation and sign-in after changing the PIN. The responsive tests replace the previous orientation-lock expectations and cover representative widths from 280dp to 1200dp, rotation, split-screen window sizes, and an active cart. Physical Android layout and native photo-picker checks remain pending.

## Requests traced from this conversation

| Discussion | Status at this review |
| --- | --- |
| Review the project and catch the owner up | Done in this thread; the findings are carried into the open-work table below. |
| Address behavioral findings before broad refactoring | SEC-01 and SEC-02 are resolved in `3186815`; DATA-01's missing newer-schema coverage is resolved in the current uncommitted tree. |
| Refactor the largest screens | Partly done in `3186815` through two dialog extractions; larger screens remain a recommendation, not a completed refactor. |
| Replace numeric navigation IDs | Done in `3186815`. |
| Show the store photo and name above tablet navigation with a smaller app brand header | Implemented in `3186815` in the expanded tablet sidebar; the collapsed rail stays compact and phone navigation is unchanged. |
| Make the Tindahan Profile camera badge work so an owner can set a store photo | Implemented in `3186815`. The profile photo opens camera/gallery choices and saves the selected photo directly; edit profile offers the same choices. Phone and tablet widget coverage passes; Android device verification is pending. |
| Follow through on photo recovery and newer data integrity | Implemented locally, uncommitted. Pending store-photo picks can recover after Android restarts the app; the integrity checker now covers newer schema areas. A native device check remains open as MEDIA-01. |
| Remove the profile icon from the Sales header on Android phones | Implemented locally, uncommitted. The Sales-only phone header now shows the menu and app brand; owner access to Tindahan Profile remains in More. Tablet sidebar is unchanged. |
| Make the app completely free and remove the Pro plan feature | Resolved locally, uncommitted (PLAN-02). Removed plan infrastructure and restrictions while keeping the working modules and owner/staff permissions. Full suite: 313 passed; analysis clean. |
| Replace developer wording and opaque record codes in owner-facing screens | Resolved locally, uncommitted for the confirmed findings (UX-01). Stored IDs remain unchanged; displayed record numbers, dates, backup and record-check messages, supplier terms, and storage labels are clearer. Phone/tablet layout and full suite verified. |
| Automatically fit phone and tablet windows | Implemented locally for the app shell, login, Sales, Products, and UTANG product selection. See responsive Android layouts below for coverage and device verification. |
| Change the Owner PIN from Settings → Security & Staff | Implemented in the uncommitted working tree and installed on the DBR-W09 tablet. The owner enters the current PIN and confirms the replacement. Forgotten-PIN recovery remains unimplemented. |
| Keep a project status, unimplemented-feature list, and future recommendations | This file establishes the baseline; `AGENTS.md` instructs future work to update it. |

No other explicit feature specification is visible in this thread. The open-work table also includes gaps found by code inspection; it does not imply the owner requested those features.

## Resolved in commit `3186815`

| ID | Status | Change and evidence |
| --- | --- | --- |
| SEC-01 | Resolved in `3186815` | `InventoryRepository.adjust` now accepts only an explicit `OWNER` role; staff and missing roles cannot post a correction. The inventory menu shows **Correct Stock** only when the repository permits it. Repository and widget regression tests cover both boundaries (`lib/repositories/inventory_repository.dart`, `lib/features/inventory/presentation/inventory_screen.dart`, `test/repositories/inventory_repository_test.dart`, `test/features/inventory/inventory_screen_test.dart`). Full suite: 309 passed; analysis clean. |
| SEC-02 | Resolved in `3186815` | PIN retries and the 30-second lockout now live in the existing SQLite `app_settings` table and are updated in one transaction. Fresh `AuthService` instances, concurrent calls, and an app restart share the limit. The login screen reads the shared remaining count (`lib/services/auth_service.dart`, `lib/features/security/presentation/auth_gate.dart`, `test/services/auth_service_test.dart`). Full suite: 312 passed; analysis clean. |
| DATA-02 | Resolved in `3186815` | New backup format 2 includes the selected Tindahan Profile photo when its file exists, validates it, restores it under the destination device's `store_images` folder, and rewrites the saved path. Existing format 1 archives remain restorable; a missing legacy photo path is cleared. The backup screen reports photo inclusion (`lib/services/backup_service.dart`, `lib/features/backup/presentation/backup_screen.dart`, `test/services/backup_service_test.dart`, `test/features/backup/backup_screen_layout_test.dart`). Focused backup tests: 10 passed; phone/tablet layout test: 1 passed; full suite before that test: 315 passed; analysis clean. Format 2 backups require an updated app; format 1 backups cannot recover a photo they never contained. |
| DATA-01 | Resolved locally, uncommitted | `DataIntegrityService` now requires the Maya, loan, daily-closing, supplier, and managed-brand tables and checks Maya service/reversal accounting, loan balances and payment state, readable closing snapshots, supplier archive state, and brand attribution membership. Corruption tests and valid Maya/loan/brand workflow checks cover the new logic (`lib/services/data_integrity_service.dart`, `test/services/data_integrity_v28_test.dart`, `test/repositories/maya_wallet_test.dart`, `test/repositories/loan_and_brand_regression_test.dart`). Analysis clean; full suite 322 passed. This is targeted coverage, not a proof of every business invariant. |

## Resolved locally, uncommitted

| ID | Status | Change and evidence |
| --- | --- | --- |
| PLAN-02 | Resolved locally, uncommitted | The Settings Developer Tools Free/Pro card, shell badges, locked previews, upgrade copy, plan service/widgets, test source, and plan-dependent wallet filters are removed. Cash Services, GCash/Maya, loans, brands, consignment, inventory values, Selecta analytics, and product details remain functional. Renamed the reusable overview panel and plan-named tests. Owner/staff authorization remains in place. `flutter analyze --no-pub`: clean; full suite: 313 passed; compact phone and tablet widget coverage included. No new APK or device check after this change. |
| UX-01 | Resolved locally, uncommitted for confirmed findings | Screen text now shows record numbers such as **UTANG sale #000009** while retaining stored `UTG-` references. Backup errors and record-check findings avoid database terms; reports format dates and show known field labels; supplier payment/delivery and storage wording is clearer. The UTANG detail dialog scrolls at compact phone width. `flutter analyze --no-pub`: clean; full suite: 314 passed. A focused UTANG detail check passed at 280dp and 320dp phone and 1200dp tablet widths after the full run. This was a source-text audit, not a live-device copy review. |

### Responsive Android layouts

The uncommitted changes remove the phone and tablet orientation restrictions and the blocking portrait-tablet prompt. The shell keeps the active page mounted during resize. Sales shows a separate cart in narrow or short windows and puts it beside the catalog when both fit. The login form can scroll on short displays. Sales, Products, and UTANG product selection use the actual grid width and the system text size to size their cards.

Automated coverage includes phone rotation, portrait tablet startup, a narrow window on a tablet display, enlarged text, keyboard insets, navigation at 900dp, sidebar expansion, and preserving a Sales cart and search. See `test/features/shell/responsive_sales_test.dart`, `test/app/theme_startup_test.dart`, and the screen tests in `test/features/{security,products,utang}/`. Physical-device rotation, split screen, and manufacturer-specific system bars still need the owner's device check.

## Open work confirmed by code

| ID | Status | Item and evidence | Recommended next step |
| --- | --- | --- | --- |
| MEDIA-01 | Partial / verification pending | The native camera/gallery flow has not been checked on Android hardware. The current uncommitted tree records an in-progress store-photo pick, calls `retrieveLostData` on Android startup, and saves a recovered photo; tests cover success and cancellation. A Pixel 9 emulator launched on 2026-11-16, but its System UI became unresponsive before the picker could be exercised. | Owner to verify camera, gallery, cancellation, restart persistence, and interrupted-picker recovery on an Android device before distribution. |
| REL-01 | Partial / defect | Android release still signs with the debug key; the application ID has a template TODO; `pubspec.yaml` remains at `1.0.0+1` with a template description (`android/app/build.gradle.kts`, `pubspec.yaml`). | Before distribution, choose the permanent ID, set up release signing and versioning, then verify a release build. |
| REL-02 | Not implemented | `README.md` remains the Flutter starter text, and no repository CI workflow is present. | Document setup, data model, backup recovery, and release steps; add a minimal analyze/test CI gate. |

## PLAN-02 completion audit — reviewed 2026-11-16

- Removed `feature_access_service.dart`, `feature_access_builder.dart`, and `pro_feature_preview.dart`, including the persisted debug plan override and plan-only tests. The former `pro_overview_panel.dart` is now the reusable `module_overview_panel.dart`.
- Removed plan checks from shell navigation, Cash Services, GCash/Maya, loans, brands, consignment, inventory values, product details, and Selecta analytics. The original working features remain; owner/staff role checks were retained.
- Transaction history, dashboard, reports, daily closing, activity logs, and staff activity now include existing GCash/Maya data without plan filtering. Repository and widget tests cover wallet visibility.
- Searched `lib`, `test`, Android configuration, and `pubspec.yaml` for plan, billing, subscription, and upsell references. Remaining `PRO` text in tests asserts that paywall labels are absent. The `pubspec.yaml` Trajan Pro font comment and Dart `StreamSubscription` are unrelated.

## UX-01 wording audit — reviewed 2026-12-05

- Converted displayed `UTG-`, `SALE-`, `PAY-`, `EXP-`, and related numeric references to named record numbers. Database references and external GCash/Maya references remain unchanged. Internal wallet service IDs are omitted from user-facing cancellation and history details.
- Reworded backup restore failures, store-record check results, supplier actions, storage labels, and daily-closing confirmation. Reports now format dates and show only mapped, non-null fields rather than database column names.
- Preserved familiar business terms such as UTANG, GCash, Maya, and gross profit where the app already explains them. Checked string paths in Flutter screens, help, surfaced service messages, and Android app label. Automated layout checks cover affected phone and tablet widths; a live-device wording review has not been done.

## Committed work from the last cycle

These entries are in `3186815`. Check `git status` for any later local changes.

| Item | State | Evidence / note |
| --- | --- | --- |
| Named navigation destinations | Committed in `3186815` | `lib/features/shell/app_destination.dart` and edits in `app_shell.dart` / `dashboard_screen.dart` replace numeric section IDs and make the staff destination allowlist explicit. This was requested after the earlier behavioral review. |
| Screen extraction | Committed in `3186815` | `consignment_dialogs.dart` and `sale_history_dialog.dart` were extracted from large screens. No broad redesign of all large screens has been done. |
| Tablet Tindahan Profile navigation | Committed in `3186815` | Existing shell changes and `test/features/shell/tablet_profile_navigation_test.dart` were already in the user's working tree when cleanup began; preserve and verify them. |
| Tablet sidebar store identity | Committed in `3186815` | `lib/features/shell/presentation/app_shell.dart` now uses a smaller TindaSari PH header and a compact photo/name card above navigation. It reads `SettingsService.storeProfile`, refreshes after profile edits, allows two name lines, and hides the card when collapsed. `test/features/shell/tablet_store_identity_test.dart` covers compact tablet, dark expanded/collapsed tablet, long name, photo/fallback, refresh, and phone layout. |
| Tindahan Profile photo action | Committed in `3186815` | The view's camera badge now opens **Take photo** or **Choose from gallery**, persists the photo without editing other fields, refreshes the tablet sidebar, and removes the previous app-owned photo after saving. The edit form uses the same chooser. `StorePhotoService.capture` stores camera images in the existing `store_images` folder. `test/features/store_profile/tindahan_profile_test.dart` covers camera/gallery selection, replacement, cancellation, and phone/tablet widths. Native picker behavior still needs a device check. |

## Uncommitted work in the current tree

| Item | State | Evidence / note |
| --- | --- | --- |
| Change Owner PIN | Installed on DBR-W09 from the uncommitted working tree | `AuthService.changeOwnerPin` verifies the owner credential, replaces it, and records the change in one transaction. Incorrect PINs share the sign-in retry limit. The owner-only Settings form is covered at 320dp and 1200dp in `test/features/security/auth_gate_layout_test.dart`. Service coverage in `test/services/auth_service_test.dart` includes staff PIN rejection and concurrent changes. |
| Interrupted store-photo recovery | Implemented locally, uncommitted | A pending marker in `app_settings` distinguishes store picks from product picks. Android startup recovers a lost store image through `image_picker`, copies it into app storage, preserves other profile fields, and clears the marker. The edit screen keeps Save disabled while selection finishes. `test/services/store_photo_recovery_test.dart` and profile widget tests cover recovery and normal picker completion. Native device verification remains open as MEDIA-01. |
| Newer-schema integrity coverage | Implemented locally, uncommitted | DATA-01 checks and tests described above. |
| Sales phone header | Implemented locally, uncommitted | Removed the decorative Owner/Staff circle from `_phoneSalesHeader` in `lib/features/shell/presentation/app_shell.dart`. Phone navigation still exposes Tindahan Profile through More; tablet sidebar is unchanged. |
| Free-app conversion (PLAN-02) | Resolved locally, uncommitted | Removed plan-only controls and infrastructure, opened all working modules, and included wallet records across screens/repositories. Analysis clean, 313 tests passed, `git diff --check` passed. No new APK or device verification after this change. |
| Owner-facing wording (UX-01) | Resolved locally, uncommitted for confirmed findings | Named displayed record numbers, plain backup and record-check messages, supplier and storage wording, formatted report dates, and a scrollable UTANG detail dialog. Analysis clean; 314 tests passed, including phone/tablet layout checks. No live-device copy review. |

## Recommendations, not approved scope

1. **Finish Android photo verification (MEDIA-01).** The owner will check camera/gallery behavior and interrupted-picker recovery on a device. Source: code and [image_picker documentation](https://pub.dev/packages/image_picker).
2. **Decide backup protection.** `.tnebackup.zip` files contain the database and photos without encryption (`lib/services/backup_service.dart`). Encryption and password recovery need a product decision before implementation. Source: code review; encryption is a recommendation.
3. **Continue incremental screen refactoring after behavior fixes.** The recent extraction reduced `consignment_screen.dart`, but `cash_sale_screen.dart`, `loan_management_screen.dart`, `inventory_screen.dart`, and other screens remain large. Extract around one tested workflow at a time. Source: conversation request and current file sizes.
4. **Prepare a distribution checklist before shipping (REL-01/02).** Include signing, permanent application ID, versioning, documentation, and automated checks. Source: code review.
5. **Review wording on a live device with a store owner.** The source-text audit and widget tests cannot establish whether every business term is familiar in daily use. Source: UX-01 audit.

## Decisions to record when made

| Decision | Current state |
| --- | --- |
| Charge for Pro or keep release features open? | Owner chose a completely free app on 2026-11-16. This supersedes PLAN-01; PLAN-02 removal is complete in the uncommitted tree. |
| Encrypt exported backups? If so, what is the password and recovery policy? | Undecided; current ZIP is unencrypted. |
| Android distribution channel, permanent package ID, and release signing owner? | Undecided; release configuration is incomplete. |
| Priority among the confirmed gaps above? | Recommendations above are suggested order, not an agreed schedule. |

## Change log

| Date | Change | Verification / source |
| --- | --- | --- |
| 2026-12-12 | Placed Restock directly below Products in the tablet sidebar and gave search more room to the left of the Restock filters. On narrow screens, search is above the filters. | Five focused Flutter tests passed, including compact phone and tablet layouts. Production deployment is pending. |
| 2026-12-12 | Moved Restock above Products in the tablet sidebar. | All eight phone and tablet shell tests passed. Production deployment is pending. |
| 2026-12-12 | Made All the default Restock view and prioritized stock status and recent demand. | 15 focused tests passed, including ranking and phone and tablet filter layouts. No database migration. |
| 2026-12-12 | Removed internal record numbers from Sales displays, shared transaction labels, and on-screen sale and payment correction messages. | 26 focused Flutter tests passed, covering record formatting, sale flows, and phone and tablet UTANG layouts. No database migration. Production deployment is pending. |
| 2026-12-12 | Fixed the Sales screen Today's Sales card to exclude existing UTANG balances. | 23 focused Flutter tests passed, including a saved credit sale and existing balance recorded together, and compact phone and tablet layouts. No database migration. Production deployment is pending. |
| 2026-12-12 | Fixed New UTANG on the Dashboard to include recorded existing amounts for the selected period. | Five focused Flutter tests passed. Phone and tablet tests cover an existing balance, a reversed duplicate, a separate payment, and the sales total. Production deployment is pending. |
| 2026-12-12 | Applied the approved UTANG Sale details design. | 18 focused Flutter tests passed, including details at 280dp, 320dp, and 1200dp and the Existing UTANG modal. Native device verification and production deployment are pending. |
| 2026-12-12 | Showed saved product names for sales in customer UTANG history. | 18 focused Flutter tests passed, including single product history, multiple items, and phone and tablet layouts. Production deployment is pending. |
| 2026-12-12 | Removed displayed record numbers from the Existing UTANG modal header and customer history rows. | 18 focused Flutter tests passed, including ledger note loading and history and modal checks at phone and tablet widths. The change reads existing data without a migration. Production deployment is pending. |
| 2026-12-11 | Made the Note or reference label in Existing UTANG details larger and bolder and placed the note in a lightly bordered section. | Four focused Flutter tests passed, including the modal at 280dp, 320dp, and 1200dp. Production tablet deployment is pending. |
| 2026-12-11 | Applied the approved Existing UTANG details modal design. | 10 focused Flutter tests passed, including balance labels, saved notes, and Done at 280dp, 320dp, and 1200dp. Native device verification and production deployment are pending. |
| 2026-12-11 | Fixed View Details omitting saved notes on existing UTANG amounts. | 10 focused tests passed, covering retrieval of the stored note and rendering at 280dp, 320dp, and 1200dp. Verified through Flutter tests. Android device deployment is pending. |
| 2026-12-11 | Recorded the December 6 production baseline and rules for emulator testing and preserving live store data during future upgrades in AGENTS.md and this tracker. | Owner confirmed the tablet is operating in the province. The December 6 deployment and record checks are documented below. |
| 2026-12-06 | Added digit-only input filtering to whole-number fields across inventory, products, consignment, and security actions. Installed an updated debug build over the existing tablet app. | Static analysis clean; 54 focused widget tests passed; `git diff --check` clean. A fresh backup was integrity checked on the Mac. Android confirmed the in-place update. The installed APK matched the verified build, the original installation date remained, and customer profiles, UTANG transactions, items, payments, and ledger entries matched the backup after launch. |
| 2026-11-10 | Created this baseline from the available conversation, code, tests, and Git history. Recorded confirmed gaps separately from proposed work. | Read-only code and Git review; no app behavior changed by this documentation. |
| 2026-11-10 | Recent uncommitted cleanup replaced numeric navigation IDs and extracted consignment and sales dialog code. Tablet Tindahan Profile navigation was already present in the tree. | Earlier validation results are recorded in **Current snapshot**. |
| 2026-11-10 | SEC-01: restricted stock correction to explicit owner role in the repository, hid the menu action for staff, and added regression coverage. Updated owner fixtures that intentionally correct stock. | `flutter analyze --no-pub`: no issues. Focused tests: 18 passed. Full suite: 309 passed. Changes remain uncommitted. |
| 2026-11-10 | SEC-02: persisted PIN retry and lockout state in `app_settings` with transactional verification, synchronized the login remaining-attempt display, and added instance, restart, concurrency, expiry, and reset tests. | `flutter analyze --no-pub`: no issues. Focused authentication tests: 8 passed. Full suite: 312 passed. Changes remain uncommitted. |
| 2026-11-10 | DATA-02: added version 2 backup support for the selected Tindahan photo, safe path rewriting on restore, version 1 compatibility, inclusion text, and transfer/validation tests. | `flutter analyze --no-pub`: no issues. Focused backup tests: 10 passed. Full suite: 315 passed. Changes remain uncommitted. |
| 2026-11-10 | Clarified that the existing Android app supports phone and tablet layouts, added a future UI check rule to `AGENTS.md`, and added a backup-screen layout regression test. | Shell breakpoint checked at 900dp. Backup screen test passed at 280dp and 1200dp; `flutter analyze --no-pub` found no issues. No app behavior changed. |
| 2026-11-10 | Added a compact store photo/name card above tablet navigation and reduced the app brand header size; kept collapsed sidebar and phone layout compact. | `flutter analyze --no-pub`: no issues. Focused phone/tablet shell tests: 6 passed. Full suite: 317 passed. Changes remain uncommitted. |
| 2026-11-10 | Connected the Tindahan Profile camera badge to camera/gallery selection and direct photo saving; reused the picker in the edit form, refreshed store identity, and guarded photo cleanup after a successful save. | `flutter analyze --no-pub`: no issues. Focused profile/tablet tests: 6 passed. Full suite: 318 passed. Native picker not device tested. Changes remain uncommitted. |
| 2026-11-16 | Corrected the tracker after commit `3186815` and recorded the remaining Android image-picker verification and recovery gap as MEDIA-01. | Read-only Git/code review and [image_picker documentation](https://pub.dev/packages/image_picker); no app behavior changed. This tracker update is uncommitted. |
| 2026-11-16 | Added recovery for a store photo selected when Android restarts the picker, guarded the profile edit form during selection, and expanded the integrity checker to the newer schema areas (DATA-01). | `flutter analyze --no-pub`: no issues. Focused recovery, integrity, profile, Maya, loan, and brand tests passed. Full suite: 322 passed. `flutter devices` showed no Android device/emulator, so MEDIA-01 device verification remains open. Changes are uncommitted. |
| 2026-11-16 | Attempted native picker verification on a Pixel 9 emulator using an isolated profile database. The emulator's System UI stopped responding before the picker could be exercised. Removed the temporary test entry point/database and reinstalled the normal app build; owner took over device testing. | Normal Android debug APK build and reinstall succeeded; existing emulator store database was preserved. No native picker result. MEDIA-01 remains open. |
| 2026-11-16 | Removed the decorative profile icon from the Sales-only Android phone header. | `flutter analyze --no-pub`: no issues. Focused phone navigation/tablet sidebar tests: 5 passed. Changes remain uncommitted. |
| 2026-11-16 | Recorded the owner's completely free app decision and audited plan-related code, tests, configuration, and documentation as PLAN-02. No app behavior changed. | Read-only `rg`/code review and Git status; removal and verification remain pending. Tracker update is uncommitted. |
| 2026-11-16 | Removed the Developer Tools Free/Pro card from Settings and switched the app-wide default controller to open access in debug and release. Updated the affected plan and navigation tests. PLAN-02 remains partial. | `flutter analyze --no-pub`: no issues. Focused tests: 8 passed. Full suite: 322 passed. Phone Settings and tablet sidebar coverage passed; no device screenshot check. Changes are uncommitted. |
| 2026-11-16 | Continued PLAN-02 by removing navigation and live inventory PRO badges and making shell wallet-data visibility unconditional. | `flutter analyze --no-pub`: no issues. Focused phone/tablet shell, wallet navigation, and inventory tests: 8 passed, including the no-PRO inventory assertion. Changes are uncommitted. |
| 2026-11-16 | Completed PLAN-02 locally: removed plan controls, services, gates, previews, labels, and data filters; kept functional features and role permissions. Renamed the reusable overview panel and plan-named tests. | `flutter analyze --no-pub`: no issues. Full `flutter test --no-pub --reporter expanded`: 313 passed, including compact phone and tablet layouts. `git diff --check`: clean. No new APK/device run. Changes are uncommitted. |
| 2026-12-05 | Completed UX-01 wording cleanup for confirmed owner-facing findings. Kept stored references stable, named displayed record numbers, reworded technical backup/check/supplier/storage messages, formatted report dates, and made UTANG details scroll at phone width. | `flutter analyze --no-pub`: no issues. Full `flutter test --no-pub --reporter expanded`: 314 passed. UTANG detail checked at 280dp, 320dp, and 1200dp; the 280dp focused rerun passed after the full suite. `git diff --check`: clean. No APK or live-device copy review. Changes are uncommitted. |
| 2026-12-06 | Enabled Android window resizing and rotation. Updated login, navigation, and the product grids in Sales, Products, and UTANG. Kept active Sales state when changing layout. | Full Flutter suite passed (311 tests). Static analysis and `git diff --check` passed. Widget tests exercised phone and tablet sizes, 160% text, and window changes. Physical Android testing is pending. |
| 2026-12-06 | Added Change Owner PIN under Settings → Security & Staff on phones and tablets. | Full suite passed (314 tests), static analysis found no issues, and `git diff --check` passed. Automated checks include incorrect current PINs, confirmation, retry limits, concurrent changes, and sign-in with the new PIN. |
| 2026-12-06 | Updated the live DBR-W09 tablet in place with the debug-signed working-tree build. | Verified app ID, signing certificate, installed APK checksum, original installation date, app launch, and equality of all five UTANG tables against the pre-update backup. Owner PIN change is covered by automated tests. The production credential was left intact. |

## Update rule

For every future project change, update this file in the same work session: adjust affected statuses and evidence, add newly found gaps or decisions, record what changed and how it was verified in the change log, and refresh the review date. Mark work as **local/uncommitted** until it is committed. Keep recommendations visibly separate from approved work. If a change does not alter a feature status, still log the material change; a change to this tracker alone does not need a recursive log entry.
