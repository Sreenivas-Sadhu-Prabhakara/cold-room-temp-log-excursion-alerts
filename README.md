# Cold-Room Temp Log & Excursion Alerts

An offline app (Android, or the web as a PWA) for small cold stores and reefer-van operators to
prove the cold chain held. Log each chamber's temperature by hand or import a data logger's CSV;
the app **flags out-of-range readings and overdue readings as they happen**, charts every chamber,
works out each **excursion's proven and worst-case duration**, asks for the **corrective action**,
names **gaps and back-filled entries**, and keeps a **tamper-evident, SHA-256 hash-chained audit
log** whose seal you can send to a buyer or auditor.

Part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/) · explainer site:
<https://sreenivas-sadhu-prabhakara.github.io/cold-room-temp-log-excursion-alerts/>

## What it does

- **Chambers** — cold rooms, freezers, reefer vans. Each has an inclusive temperature band, how
  often a reading is due, and a tolerance (how long it may be out of range — a door opening, a
  defrost — before it counts as an excursion). The type only fills in starting limits.
- **Readings by hand** — time, temperature, who read it, a note. Out of range shows as you type
  ("6.5 °C is 2.5 °C above the limit of 4.0 °C"); saving one raises an alert and offers to
  record the corrective action. A time in the future, or a second reading in the same minute,
  is refused.
- **Data-logger import** — paste the CSV a logger's own app exports. On each row it takes the
  first date-time (or date then time) and the next number as the temperature, so row numbers,
  headers, humidity and battery columns are ignored. ISO and slash dates (day-first or
  month-first), AM/PM, seconds, °C or °F, comma / semicolon / tab separators and decimal commas.
  Minutes already logged are skipped, and every skipped line is listed with the reason.
- **Status now** — every chamber shows OK, OUT OF RANGE (since when) or READING OVERDUE, and the
  time the next reading is due. Re-checked every minute while the app is open.
- **Per chamber, over 24 h / 7 / 30 days** — chart with the band shaded and out-of-range points in
  red; lowest, highest, mean, count out of range, and the share of logged time in range (each
  reading holds until the next, capped at the gap allowance).
- **Excursions** — a run of consecutive out-of-range readings. *Proven* duration runs from its
  first to its last out-of-range reading; *worst case* from the last good reading before it to
  the first good reading after (or now). Proven longer than the tolerance is an **excursion**;
  only worst case longer is a **possible excursion** (the readings are too far apart to show it
  was brief); within the tolerance even at worst is **brief**. Each can carry corrective actions.
- **Findings and verdict** — excursions make the period **EXCURSION**; possible excursions
  without an action, excursions without an action, gaps (readings more than 1.5 intervals
  apart), late hand entries (typed in more than *n* minutes after being read, default 60),
  a chamber still out of range, or no readings at all make it **CHECK**; otherwise
  **IN CONTROL**.
- **Void, never delete** — a wrong reading is voided with a reason; it stays in the record and the
  report, struck out. Each reading keeps the limits it was logged with, so editing a chamber's
  band never re-judges the past.
- **Tamper-evident audit log** — every settings change, chamber, reading, void and corrective
  action is appended as an entry whose SHA-256 hash covers it and the hash before it. The app
  re-checks the chain and also that every stored reading, void and action still matches its log
  entry (so editing the stored data behind the app shows). The last hash is the **seal**.
- **Export** — a plain-text report per chamber and period (site, licence no., limits, verdict
  and findings, summary, excursions with actions, every reading, the audit seal, signature
  lines), a readings CSV, and the audit log CSV, through the device's share sheet. A box in the
  app checks a pasted audit log CSV against a seal.

Temperatures are integers in hundredths of a degree Celsius (more than two decimals are rounded
half away from zero; °F is converted exactly then rounded), and times are whole wall-clock
minutes, so limits compare exactly: 4.00 against a limit of 4.00 is in range.

### Worked example

From `test/fixtures.dart`; the explainer page shows the report. The figures are made up.

**Cold room 1**, 0 to 4 °C, a logger every 15 min, 30 min tolerance, night of 7 Dec 2026: 3.0 °C
except 5.2 °C at 01:15 (a door; at worst 30 min → **brief**) and a compressor trip from 03:00
(4.8 °C) peaking at **8.2 °C** at 03:30, last out at 04:45, back to 3.8 °C at 05:00 — proven
**1 h 45 min**, at worst **2 h 15 min** → **EXCURSION**. 25 readings, 9 out of range, mean
4.01 °C, logged time in range **64.0 %**. Audit log: 33 entries, seal
`10c60b54ca47faa74c370df7bb482500535b1ecf1c3adbb44e4cbf0e6939655c`.

**Reefer KA-01**, 0 to 5 °C, by hand every 4 h: 4.0 at 06:00, 6.5 at 10:00, 4.5 at 14:00 typed
in at 18:30, then nothing until 23:00 → **CHECK**: a possible excursion (at worst 8 h), a 9 h
gap, and a late entry.

### Checking an exported audit log yourself

Each entry's `hash` is SHA-256 of `seq|at|kind|detail|prev` (UTF-8), where `prev` is the previous
entry's hash and the first entry's `prev` is 64 zeros:

```python
import csv, hashlib, sys
prev = '0' * 64
for r in csv.DictReader(open(sys.argv[1], encoding='utf-8', newline='')):
    line = f"{r['seq']}|{r['at']}|{r['kind']}|{r['detail']}|{prev}"
    ok = r['prev'] == prev and hashlib.sha256(line.encode()).hexdigest() == r['hash']
    if not ok: sys.exit(f"BROKEN at entry {r['seq']}")
    prev = r['hash']
print('intact; seal', prev)
```

The log is intact up to a seal you were given if that seal appears as one of its hashes.

## Who it's for

Micro cold-storage operators, pack-houses, FPO collection centres and reefer-van owners in India
and the Philippines who must show a buyer, a food-safety officer or a HACCP auditor that each
chamber stayed in its band — and who today keep a paper sheet that gets lost or filled in later.
Large type and buttons for use at the chamber door; no account.

## The rules it works with

| Rule | What the app does with it |
|---|---|
| Food Safety and Standards Act, 2006 and **Schedule 4** of the Food Safety and Standards (Licensing and Registration of Food Businesses) Regulations, 2011 — general hygienic and sanitary practices (India, FSSAI) | Keeps the storage-temperature record with corrective actions; prints your FSSAI licence / registration no. as declared. Check the part of Schedule 4 for your licence category for exactly what must be logged. |
| Food Safety Act of 2013 (**Republic Act No. 10611**) and FDA Act of 2009 (**Republic Act No. 9711**) (Philippines) | Same record; prints your FDA License to Operate no. as declared. |
| Codex Alimentarius **General Principles of Food Hygiene (CXC 1-1969)**, HACCP | Monitoring of a cold-storage critical limit (principle 4), corrective action (principle 5), documentation and records (principle 7). Critical limits come from your own hazard analysis. |
| Storage temperature limits | User-set per chamber. Starting values (0 to 4 °C chilled, −25 to −18 °C frozen, 0 to 5 °C chilled reefer) are common practice, not a rule — **check current rules**, the product's storage condition and your buyer's spec. |
| Tolerance, reading interval, late-entry threshold | User-set (defaults 30 min, 4 h, 60 min) — take them from your HACCP plan. |

## Install and run

Flutter 3.44+ (Dart 3.12). Android or web; nothing else is needed.

```sh
flutter pub get
flutter test        # 50+ tests: excursions, gaps, statistics, audit chain, tamper checks,
                    # logger CSV import, report, and the app's screens
flutter analyze

flutter run                                           # phone or emulator
flutter build apk --release
flutter build web --release --no-web-resources-cdn    # PWA in build/web, no CDN fetches
```

Code layout: `lib/domain` is all the logic in pure Dart (no Flutter import, checked by
`test/domain_purity_test.dart`); `lib/data` stores one JSON document with `shared_preferences`;
`lib/ui` is the screens. Dependencies: `crypto` (SHA-256), `shared_preferences`, `share_plus`.

## Scope and accuracy

- **No direct Bluetooth.** Cheap BLE / USB loggers come with their own app that exports CSV; this
  app imports that CSV (pasted as text). Pairing with sensors would need a per-model plugin.
- **Alerts are on screen only**, while the app is open: no push notification, SMS or alarm
  sound. Overdue status is computed when the app is opened and every minute after.
- **Tamper-evident, not tamper-proof.** The hash chain shows any edit, deletion or reordering of
  past entries, and a mismatch between stored readings and the log. Someone with the device can
  still wipe the data and rebuild a whole new log — so the protection is only as good as the
  seal leaving the device: send it to your buyer or auditor daily.
- **The device clock is trusted.** "Entered at" times come from the phone's clock; a phone with
  a wrong clock produces wrong late-entry flags. Times have no time zone (one site, wall clock).
- Durations between readings are bounded, not known: the app reports proven and worst-case
  duration rather than guessing. It does not interpolate, compute mean kinetic temperature, or
  judge whether product is still safe after an excursion — that is the corrective action's job.
- Holds no legal temperature limits for any product; every limit is entered by you.
- Licence / LTO numbers are printed as declared, never verified.
- **Network:** the app itself makes no network calls and sends no data anywhere. Roboto is
  bundled in `assets/fonts/`, so the *web* build no longer fetches it from Google Fonts on load;
  build with `--no-web-resources-cdn` and CanvasKit is served from your own host too, which
  leaves `build/web` self-contained. One case remains: a character the bundled Roboto has no
  glyph for — a non-Latin script, an emoji — typed into a chamber name or a note makes
  Flutter's web engine ask `fonts.gstatic.com` for a matching Noto font, and shows as an empty
  box when there is no network. None of the app's own text needs one, and
  `test/web_fonts_test.dart` fails the build if that changes. The Android app fetches nothing.
- No cloud sync, multi-user access or backup; no PDF (share the text report to a printer app).
  English only.
- Imported CSV: dates like `08/12/2026` need the day-first / month-first choice; rows with a
  comma as both separator and decimal mark cannot be read.

## Licence

MIT — see [LICENSE](LICENSE). The bundled Roboto font is Apache-2.0 — see
[`assets/fonts/LICENSE-Roboto.txt`](assets/fonts/LICENSE-Roboto.txt).
