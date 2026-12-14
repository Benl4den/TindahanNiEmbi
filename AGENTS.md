# Project instructions

- Read [PROJECT_STATUS.md](PROJECT_STATUS.md) before planning work in this repository. Use it as a starting point, then verify relevant claims against current code, tests, and Git state.
- After every project change, update `PROJECT_STATUS.md` in the same work session. Refresh the review date, affected feature or issue statuses, evidence, and change log. Record verification and any material limitations. A tracker-only edit does not require a recursive change-log entry.
- Keep **implemented**, **partial/defect**, **not implemented**, and **recommendation** distinct. Do not turn an idea or an older conversation into an approved requirement without evidence.
- Identify local uncommitted work separately from committed behavior. Preserve existing user changes and avoid claiming a feature shipped solely because a file exists.
- **UI scope** — Current work focuses on phones only. For each new UI request, follow the layout the user specifies. If unspecified, ask “Phone, tablet, or both?” and wait for the answer before editing UI. Change only the selected layout, including when editing shared widgets. Preserve the other layout. Record the scope, sizes tested and remaining gaps in `PROJECT_STATUS.md`.
- **Adaptive phone layouts:** Use available width and height, safe areas, orientation and text scaling. Check short and tall screens, landscape and enlarged text. Keep controls clear of system bars and the keyboard. Compact decorative space before shrinking touch targets. Allow scrolling when needed to keep every action reachable.
- Preserve automatic PIN verification on the fourth digit and **Switch Account** below the keypad. Omit manual Unlock and biometric controls. When changing the phone lock screen, verify at 360 × 640 dp with default text that the profile, PIN indicators, all four keypad rows and Switch Account fit before scrolling.
- When a previously listed gap is fixed, mark it resolved with the relevant code/test evidence instead of silently deleting it. Keep this file concise enough to serve as the project's current-status reference.

## Important: production tablet and store data

- Use the **Sunday, December 6, 2026 build installed on the DBR-W09 store tablet** as the production baseline until a newer installation is verified. Track the installed build separately from Git commits and emulator builds in PROJECT_STATUS.md.
- Use the Android emulator with test data for development and verification. Future builds must upgrade the December 6 installation in place. Keep its application ID and compatible signing certificate, and use an Android version code at least as high as the installed one. If a build cannot install in place, resolve compatibility before attempting deployment.
- Preserve all live store records, including products, stock, customer profiles, UTANG balances, and payments entered since December 6. If the database changes, test the upgrade from the production schema with existing representative records before deploying. The normal update must open the existing database directly without an uninstall, storage clear, or backup restore.
- Before updating the store tablet, make and verify a fresh backup for recovery. After installation, verify that the app opens and the live records are intact, then record the deployed build and verification in PROJECT_STATUS.md.
