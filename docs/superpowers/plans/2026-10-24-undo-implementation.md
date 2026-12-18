# Undo – Trial & Return Tracker Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build Undo, an iOS app that tracks money-back deadlines (return windows + free-trial conversions) in one urgency-grouped list with escalating on-device reminders and a 5-free-deadlines paywall, ready for a Codemagic TestFlight build.

**Architecture:** SwiftUI + SwiftData, Duezy's proven shapes copied and adapted. All deadline/notification/gate logic lives in pure value-type functions (`DeadlineMath`, `NotificationPlanner`, `Gatekeeper`) operating on a `DeadlineSnapshot` value struct, so the logic is XCTest-testable without SwiftData or a device. Views and the `NotificationManager` are thin wrappers over those functions.

**Tech Stack:** Swift 5, SwiftUI, SwiftData, StoreKit 2, UserNotifications, XcodeGen (`project.yml`), Codemagic (mac_mini_m2, TestFlight workflow incl. an `xcodebuild test` gate).

**Spec:** `docs/superpowers/specs/2026-10-24-undo-design.md` (incl. Builder-check resolutions R1–R6, which this plan treats as requirements).

## Global Constraints

- iOS deployment target: 17.0. Swift version: 5.0.
- Bundle ID: `com.undo.app`. App display name: `Undo`. Store name: `Undo – Trial & Return Tracker`. Subtitle: `Refund & trial deadline alerts`.
- Product IDs (exact): `com.undo.app.pro.monthly`, `com.undo.app.pro.yearly`, `com.undo.app.pro.lifetime`. Prices: $2.99/mo, $19.99/yr, $49.99 lifetime.
- Free tier: 5 active deadlines. Gate counts items that will be `.active` after save (creations, backdated items, reactivations). Dismissing the paywall discards the pending item.
- Reminder offsets: [7, 3, 1, 0] days before deadline, filtered to offsets `< windowDays`, falling back to [0] if empty. Fire time: 09:00 local. One final nudge at deadline+1, 09:00. Pending-notification cap: 60, nearest-first.
- Deadline math is `Calendar` day arithmetic only (startOfDay-based, DST-safe) — never seconds.
- Deadline semantics (R2): return — deadline is the last day to return; trial — deadline is the conversion/charge date, last safe cancel day is deadline−1.
- Local-only v1: no CloudKit entitlement, no container, no server, no accounts, no analytics (R4).
- Paywall Terms/Privacy URLs come from `Configuration.swift` and carry a `TODO-DOMAIN` marker until a real domain exists; the app is not submittable until that marker is gone.
- Follow Duezy file/pattern conventions (raw-string enum storage on SwiftData models, rebuild-all notifications, permission-first onboarding).

## Review Focus

1. **DST / month / year boundary in deadline math** — a 30-day window starting Jan 30, or spanning the March DST change, must land on the calendar day a user would count on their fingers. Pinned by DeadlineMath tests (Task 2).
2. **Short windows (1–3 days)** — offsets must collapse to a sane subset and always include a day-of or day-before alert; a 1-day trial created today must still produce its conversion-day alert. Pinned by planner tests (Task 4).
3. **Backdated item (deadline already past at creation)** — lands in Overdue, planner emits at most the deadline+1 nudge if still in the future (else nothing), sweep expires it at deadline+2, and it counts against the free gate while active. Pinned by planner + gatekeeper tests (Tasks 3–4).
4. **Trial conversion at midnight** — the −1-day alert is the save alert; copy must say "cancel today", day-of copy must say "converts today", never "last day to cancel". Pinned by copy tests (Task 4).
5. **Reactivation at the free cap + stats consistency** — reactivating a resolved item at 5 active (non-Pro) is blocked by the gate; stats are derived from current states, so reactivating a done item removes its Saved amount until re-resolved. Pinned by gatekeeper tests (Task 3).

## File structure

```
project.yml                      — XcodeGen spec (app target + UndoTests target)
codemagic.yaml                   — undo-testflight workflow (test step, then IPA → TestFlight)
README.md                        — setup, human-touch checklist, milestone log
Undo/
  Info.plist
  App/UndoApp.swift              — @main, ModelContainer, onboarding gate
  App/Configuration.swift        — product IDs, prices, TODO-DOMAIN urls, free limit
  App/ContentView.swift          — root: list or onboarding
  Models/DeadlineItem.swift      — @Model + DeadlineKind/DeadlineStatus enums + snapshot()
  Models/Presets.swift           — store return-window presets, trial length chips
  Logic/DeadlineSnapshot.swift   — value struct the pure logic consumes
  Logic/DeadlineMath.swift       — deadline/daysLeft/group/offsets/shouldExpire (pure)
  Logic/Gatekeeper.swift         — canCreate + Stats derivation (pure)
  Logic/NotificationPlanner.swift— planned alerts + notification copy (pure)
  Notifications/NotificationManager.swift — UNUserNotificationCenter wrapper + sweep + rebuild
  Store/StoreManager.swift       — StoreKit 2 (Duezy structure, Undo products)
  Store/Products.storekit
  Views/DeadlineListView.swift   — urgency groups, summary header, segment Active|History
  Views/DeadlineRowView.swift
  Views/DeadlineFormView.swift   — add/edit, kind-adaptive labels, presets, photo picker
  Views/DeadlineDetailView.swift — actions: returned/cancelled, kept, refund received, reactivate, delete
  Views/EmptyDeadlinesView.swift — two big entry buttons
  Views/HistoryListView.swift    — resolved + expired, refund-pending badges, stats header
  Views/UpgradeView.swift        — paywall
  Views/Onboarding/OnboardingView.swift, WelcomePage.swift, HowItWorksPage.swift, NotificationPrimingView.swift
  Helpers/Formatting.swift       — currency, days-left strings, deadline preview
UndoTests/
  DeadlineMathTests.swift
  GatekeeperTests.swift
  NotificationPlannerTests.swift
  PresetsTests.swift
```

---

### Task 1: Scaffold and pipeline

**Files:**
- Create: `project.yml`, `codemagic.yaml`, `README.md`, `Undo/Info.plist`, `Undo/App/UndoApp.swift`, `Undo/App/ContentView.swift`, `Undo/App/Configuration.swift`
- Pattern source: `~/workspace/duezy/project.yml` and `~/workspace/duezy/codemagic.yaml` (adapt names/IDs; do not copy Duezy's entitlements — R4).

**Interfaces:**
- Produces: `Configuration` enum with `freeDeadlineLimit = 5`, `monthlyID/yearlyID/lifetimeID` (exact strings from Global Constraints), `termsURL`/`privacyURL` as strings prefixed `TODO-DOMAIN`.
- Produces: git repo initialised in `~/workspace/undo/` with `.gitignore` (Xcode/SPM defaults).

- [ ] **Step 1:** `git init` in `~/workspace/undo/`; write `.gitignore`.
- [ ] **Step 2:** Write `project.yml`: app target `Undo` (sources `Undo/`, excluding `**/*.md`, `Store/Products.storekit`, `Info.plist`), `info.path: Undo/Info.plist`, settings from Global Constraints, plus `UndoTests` unit-test target depending on `Undo`; scheme `Undo` building both.
- [ ] **Step 3:** Write `Undo/Info.plist` (display name Undo, `ITSAppUsesNonExemptEncryption=false`, `LSRequiresIPhoneOS=true`, portrait iPhone orientations, empty launch screen) — same shape as Duezy's fixed plist.
- [ ] **Step 4:** Write `UndoApp.swift` (ModelContainer for `DeadlineItem` — type arrives in Task 2; until then the file references it and Task 1's verification is structural only) and a placeholder `ContentView` (text "Undo").
- [ ] **Step 5:** Write `Configuration.swift` exactly per Interfaces.
- [ ] **Step 6:** Write `codemagic.yaml`: workflow `undo-testflight` mirroring Duezy's steps (install xcodegen → generate → keychain → fetch signing files for `com.undo.app` → use-profiles → **Run unit tests** `xcodebuild test -scheme Undo -destination 'platform=iOS Simulator,name=iPhone 16'` → build IPA → publish TestFlight). Env var comments list the same four encrypted vars as Duezy.
- [ ] **Step 7:** README skeleton: what the app is, human-touch checklist (GitHub repo, App Store Connect record + 3 products + API key, Codemagic env vars, domain TODO), milestone log.
- [ ] **Step 8:** Verify: `python3 -c "import yaml,sys; yaml.safe_load(open('project.yml')); yaml.safe_load(open('codemagic.yaml'))"` passes; `plutil`-equivalent plist parse via python `plistlib`. Commit: `chore: scaffold Undo project + Codemagic pipeline`.

### Task 2: Model, presets, deadline math (TDD)

**Files:**
- Create: `Undo/Models/DeadlineItem.swift`, `Undo/Models/Presets.swift`, `Undo/Logic/DeadlineSnapshot.swift`, `Undo/Logic/DeadlineMath.swift`
- Test: `UndoTests/DeadlineMathTests.swift`, `UndoTests/PresetsTests.swift`

**Interfaces:**
- Produces: `DeadlineKind { returnItem = "return", trial }`, `DeadlineStatus { active, done, kept, expired }` (String, Codable, CaseIterable).
- Produces: `@Model DeadlineItem` with stored `id: UUID` and exactly the spec's fields (incl. R3 refund fields `returnedAt`, `refundReceived`, `refundReceivedAt`; `photoData: Data?` with `@Attribute(.externalStorage)`), raw-string kind/status accessors (Duezy pattern), and `func snapshot() -> DeadlineSnapshot`.
- Produces: `struct DeadlineSnapshot: Equatable` — value copy of every model field the logic needs (id, kind, status, name, provider, amount, currencyCode, startDate, windowDays, returnedAt, refundReceived).
- Produces: `enum DeadlineMath` with `deadlineDate(start:windowDays:calendar:) -> Date`, `daysLeft(deadline:now:calendar:) -> Int`, `group(daysLeft:) -> UrgencyGroup` (`overdue <0`, `dueToday 0`, `thisWeek 1...7`, `later >7`), `reminderOffsets(windowDays:) -> [Int]`, `shouldExpire(now:deadline:calendar:) -> Bool` (true when startOfDay(now) > deadline + 1 day).
- Produces: `StorePreset(name: String, windowDays: Int, note: String)` and `Presets.stores: [StorePreset]` with the spec's 14 stores/values, `Presets.trialLengths = [3, 7, 14, 30, 90]`, `Presets.store(named:) -> StorePreset?` (case-insensitive).

- [ ] **Step 1:** Write DeadlineMathTests first: deadline across month boundary (start Jan 30 2026, 30 days → Mar 1 2026), DST week (start Mar 6 2026, 7 days → Mar 13 2026, calendar days), daysLeft signs, group boundaries (−1/0/1/7/8), offsets (30→[7,3,1,0], 7→[3,1,0], 3→[1,0], 1→[0]), shouldExpire (deadline+1 → false, deadline+2 → true). Expected: FAIL (types don't exist) — CI/local structural check only until Task 1's pipeline runs.
- [ ] **Step 2:** Implement `DeadlineMath` to the signatures above using `Calendar.date(byAdding:.day…)` and startOfDay normalisation.
- [ ] **Step 3:** Implement `DeadlineItem`, `DeadlineSnapshot`, `Presets`.
- [ ] **Step 4:** Write PresetsTests: 14 stores present, Amazon=30, Target=90, IKEA=365, lookup case-insensitive, trial lengths exact.
- [ ] **Step 5:** Verify test files reference only declared symbols (grep cross-check); commit: `feat: DeadlineItem model, presets, deadline math + tests`.

### Task 3: Gatekeeper and stats (TDD)

**Files:**
- Create: `Undo/Logic/Gatekeeper.swift`
- Test: `UndoTests/GatekeeperTests.swift`

**Interfaces:**
- Consumes: `DeadlineSnapshot`, `Configuration.freeDeadlineLimit`.
- Produces: `enum Gatekeeper` with `canCreate(activeCountAfterSave: Int, isPro: Bool) -> Bool` (pro → true; else `activeCountAfterSave <= 5`), `activeCount(in: [DeadlineSnapshot]) -> Int` (status == .active), and `struct Stats: Equatable { var saved: Double; var missed: Double }` + `stats(for: [DeadlineSnapshot]) -> Stats` implementing spec/R3 rules (trial.done → saved += amount; return.done && refundReceived → saved += amount; expired → missed += amount; kept → neither).

- [ ] **Step 1:** Write GatekeeperTests first: gate at 5 (allowed) / 6 (blocked) / pro at 99 (allowed); stats: cancelled trial $11.99 → saved 11.99; returned-not-refunded $89 → saved 0; refunded return $89 → saved 89; expired $45 → missed 45; kept → neither; reactivated done trial (status back to active) → saved 0 (Review Focus 5).
- [ ] **Step 2:** Implement `Gatekeeper` to pass the tests.
- [ ] **Step 3:** Commit: `feat: free-tier gatekeeper + derived stats`.

### Task 4: Notification planner (TDD) and manager

**Files:**
- Create: `Undo/Logic/NotificationPlanner.swift`, `Undo/Notifications/NotificationManager.swift`
- Test: `UndoTests/NotificationPlannerTests.swift`

**Interfaces:**
- Consumes: `DeadlineSnapshot`, `DeadlineMath`.
- Produces: `struct PlannedAlert: Equatable { var id: String; var fireDate: Date; var title: String; var body: String }` and `enum NotificationPlanner` with `plan(items: [DeadlineSnapshot], now: Date, calendar: Calendar = .current) -> [PlannedAlert]`, plus `alertCopy(kind:offsetDays:snapshot:) -> (title: String, body: String)` used by tests.
- Copy rules: amounts formatted with the snapshot's currency code. Return −1/0-day bodies say "last day" semantics per spec; trial −1 body must contain "cancel today", trial 0 body must contain "converts today" (Review Focus 4). Refund check-back: title "Refund check: <name>", body asks whether the refund landed.
- Planner rules (spec + R1/R3): active items — one alert per offset from `reminderOffsets`, fire at deadline−offset 09:00, only if fireDate > now; plus final nudge at deadline+1 09:00 if > now. Done returns with `refundReceived == false` and `returnedAt != nil` — one alert at returnedAt+7 09:00 if > now. Nothing for kept/expired/done-trials. Result sorted by fireDate, truncated to 60.

- [ ] **Step 1:** Write NotificationPlannerTests first: 30-day return yields 4 alerts + nudge with correct dates at 09:00; 1-day trial yields its conversion-day alert (Review Focus 2); backdated item (deadline yesterday) yields only nothing once nudge time passed (Review Focus 3); trial copy assertions (Focus 4); refund-pending alert at +7; cap: 40 active items → exactly 60 alerts, earliest first.
- [ ] **Step 2:** Implement `NotificationPlanner`.
- [ ] **Step 3:** Implement `NotificationManager` (Duezy structure): `authorizationStatus()`, `requestAuthorization()`, `refresh(for items: [DeadlineItem])` — runs the R1 sweep first (flip active→expired via `DeadlineMath.shouldExpire`, save context), then rebuild-all: clear pending, guard authorised, schedule `NotificationPlanner.plan` output as `UNCalendarNotificationTrigger`s. Called on item changes and scenePhase foreground (wired in Task 5/8).
- [ ] **Step 4:** Commit: `feat: notification planner + manager (7/3/1/0, nudge, refund check-back)`.

### Task 5: List, rows, empty state, history

**Files:**
- Create: `Undo/Views/DeadlineListView.swift`, `Undo/Views/DeadlineRowView.swift`, `Undo/Views/EmptyDeadlinesView.swift`, `Undo/Views/HistoryListView.swift`, `Undo/Helpers/Formatting.swift`
- Modify: `Undo/App/ContentView.swift` (host the list; onboarding swap arrives in Task 7)

**Interfaces:**
- Consumes: `DeadlineItem`, `DeadlineMath`, `Gatekeeper.stats`.
- Produces: `Formatting.currency(_:code:) -> String`, `Formatting.daysLeftLabel(daysLeft:kind:) -> String` ("3 days left", "Due today", "Converts tomorrow", "2 days over").
- List: `@Query` active items sorted by deadline; grouped by `DeadlineMath.group`; header shows total at stake (sum of active amounts) when ≥1 active; segmented control Active | History; `+` button opens the form (Task 6) with the Gatekeeper check (Task 8 wires the real paywall; until then the button presents the form only when `Gatekeeper.canCreate` or isPro — isPro injected via environment from StoreManager in Task 8; use a `@State` placeholder `isPro = false` replaced in Task 8).
- Row: per spec (kind icon, name, provider, amount, days-left, deadline date). Trial rows use "converts" wording.
- History: resolved + expired items, newest resolved first; expired show amount muted red + "missed"; refund-pending returns show a "Refund pending" badge; stats header from `Gatekeeper.stats` ("Saved so far" / "Missed").
- Empty state (no active and no history): `EmptyDeadlinesView` with the two spec buttons (kind preselected into the form).

- [ ] **Step 1:** Implement `Formatting` + row view.
- [ ] **Step 2:** Implement list + grouping + summary header + segment.
- [ ] **Step 3:** Implement history + stats header + empty state.
- [ ] **Step 4:** Commit: `feat: urgency-grouped deadline list, history, stats header`.

### Task 6: Form and detail

**Files:**
- Create: `Undo/Views/DeadlineFormView.swift`, `Undo/Views/DeadlineDetailView.swift`

**Interfaces:**
- Consumes: `Presets`, `DeadlineMath` (deadline preview), `Gatekeeper.canCreate` (on save and on reactivate), photo gate rule R5 (gate on tap — needs the paywall hook from Task 8; expose `onProRequired: () -> Void` closure injected by the list).
- Form: kind segmented picker (preselected from empty state), kind-adaptive labels per spec, provider text with store preset suggestions (returns) filling windowDays (editable), start date picker clamped to ≤ today, window chips (trial lengths / store preset days) + custom stepper 1…730, live deadline preview with weekday via `Date.formatted`, amount decimal field with locale-aware parsing (Duezy pattern), trial extras (cancel URL, "How to cancel" notes), return extras (photo picker via PhotosUI storing JPEG-compressed ≤1600px into `photoData`; tapping it as non-Pro calls `onProRequired` and does not open the picker — R5), save validation per spec (name non-empty; amount ≥ 0; window ≥ 1). On save of a *new active* item: check gate first; if blocked, call `onProRequired` and discard (R5).
- Detail: all fields, big days-left, deadline; actions per kind/status — Return: "Mark returned" (sets done + returnedAt, refundReceived=false), "I kept it" (kept); refund-pending: "Refund received" (sets refundReceived + date); Trial: "Mark cancelled" (done), "I kept it" (kept). Any resolved item: "Edit", "Move back to active" (gate-checked), "Delete". Every mutation triggers `NotificationManager.refresh` (via a callback/environment hook supplied by ContentView in Task 8 wiring — declare `onMutated: () -> Void`).

- [ ] **Step 1:** Implement form (create mode), incl. preview + validation.
- [ ] **Step 2:** Implement form edit mode (prefilled, same view).
- [ ] **Step 3:** Implement detail view with all status actions above.
- [ ] **Step 4:** Commit: `feat: add/edit form with presets + detail actions (refund, reactivate)`.

### Task 7: Onboarding and notifications-off banner

**Files:**
- Create: `Undo/Views/Onboarding/OnboardingView.swift`, `WelcomePage.swift`, `HowItWorksPage.swift`, `NotificationPrimingView.swift`
- Modify: `Undo/App/ContentView.swift`, `Undo/App/UndoApp.swift`

**Interfaces:**
- Pattern: Duezy milestone 4 exactly — 3 pages with spec copy beats, priming page calls `NotificationManager.requestAuthorization()` only on its CTA, denied path offers Settings deep link + continue-anyway; `@AppStorage("hasCompletedOnboarding")` gates first run in ContentView.
- Banner: when list is visible and authorisation is denied/notDetermined-after-onboarding, show the persistent banner ("Notifications are off — Undo can't warn you before a deadline") with a Settings button; status refreshed on foreground.

- [ ] **Step 1:** Implement the three pages + container.
- [ ] **Step 2:** Wire ContentView gate + banner; call `NotificationManager.refresh` on scenePhase `.active`.
- [ ] **Step 3:** Commit: `feat: permission-first onboarding + notifications-off banner`.

### Task 8: StoreKit paywall and gate wiring

**Files:**
- Create: `Undo/Store/StoreManager.swift`, `Undo/Store/Products.storekit`, `Undo/Views/UpgradeView.swift`
- Modify: `Undo/Views/DeadlineListView.swift`, `Undo/Views/DeadlineFormView.swift`, `Undo/App/UndoApp.swift`

**Interfaces:**
- Pattern: Duezy's StoreManager (StoreKit 2: `products`, `purchasedProductIDs`, `isPro`, transaction listener, `purchase(_:)`, `restore()`, entitlement refresh on launch/foreground) with `Configuration` product IDs; subscription group "Undo Pro" in `Products.storekit`, lifetime as non-consumable, prices from Global Constraints.
- Wiring: `StoreManager` as `@StateObject` in UndoApp, injected via environment; list's `+`/empty-state actions and form's save/reactivate/photo hooks call `Gatekeeper.canCreate(...)` with the real `isPro`, presenting `UpgradeView` as a sheet when blocked (`onProRequired` closures from Task 6 land here).
- UpgradeView: Duezy structure (icon, headline "Never pay for a deadline you forgot", the three products with prices, "One saved return pays for a year of Pro", restore button, Terms/Privacy links from `Configuration` — TODO-DOMAIN strings, visibly marked in code with a `// TODO-DOMAIN` comment).

- [ ] **Step 1:** Implement StoreManager + Products.storekit.
- [ ] **Step 2:** Implement UpgradeView.
- [ ] **Step 3:** Wire gates end-to-end (create, reactivate, photo).
- [ ] **Step 4:** Commit: `feat: StoreKit 2 paywall + free-tier gate wiring`.

### Task 9: Metadata pack and final verification

**Files:**
- Create: `metadata/app-store-listing.md`, `metadata/privacy-policy.md`, `metadata/terms-of-service.md`, `metadata/screenshot-plan.md`, `metadata/review-notes.md`, `metadata/privacy-labels.md`

**Interfaces:**
- Listing: store name + subtitle from Global Constraints; keyword field (92 chars, verified programmatically — an earlier 124-char draft was cut in self-review): `free trial reminder,return reminder,refund tracker,deadline,receipt,cancel reminder,exchange`; description led by the spec's pitch ("Bought it? Trying it? Either way, the clock is running…") with feature bullets covering both kinds, presets, refund tracking (Pro), privacy (no bank linking, on-device).
- Screenshots plan (6): merged list with money on the clock → return detail countdown → trial detail "converts tomorrow" → add-form presets → notification close-up → paywall math. First three carry the ASO: captions contain "return tracker" and "trial deadline" phrases.
- Privacy labels: Data Not Collected (on-device only; photos never leave the device in v1); privacy/terms docs carry `[YOUR-DOMAIN]` + `[SUPPORT-EMAIL]` placeholders like Duezy's, and review notes state the TODO-DOMAIN submission blocker plainly.
- Review notes: what the app does, no account needed, how to reach the paywall (add 6 deadlines), sandbox purchase path.

- [ ] **Step 1:** Write all metadata files.
- [ ] **Step 2:** Final verification sweep: python-lint `project.yml`/`codemagic.yaml`/`Products.storekit` (JSON) / `Info.plist`; grep that every spec requirement maps to a task deliverable (spec-coverage list in README milestone log); grep `TODO-DOMAIN` appears in Configuration + README + review notes (submission blocker is visible, not silent).
- [ ] **Step 3:** Update README milestone log (Tasks 1–9 done, code uncompiled until first Codemagic build — say so). Commit: `docs: App Store metadata pack + submission checklist`.

## Self-review notes (writing-plans checklist)

- Spec coverage: model/presets (T2), grouping/list/history/stats (T5, stats logic T3), form/photo gate (T6), notifications incl. sweep + refund check-back (T4), paywall/gates (T8, logic T3), onboarding/banner (T7), pipeline (T1), metadata/TODO-DOMAIN (T9). R1–R6 each land in a named task. CloudKit absence is deliberate (R4) and visible in T1's file list (no entitlements file).
- Placeholder gate: Task 5 declares a temporary `isPro = false` that Task 8 replaces — named explicitly in both tasks so it can't be silently forgotten.
- Type consistency: `DeadlineSnapshot`, `PlannedAlert`, `Gatekeeper.stats`, `DeadlineMath` signatures are defined once (T2–T4) and consumed unchanged later.
