# Undo — App Privacy (Nutrition Label) Answers

For the App Store Connect "App Privacy" questionnaire. The accurate
declaration is **Data Not Collected**.

## Why "Data Not Collected" is correct
- **No analytics SDKs.** The app ships zero third-party SDKs.
- **No accounts.** There is no signup, login, or user identifier.
- **No ads, no tracking.** Nothing leaves the device for advertising or
  analytics purposes.
- **No servers at all.** Undo operates no backend. Your deadlines, notes,
  and photos are stored only in on-device SwiftData storage.
- **No iCloud/CloudKit in v1.** Unlike many apps, Undo v1 does not sync at
  all — there is no cloud copy of your data, ours or Apple's.
- **Photos never leave the device.** Receipt/item photos you attach are
  stored on your iPhone only, compressed on-device, and never uploaded
  anywhere.
- **Purchases via Apple.** Payment is processed entirely by the App Store;
  the developer receives no payment details.
- **Crash reports** (if the user opts into sharing with developers) go to
  Apple first; declaring Data Not Collected remains standard for apps with
  no first-party collection.

## Questionnaire walkthrough
1. "Do you or your third-party partners collect data from this app?" → **No**
2. Result: the store page shows **"Data Not Collected"** — a genuine
   competitive advantage; rival subscription trackers commonly collect
   financial and usage data (and ask you to link a bank account — Undo
   never does).

## Keep it true
If a future version adds iCloud sync, analytics, crash reporting SDKs, or
any account system, this label must be revisited before that version ships.
