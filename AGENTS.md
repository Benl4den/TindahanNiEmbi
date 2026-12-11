# Project instructions

- Read [PROJECT_STATUS.md](PROJECT_STATUS.md) before planning work in this repository. Use it as a starting point, then verify relevant claims against current code, tests, and Git state.
- After every project change, update `PROJECT_STATUS.md` in the same work session. Refresh the review date, affected feature or issue statuses, evidence, and change log. Record verification and any material limitations. A tracker-only edit does not require a recursive change-log entry.
- Keep **implemented**, **partial/defect**, **not implemented**, and **recommendation** distinct. Do not turn an idea or an older conversation into an approved requirement without evidence.
- Identify local uncommitted work separately from committed behavior. Preserve existing user changes and avoid claiming a feature shipped solely because a file exists.
- The Android app supports both phone and tablet layouts. For UI changes, check the affected screen at a compact phone width and a tablet width, including the phone navigation and tablet sidebar when relevant. The shell currently switches at 900dp.
- When a previously listed gap is fixed, mark it resolved with the relevant code/test evidence instead of silently deleting it. Keep this file concise enough to serve as the project's current-status reference.

## Important: production tablet and store data

- Use the **Sunday, December 6, 2026 build installed on the DBR-W09 store tablet** as the production baseline until a newer installation is verified. Track the installed build separately from Git commits and emulator builds in PROJECT_STATUS.md.
- Use the Android emulator with test data for development and verification. Future builds must upgrade the December 6 installation in place. Keep its application ID and compatible signing certificate, and use an Android version code at least as high as the installed one. If a build cannot install in place, resolve compatibility before attempting deployment.
- Preserve all live store records, including products, stock, customer profiles, UTANG balances, and payments entered since December 6. If the database changes, test the upgrade from the production schema with existing representative records before deploying. The normal update must open the existing database directly without an uninstall, storage clear, or backup restore.
- Before updating the store tablet, make and verify a fresh backup for recovery. After installation, verify that the app opens and the live records are intact, then record the deployed build and verification in PROJECT_STATUS.md.
