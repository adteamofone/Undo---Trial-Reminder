# Undo – Trial & Return Tracker — Design

Date: 2026-10-24. Status: concept, name, and merge approved by the user in conversation (2026-10-24); this document is the written design for builder review.
Research basis: `~/workspace/app-gap-research/REPORT.md` (live App Store scan, 2026-10-24).

## Intent and why

People lose money to deadlines they forget: a free trial silently converts to a paid subscription, or a return window closes and the item's cost is gone. Both are the *same* object — a money-back deadline — so one app tracks both. Returns (~$850B/yr in the US, ~16% of sales) and forgotten trials (~79% of consumers report being charged for one they meant to cancel, ~$45/mo average) are provably huge problems, while exact-intent apps on the App Store sit at 0–1 ratings in both keyword clusters. Undo's job: make sure the user never misses the last day to undo a purchase.

## Goals

- One list of active money-back deadlines (returns and trials), sorted by days left, urgency obvious at a glance.
- Escalating on-device reminders (7, 3, 1, and 0 days before the deadline) that keep working if the app isn't opened for weeks.
- Add a deadline in under 20 seconds: type toggle, name, amount, start date, window picked from presets (stores' return windows; common trial lengths) or custom days.
- Free tier: 5 active deadlines. Pro: unlimited, receipt/item photos, refund-received tracking. Pricing mirrors Duezy: $2.99/mo, $19.99/yr, $49.99 lifetime.
- Ship-ready in a weekend by reusing Duezy's proven patterns (SwiftUI + SwiftData, XcodeGen, Codemagic TestFlight pipeline, StoreKit 2 manager, permission-first onboarding). No server, no accounts, no analytics, no ads.

## Non-goals and anti-goals

- NOT ongoing subscription management: a trial the user keeps is marked "kept" and leaves the active list. (That is Rocket Money's turf and a different job.)
- NOT bill/payment tracking (Duezy's turf). Deadlines here are one-shot, never recurring charges.
- NOT price tracking, package/parcel tracking, or returns shipping labels.
- No bank connection, no email scanning, no sign-up. Privacy is a selling point ("no bank linking" wedge vs subscription trackers).
- Anti-goal: a generic "reminders" app. Every screen speaks money-back deadlines only.

## Constraints

- iOS 17+, Swift 5, SwiftUI + SwiftData, bundle ID `com.undo.app`. Local-only in v1 — CloudKit is out (see Builder-check resolution R4); v1 works fully offline.
- StoreKit product IDs (must match App Store Connect exactly): `com.undo.app.pro.monthly`, `com.undo.app.pro.yearly`, `com.undo.app.pro.lifetime` (monthly/yearly in a "Undo Pro" subscription group; lifetime is a non-consumable).
- App Store name: "Undo – Trial & Return Tracker" (29 chars). Subtitle: "Refund & trial deadline alerts" (30 chars). On-device display name: "Undo".
- No Mac available: builds run through Codemagic on real Apple hardware, exactly like Duezy (XcodeGen `project.yml` with `info.path` set and Info.plist excluded from sources — the fix that unblocked Duezy's build).
- The code cannot be compile-verified locally; correctness leans on (a) copying Duezy's already-structured patterns, (b) keeping deadline/notification logic in pure, testable functions, (c) XCTest unit tests that run in the Codemagic build.
- Domains/URLs in listing and paywall must NOT use a placeholder domain that could belong to someone else (Duezy lesson). Until a real domain exists, the paywall's Terms/Privacy links point at a `TODO-DOMAIN` marker in `Configuration.swift`, the listing copy is not finalised, and submission is blocked on choosing one.

## Approaches considered

- **A. Two separate apps (Returnable + TrialEnd).** Rejected by the user: doubles listing, review, and maintenance load; each app alone has a seasonal or adjacent-giant weakness that the merged app cancels out (returns spike Dec–Jan, trials spike in Jan and run evergreen).
- **B. One merged app, "Undo" (chosen).** One data model (a deadline with a type), one paywall metric (active deadlines), one keyword footprint covering both clusters (Apple indexes title + subtitle + keyword field combinatorially).
- **C. A feature inside Duezy.** Rejected: Duezy's name, keywords, and screenshots are bills; returns/trials are different search intents and a different moment (right after a purchase, not at payday).

## How it works (the parts, as decided)

### Data model — `DeadlineItem` (SwiftData `@Model`)
- `kindRaw: String` — `DeadlineKind` enum: `.return`, `.trial` (raw-string storage, Duezy pattern).
- `name: String` — item or service name ("Sony headphones", "Streaming app trial").
- `provider: String` — store or service ("Amazon", "Spotify"); chosen from presets or free text.
- `amount: Double`, `currencyCode: String` (default "USD") — money at stake: item price for a return; price after trial converts for a trial.
- `startDate: Date` — purchase date (return) or trial start date (trial).
- `windowDays: Int` — return window or trial length. Deadline is *derived, never stored*: `deadline = startOfDay(startDate) + windowDays` (calendar math, pure function, unit-tested).
- `statusRaw: String` — `DeadlineStatus`: `.active`, `.done` (returned / cancelled in time), `.kept` (user kept the item / let the trial convert on purpose), `.expired` (deadline passed while still active — shown in history, counts as a loss in stats).
- `notes: String` — for trials: where/how to cancel ("Settings → Subscriptions" or a URL pasted by the user); for returns: order number, return method.
- `cancelURL: String` — trials only, optional; opened from the detail view.
- `photoData: Data?` — receipt/item photo (Pro), stored compressed (max 1600px long edge) in SwiftData external storage.
- `createdAt: Date`, `resolvedAt: Date?`.
- Refund sub-state for returns (see R3): `returnedAt: Date?`, `refundReceived: Bool` (default false), `refundReceivedAt: Date?`.

### Presets — `Presets.swift` (pure data, no UI)
- Stores (return windows, days): Amazon 30, Target 90, Walmart 90, Best Buy 15, Costco 90 (electronics; general merchandise is effectively unlimited — preset uses 90 with a note), Apple 14, Nike 60, IKEA 365, Home Depot 90, Lowe's 90, Kohl's 180, Macy's 30, Zara 30, H&M 30. Each preset carries a `note` string shown in the form ("Electronics differ — check your receipt"). Plus "Custom" (user enters days).
- Trials (lengths, days): 3, 7, 14, 30, 90 — offered as quick chips; "Custom" allowed. Services are free text (no service presets in v1; YAGNI).
- Preset values are guidance, not truth: form always lets the user override days, and the detail view shows "window set by you/preset".

### List UI
- Single list, active items grouped exactly like Duezy's urgency groups: **Overdue** (deadline passed, still active), **Due today**, **This week** (1–7 days), **Later** (>7 days). Sorted by deadline ascending inside groups.
- Row: kind icon (return = arrow.uturn.backward / box, trial = hourglass), name, provider, amount, big days-left label ("3 days left" / "Due today" / "2 days over"), deadline date.
- Header summary when ≥1 active item: total money at stake ("$214 on the clock").
- History (resolved + expired) behind a segmented control or a "History" section toggle; expired rows show the amount in muted red with "missed".
- Empty state: two big buttons — "Track a return" / "Track a free trial" — each opening the add form with kind preselected. This is also the post-onboarding landing state.

### Add / edit form
- Segmented kind picker first; fields adapt labels ("Item" vs "Service", "Store" vs "Service", "Price" vs "Price after trial").
- Provider field with preset suggestions (returns) — picking a preset fills `windowDays` (still editable).
- Start date picker (defaults today; cannot be in the future — clamp).
- Window: preset chips + custom stepper (1–730 days).
- Deadline preview line, always visible: "Deadline: Fri, Dec 25 · 30 days left" (weekday computed, never hand-written).
- Amount: decimal pad, locale-aware parsing (Duezy milestone-5 pattern).
- Trial extras: cancel URL field, notes field labelled "How to cancel".
- Return extras: photo picker (Pro-gated at save time for non-Pro users — show the control, gate on tap with the paywall, so free users see the value), notes labelled "Order # / notes".
- Validation: name non-empty; amount ≥ 0 (0 allowed — free item / unknown price); window ≥ 1 day.

### Notifications — `NotificationManager` (Duezy milestone-3 pattern, adapted)
- Rebuild-all strategy: on any item change and on app foreground, cancel all pending Undo notifications and re-schedule from scratch. Idempotent.
- Per active item, fire at 9:00 local on deadline−7, −3, −1, and deadline day (only offsets that are still in the future and where `windowDays` allows: for a 3-day trial, offsets collapse to −1 and 0 — schedule the subset of {7,3,1,0} that is < windowDays, plus day-of; always at least day-of… and if the deadline is today, one immediate-ish reminder is not scheduled — the list/badge carries it).
- Post-deadline: if still active 1 day after the deadline, one final "Window closed — mark it kept or returned late?" notification, then stop.
- Copy is kind-specific. Return, day-of: "Last day to return Sony headphones to Amazon — $89.00 back if you do." Trial, 1-day: "Trial ends tomorrow: Music App starts charging $11.99/mo. Cancel today if you're not keeping it."
- iOS 64-pending cap: schedule nearest-first, cap at 60.
- No notifications for resolved/expired items.

### Paywall and store — `StoreManager` + `UpgradeView` (Duezy milestone-7 pattern, copied structure)
- Free gate: creating the 6th *active* deadline opens the paywall (same "bill #4" gate pattern as Duezy). Resolved items never count.
- Products: the three IDs above; StoreKit 2; `Products.storekit` for local config; restore purchases; current-entitlement check on launch and on foreground.
- Paywall sells the math: "One saved return pays for a year of Pro."
- Terms/Privacy buttons exist but point at `Configuration.termsURL/privacyURL` marked TODO-DOMAIN (see Constraints) — not shippable until a real domain is set.

### Onboarding (Duezy milestone-4 pattern)
- 3 pages, permission-first: (1) value — "Every purchase gives you a deadline" with return + trial examples; (2) how it works — "Add it in 20 seconds. We nag you at 7, 3, 1, and 0 days."; (3) notification priming — explain, then the system prompt. Denied-permission path: persistent banner in the list + Settings deep link (Duezy pattern).

### Stats (small, high-delight, cheap)
- A simple header/summary in History: "Saved so far: $X" (sum of amounts for `.done` items) and "Missed: $Y" (`.expired`). No charts in v1.

## Left to the builder

- Exact SF Symbol names per kind/status, colours, and spacing — follow Duezy's row/list styling.
- Whether History is a segmented control or a separate tab — pick the one that keeps the list code simpler; spec only requires it be reachable in ≤2 taps and not mixed into the active groups.
- Photo compression implementation details, beyond the 1600px cap.
- App icon: simple undo-arrow glyph is fine for v1 TestFlight.

## Testing

- Unit tests (XCTest, run in Codemagic) for the pure logic: deadline computation across month/year boundaries and DST, offset selection for short windows (1, 3, 7, 30 days), urgency grouping boundaries (overdue/today/7/8 days), free-gate counting (resolved items excluded), preset lookup.
- Manual device checklist (borrowed iPhone, TestFlight): onboarding incl. denied-permission path, add both kinds, edit, resolve each way, notification arrival for a 1-day trial created today, paywall at 6th active item, purchase + restore in sandbox.
- Honest limit: like Duezy, code is written without a local Mac; first compile signal is the Codemagic build log.

## Builder-check resolutions (2026-10-24)

A fresh builder reviewed this spec cold and raised 6 questions. None required the user; all six are settled here as builder calls (the user can veto any at plan review — R4 and R3 change scope and are flagged in the handover):

- **R1 — When an item becomes `.expired`:** automatically, via a sweep that runs on every launch, foreground, and notification rebuild. An item stays `.active` (Overdue group) on its deadline day and the day after (the final nudge fires at 9:00 on deadline+1). From the start of deadline+2, the sweep flips it to `.expired`, it moves to History, and it counts into "Missed". The user can resolve it manually at any time before the sweep. The planner never schedules for expired items.
- **R2 — Deadline semantics differ by kind (this is the core promise; no off-by-one):**
  - *Return:* anchor is the **date the item was received** (form label: "Date you got it", helper: "Most stores count the window from delivery — check your receipt"). `deadline = start + windowDays` (calendar days) is the **last day to return**, inclusive.
  - *Trial:* anchor is the trial start date. `deadline = start + windowDays` is the **conversion (charge) date**; the last safe cancel day is deadline−1. Copy follows this: the −1-day alert is the primary save ("Trial ends tomorrow — cancel today to avoid $X"), day-of copy says "converts today", and trial rows/badges say "converts <date>".
  - No time-of-day is captured in v1. All deadline math is `Calendar` day arithmetic (DST-safe), never seconds.
- **R3 — Refund tracking is a light sub-state, in v1:** a return marked done enters "awaiting refund" (`returnedAt` set, `refundReceived = false`) and shows "Refund pending" in History until the user taps "Refund received" (sets `refundReceivedAt`). One check-back notification fires at returnedAt+7 days, 9:00, if the refund is still pending — this check-back is the Pro part of refund tracking. "Saved so far": trial amounts count when the trial is marked cancelled (done); return amounts count **only when the refund is received**. Partial refunds are out of scope for v1. Model gains: `returnedAt: Date?`, `refundReceived: Bool`, `refundReceivedAt: Date?`.
- **R4 — CloudKit is OUT of v1 (scope call, veto-able):** local-only SwiftData, no CloudKit entitlement, no container in `project.yml`, no production-schema step at submission. Revisit for v1.1 once there's launch signal. (Duezy's sync trap is a submission risk this weekend app doesn't need; deadline data is low-stakes and re-creatable.)
- **R5 — Gate flows:** (a) Free gate — dismissing the paywall at the 6th active deadline **discards** the item (Duezy pattern; nothing is saved disabled). The gate counts whatever will be `.active` after the save, including backdated items that land in Overdue and including reactivations. (b) Photo — the gate is **on tap**: a non-Pro tapping "Add photo" opens the paywall; saving a form is never blocked by photo state. If Pro lapses, existing photos stay viewable; adding/replacing is gated again; deleting is always allowed.
- **R6 — Resolved items are editable and reactivatable:** from the detail view — edit fields, delete, or "Move back to active" (which runs the same free-gate count check as creation). All stats are **derived from current item states** (never stored totals), so reactivating a done item removes its Saved contribution until it's resolved again, and everything stays consistent.
