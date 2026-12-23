# Bills feature - 6 November 2026

Implemented Estimate and Payment Voucher creation from the home page, saved bills with search and date/type filters, editable customer/payee details, date and purpose, and repeatable description/amount rows.

Estimate Balance is the cumulative item amount. Voucher Amount Paid is Total Amount minus Already Paid. Money uses integer paise. Bills do not create ledger transactions automatically.

Supabase stores structured JSON in public.bills, including all fields, ordered items, brand snapshot and template version. No PDF files are uploaded. The Flutter page preview and generated PDF share a page layout plan. PDFs are generated only for Share PDF or Download.

Drafts support editing and optimistic concurrency checks. First export finalizes the saved version. Finalized bills are immutable; revisions receive a new number linked to the original. No hard deletion is exposed.

Migration 202611060001_bills.sql was applied to the hosted project on 6 November 2026. An anonymous-role save, reload, finalize and retry check passed in a rolled-back transaction, leaving no dummy bill records. Existing public/no-login access is retained. The manual enable/disable scripts now also cover bills.

Validation: 30 Flutter tests passed; Flutter analyze reports no issues; 60 ledger and 18 bill database checks passed in local PostgreSQL/PGlite. Native Flutter templates rendered without overflow; both generated five-page PDF fixtures were inspected, including long descriptions, running totals, summary and notes continuation. Browser and Android release builds are recorded in the completion report. Actual device share/download selection still needs a phone check.

Architecture: bill_models handles validation and exact amounts; bill_repository handles Supabase persistence; bill_layout supplies pagination and Flutter rendering; bill_pdf produces exports; bill_screens handles forms, history and preview. Bundled fonts and the supplied brand artwork keep rendering offline after data is loaded.

The 390 x 844 browser check confirmed live saved-bill loading, adding rows and automatic running balances (1500 + 500 = 2000). No dummy bill was saved. The Back button now respects the unsaved-changes confirmation; a regression check covers Keep editing. All 30 Flutter tests and analysis passed again after this fix.

Final release builds succeeded: Flutter web and split Android APKs. The arm64 installer is releases/Daybook-arm64.apk (approximately 22.2 MB). The final browser preview was reloaded and visually checked after the Back-button fix.

## Saved bill deletion - 10 November 2026
Saved bills now include a trash button with a confirmation showing the bill number and customer. Cancel does nothing; errors leave the bill visible. Drafts and finalized bills can be removed. Copies previously exported remain unchanged. Deletion is stored as a tombstone, preserving original documents and revision references; deleted bills are excluded before search/pagination and cannot be saved again by stale editors. There is no in-app restore action.
Migration 202611100001_bill_deletion.sql is applied to Supabase. Live finalized-bill deletion was verified in a rolled-back transaction; no real bills were deleted and no samples were left. Validation: 31 Flutter tests, 24 bill database checks and clean Flutter analysis.

## App icon - 10 November 2026
Applied the user-approved sunglasses portrait with blue-and-white travel doodles to all five Android launcher densities and browser icons. The source is assets/branding/daybook-dad-icon.png. Only icon assets changed; app screens and records are unaffected. The approved image was created with the built-in image tool by replacing glasses with black wayfarer sunglasses while retaining the portrait and background.

## Startup animation - 10 November 2026
Added the approved bottom entrance, gentle bounce and sunglasses shine as a native Flutter overlay. It fades into the existing home screen in about 1.9 seconds, runs once per fresh app session, preserves the home state, blocks touches underneath while visible, and skips when reduced motion is requested. Uses the approved portrait as a 109672-byte JPEG with a vector clip and painted shine; no GIF, video, network dependency or additional package. The database startup error screen is not covered by the intro. Added tests for completion, blocked touches, no replay on rebuild, reduced motion and safe disposal. Android arm64 release rebuilt successfully (about 22.7 MB).
