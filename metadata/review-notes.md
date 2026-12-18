# Undo — App Store Review Notes (Task 9)

Paste into App Store Connect → App Review Information → Notes at
submission. No demo account is needed — there are no accounts in the app.

## What the app does
Undo tracks "money-back deadlines": return windows for physical purchases
and free-trial end dates for services, in one list. The user adds a
deadline (item/service name, amount, start date, window in days — or a
store preset), and the app counts down and reminds them on-device at 7, 3,
and 1 day before the deadline and on the deadline day. Everything is
stored locally; there is no server, no sign-up, and no data collection
(see the privacy label: Data Not Collected).

## Reviewer walkthrough (2 minutes)
1. Launch → complete the 3-page onboarding. On the last page, tap
   "Enable notifications" and allow notifications (reminders are the
   core feature; if denied, a banner in the list explains why and links
   to Settings — that banner is intentional, not an error state).
2. From the empty state, tap "Track a return": name "Headphones",
   store preset "Amazon" (fills 30 days), amount 89, Save.
3. Add a second item with "Track a free trial": any service name, 7-day
   trial chip, amount 11.99, Save.
4. Tap the return → "Mark returned" → it moves to History as
   "Refund pending."
5. In History, tap "Refund received" to complete the refund flow.
   (Free — no purchase needed. Undo Pro's refund extra is the
   automatic check-back reminder 7 days after a return is marked;
   see below.)

## How to reach the paywall
The free tier allows **5 active deadlines**. To trigger the gate: add 5
active deadlines (steps above), then try to add a 6th — the Undo Pro
paywall appears and the 6th item is **not** saved unless the user
subscribes (dismissing the paywall discards it; this is deliberate).
The paywall is also reachable anytime via the "Upgrade" button in the
toolbar, and by tapping "Add photo" on an item as a free user (photos are a
Pro feature; the gate is on tap, saving is never blocked by photo state).

## Sandbox purchase path
Products (must exist in App Store Connect with these exact IDs):
- `com.undo.app.pro.monthly` — $2.99/month, auto-renewing
- `com.undo.app.pro.yearly` — $19.99/year, auto-renewing
- `com.undo.app.pro.lifetime` — $49.99, non-consumable
Monthly + yearly are in the "Undo Pro" subscription group. Use any
sandbox tester account: open the paywall → choose a plan → confirm.
Entitlement unlocks immediately; "Restore Purchases" is at the bottom of
the paywall. With Pro active: unlimited deadlines, receipt/item photos,
and the refund check-back reminder 7 days after a return is marked
(marking a refund received is part of the free tier).

## Known placeholder — TODO-DOMAIN (submission blocker, stated plainly)
**The app is not submittable in this exact state, and we know it.** The
Terms / Privacy links inside the paywall point to `TODO-DOMAIN` marker
URLs in the app's Configuration because no domain has been registered for
Undo yet. Before this build is submitted we will: register a domain,
host the drafted privacy policy / terms / support pages (drafts are
ready), and replace the markers with the real URLs. The markers exist
deliberately so the app can never silently ship pointing at a domain we
don't own.
