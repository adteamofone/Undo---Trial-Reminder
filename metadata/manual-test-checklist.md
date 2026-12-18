# Undo — Manual Test Checklist (Task 9)

Run on the borrowed iPhone from the TestFlight build, before App Store
submission. The unit tests cover the pure logic (deadline math, offsets,
grouping, gate counting, presets) in CI; everything here is the device
behavior CI can't see. Check each box on a real run — first compile signal
is the Codemagic build log, so a red build stops this list before it
starts.

## Install & onboarding
- [ ] Fresh install from TestFlight; app launches to onboarding page 1
      ("Every purchase gives you a deadline").
- [ ] Page through to page 3 (notification priming); tap "Enable
      notifications" → system prompt appears only now, never earlier.
- [ ] Allow → lands on the empty state with "Track a return" /
      "Track a free trial" buttons.
- [ ] Reinstall (or reset), this time choose "Not now" / deny the prompt →
      lands on the list; the notifications-off banner is visible, and its
      Settings deep link opens iOS Settings. Enable notifications there,
      return to the app → banner is gone.

## Adding deadlines
- [ ] Add a return: preset "Amazon" fills 30 days; deadline preview line
      shows the correct weekday + date + days left; start date cannot be
      set in the future.
- [ ] Add a trial: 7-day chip; cancel-URL field and "How to cancel" notes
      field are present (returns show photo + "Order # / notes" instead).
- [ ] Custom window via the stepper (e.g. 45 days) saves and counts down
      correctly.
- [ ] Edit an item (change amount and window) → list, countdown, and
      deadline all update.
- [ ] List groups are right: Overdue / Due today / This week / Later,
      with the "$X on the clock" header total matching the active items.

## Resolving
- [ ] Return → "Mark returned" → moves to History as "Refund pending";
      "Saved so far" does NOT increase yet.
- [ ] History → "Refund received" → "Saved so far" increases by the
      amount.
- [ ] Trial → "Mark cancelled" → counts into "Saved so far."
- [ ] Either kind → "I kept it" → in History, counts into neither Saved
      nor Missed.
- [ ] Resolved item → "Move back to active" → returns to the list and
      leaves the Saved/Missed totals; resolving it again re-counts it.
- [ ] Delete a resolved item from the detail view (with confirmation).

## Expiry sweep & notifications
- [ ] Create a 1-day trial today → tomorrow at 9:00 AM the day-of
      "converts today" notification arrives.
- [ ] Create a trial with a window that puts it 1 day out → the −1-day
      "cancel today" notification is the one that fires (the save alert).
- [ ] Leave an item unresolved past its deadline → next-day 9:00 AM
      "window closed" nudge arrives; from deadline+2 the item has moved
      to History as expired and counts into "Missed."
- [ ] Denied-permission device: no notifications arrive, banner persists
      (already covered above) — the list/badge still shows the urgency.

## Paywall & gates (sandbox account)
- [ ] Add 5 active deadlines (free) → attempt a 6th → paywall appears;
      dismiss it → the 6th item was NOT saved.
- [ ] As a free user, open an item form → tap "Add photo" → paywall
      appears (picker never opens); saving the form without a photo
      still works.
- [ ] Buy yearly in sandbox → Pro unlocks immediately; add a 6th, 7th
      deadline with no gate; attach a photo (compressed, displays in
      detail).
- [ ] Mark a return with Pro → 7 days later the refund check-back
      notification fires if still pending (device-date trick is
      acceptable for this one).
- [ ] Kill and relaunch → Pro still active. Delete/reinstall → Restore
      Purchases on the paywall restores Pro.
- [ ] Buy lifetime on a second sandbox account → "yours forever" fine
      print matches behavior; subscriptions show the auto-renew fine
      print.
- [ ] Paywall Terms / Privacy buttons: **expected to be inert until the
      TODO-DOMAIN blocker is resolved** — confirm they fail harmlessly,
      and do NOT submit until they open the real hosted pages.

## Submission blockers (not device tests)
- [ ] Real domain registered; `TODO-DOMAIN` gone from
      `Undo/App/Configuration.swift`; /privacy, /terms, /support hosted
      from the `metadata/` drafts with `[YOUR-DOMAIN]` / `[SUPPORT-EMAIL]`
      filled in; all three URLs return 200.
- [ ] App Store Connect record + the three products created with IDs
      matching `Configuration.swift`; Paid Apps Agreement / tax / banking
      active.
- [ ] Screenshots captured per `metadata/screenshot-plan.md`.
