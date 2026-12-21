# Ciro Fuel — Design Inventory

**Source**: Figma file `Untitled` — key `QfFkhr446lqQCdY1W1tyL8`, page `Page 1` (`0:1`)
**Pulled**: 2026-12-06 via Figma MCP (`get_metadata`, `get_screenshot`, `get_design_context`, `get_variable_defs`)
**Scope**: every frame that belongs to Ciro Fuel. Description only; no code.
**Styling decision (2026-12-07), replaces the one of 2026-12-06**: Ciro Fuel follows the **real UI** in `screenshots/real_ui/` (owner home, start, dashboard scan and review, fueling, pump scan and review, receipt). Its palette, Cairo font, logo lockup and layouts apply to every Fuel screen. The flow rules of the spec do not change: where the real UI draws something the spec rules out, §8 says what is built instead. §5 is kept as history; §8 wins where they differ.

> Earlier decision (2026-12-06), now replaced: build Ciro Fuel with the project's own assets, fonts and color palette, and use Figma for layout, content and flow only.

> The first link (`PUdvMhJHDucJDl8lp7HL4U`) was not readable by the connected Figma account. Everything here comes from `QfFkhr446lqQCdY1W1tyL8`.

Frame link pattern: `https://www.figma.com/design/QfFkhr446lqQCdY1W1tyL8/Untitled?node-id=<id with - instead of :>`

---

## 1. Board map

The page has one parent section, `Website` (`1:359`). Only two of its sections hold Ciro Fuel frames.

| Section | Node | Contents |
|---|---|---|
| Ciro-App | `1:712` | Only a pasted WhatsApp image (`1:713`). No frames. |
| fuel dash-driver | `1:711` | **Empty** |
| fuel dash-owner | `1:360` | **Empty** |
| Owner | `1:599` | 1 frame: `Owner / Home` |
| Driver | `1:361` | **Empty** |
| Verification | `1:363` | 9 frames: the driver fueling flow (C-01…C-06, plus B-11 and a second "C-02") |
| Solutions | `1:362` | **Empty** |

Outside `Website` (supporting material, not screens):

| Item | Node | Notes |
|---|---|---|
| Wallet Card · Al Rajhi (component set) | `1:714` | 2 variants, **both named `Property 1=Default`**: `1:753` (balance hidden, used on Owner/Home) and `1:715` (balance shown, not used in any frame) |
| AI Photos (cars & people) | `1:804` | Image sources: `Photo/Car/Land Cruiser 2024`, `Camry 2023`, `F-150 2024`; `Photo/Person/Owner`, `Ahmed`, `Fahd`, `Saad`, `Khaled` |

**Figma variables**: none of the screens use any. `get_variable_defs` returns `{}` for `Owner / Home`. The board as a whole only has `neutral/700 #3C454B`, `neutral/800 #222A30` and `xl = 24`, which belong to the board's section backgrounds, not to UI. Every screen color is a hard-coded hex value (see §5).

**Prototype links**: the MCP tools don't show prototype wiring. In each screen's "Leads to" column, the destinations come from frame order, step labels and button text. They are **inferred**, not read from Figma.

---

## 2. Flows at a glance

### Driver fueling flow (section `Verification`)

```
C-01 Start ──► C-02 Scan · Live ──► C-02 Scan · Verified (sheet) ──► C-03 Start Fueling
                    ▲                         │ "إعادة التصوير"
                    └─────────────────────────┘
C-03 ──► C-04 Pump Camera ──► C-05 Pump Review ──► C-06 Paid (final) ──► [driver home — not drawn]
              ▲                      │ "إعادة التصوير"
              └──────────────────────┘

Unplaced: 1:583 "C-02 Scan · Verified" (actually an odometer-only live scan, "step 3 of 4")
Alternate: 1:364 "B-11 Done" (an older "done" screen, hidden under C-03 on the canvas)
```

### Owner (section `Owner`)

```
[Ciro Connect] ◄── back ── Owner / Home ──► (top-up, lists, details, profile — none drawn)
```

### Roles, as the screens describe them

- **Owner**: funds a fuel wallet (Al Rajhi card), owns the vehicles, assigns drivers, sees the transaction log.
- **Driver**: has an assigned vehicle. They photograph the odometer and the Ciro sticker, fuel up, photograph the pump display, and payment runs automatically. C-01 says: "the owner transfers the amount to your card and it's paid automatically".

---

## 3. Screens

All frames are 390 × 844 (iPhone 14/15 size), except `Owner / Home`, which is 390 × 1028 and scrolls.
Every screen is **Arabic, RTL**. None has an English version (see §3.12).

Shared chrome, used by several screens and described once:

- **Flow Header** (component `1:50`): 76 px row. A white 48 × 48 **Close (X)** button with radius 16 sits on the *left*, a centered title and step label in the middle, and a 48 × 48 **Back (chevron)** on the *right*. An optional 4-segment **Progress** bar (`1:18`) sits underneath.
- **Camera Header** (`1:173`): the same layout on a dark camera view, with translucent buttons. **Flash** is on the *left* and **Close** on the *right*. Close is on the opposite side from the Flow Header.
- **Camera Controls** (`1:183`): **Tips (i)** on the left, a 76 px **Shutter** in the center, a **Zoom "1x"** button on the right.
- **Primary button**: full width, filled brand green, white label, optional leading icon. In the app: `AppColors.primary`, `AppTypography.buttonText`.
- **Secondary button**: full width, white with a thin border, brand-green label. In the app: `AppColors.surface`, `AppColors.divider` border, `buttonText` colored `AppColors.primary`.

Figma colors and sizes are quoted below only to identify elements. §5 gives the project token to use for each.

---

### 3.1 Driver / Fuel C – 01 Start
**Node** `1:389`

**What it shows**: the entry point of a new fueling run. A green gradient **Vehicle Card** shows the driver's assigned car (Camry illustration, fuel type chip, plate, model/year). Below it a **Steps** card explains the 3 steps, and a note at the bottom reminds the driver to be at a fuel station.

| Element | Arabic | English (gloss) |
|---|---|---|
| Header title | عملية تعبئة جديدة | New fueling |
| Header subtitle | 4 خطوات · أقل من 3 دقائق | 4 steps · under 3 minutes |
| Card label | المركبة المخصصة لك | Your assigned vehicle |
| Fuel chip | بنزين 95 | Petrol 95 |
| Plate / model | ر ب د 4271 / كامري 2023 | plate / Camry 2023 |
| Section title | خطوات العملية | Process steps |
| Step 1 | صوّر العداد وكود Ciro — لقطة واحدة للعداد والملصق المثبّت بجانبه | Photograph the odometer and Ciro code — one shot of the odometer and the sticker fixed beside it |
| Step 2 | التعبئة وتصوير المضخة — صوّر شاشة المضخة بعد انتهاء التعبئة | Fuel up and photograph the pump — photograph the pump screen after fueling |
| Step 3 | الدفع تلقائياً — يحوّل المالك المبلغ لبطاقتك ويُدفع تلقائياً | Automatic payment — the owner transfers the amount to your card and it's paid automatically |
| Note | تأكد أنك داخل محطة الوقود قبل البدء | Make sure you're inside the fuel station before starting |
| Primary button | ابدأ العملية | Start |

| Button | Leads to (inferred) |
|---|---|
| ابدأ العملية (primary, no icon) | C-02 Scan · Live |
| Close (X) | Leaves the flow → driver home (not drawn) |
| Back (chevron) | Previous screen → driver home (not drawn) |

**Inputs**: none. The vehicle and fuel type are shown, not picked.
**Validation hints**: the location note implies a geofence check before starting.
**States drawn**: default only. The header's progress bar is turned off here.
**Icons**: fuel (chip and step 2), scan frame (step 1), credit card (step 3), map pin (note), X, chevron.

---

### 3.2 Driver / Fuel C – 02 Scan · Live
**Node** `1:417`

**What it shows**: a full-screen camera aimed at the dashboard. The app detects three things live: the **odometer**, the **Ciro sticker** (a QR code inside the Ciro mascot sticker) and the **fuel gauge**. Overlays mark each object as it is detected, and a chip bar at the bottom shows each item's progress.

| Element | Arabic | English (gloss) |
|---|---|---|
| Header title | صوّر العداد وكود Ciro | Photograph the odometer and Ciro code |
| Header step | الخطوة 1 من 4 | Step 1 of 4 |
| Top hint | وجّه الكاميرا نحو العداد وملصق Ciro معاً | Point the camera at the odometer and the Ciro sticker together |
| Detect tag (odometer, scanning) | جارٍ قراءة العداد | Reading odometer… |
| Detect tag (sticker, done) | كود Ciro | Ciro code |
| Scan chips | مؤشر الوقود · العداد · كود Ciro | Fuel gauge · Odometer · Ciro code |
| Zoom | 1x | — |

**Detection states drawn on this one frame**:
- Odometer box: **dashed white** border = still reading. The tag is dark and shows a spinner.
- Sticker box: **solid `#2EB875`** border with a 12 % green fill = detected. The tag is white with a green check.
- Scan Chip (`1:201`) has three variants: **Pending** (empty outlined circle, 70 % white text) for مؤشر الوقود; **Loading** (spinner) for العداد; **Done** (green check) for كود Ciro.

| Button | Leads to (inferred) |
|---|---|
| Shutter | Captures the frame → C-02 Scan · Verified. It's unclear whether capture is manual or happens automatically once all chips are done; the design shows both a shutter and live auto-detection. |
| Flash | Turns the torch on/off. The "on" state isn't drawn. |
| Close (X) | Cancels the flow. No confirmation is drawn. |
| Tips (i) | Tips sheet (not drawn) |
| Zoom 1x | Cycles the zoom. Other zoom values aren't drawn. |

**Inputs**: a **live camera capture** that reads three things:
- odometer number (OCR)
- Ciro sticker QR (ties the photo to this vehicle)
- fuel gauge level

**Validation hints**: all three chips must reach Done. The odometer reading is shown (`48,215 كم`) and the sticker is matched to the vehicle (see 3.4).
**Assets**: dashboard photo (`Photo/Dashboard`), Ciro sticker vector (rotated 4°), guide-frame corner brackets.

---

### 3.3 Driver / Fuel C – 02 Scan · Verified *(misnamed — actually an odometer-only scan)*
**Node** `1:583`

**What it shows**: the same camera layout as 3.2, but it asks **only for the odometer** and labels itself **step 3 of 4**. The sticker is visible but not boxed. There is a single chip, `العداد`, which already shows ✓ Done, while the detect tag still says "reading". Those two contradict each other.

| Element | Arabic | English (gloss) |
|---|---|---|
| Header title | صوّر العداد *(trailing space in the source)* | Photograph the odometer |
| Header step | الخطوة 3 من 4 | Step 3 of 4 |
| Top hint | وجّه الكاميرا نحو العداد | Point the camera at the odometer |
| Detect tag | جارٍ قراءة العداد | Reading odometer… |
| Scan chip | العداد (Done) | Odometer |

Buttons, inputs and assets: same as 3.2.
**Open question**: is this a separate odometer re-read (for example after fueling), a fallback when the sticker can't be read, or a leftover? It shares a frame name with `1:437`.

---

### 3.4 Driver / Fuel C – 02 Scan · Verified
**Node** `1:437`

**What it shows**: the captured dashboard frame, frozen and dimmed with a 22 % dark overlay and scrolled up. Green boxes mark the odometer (`48,215 كم` ✓) and the sticker (`كامري 2023` ✓). A **bottom sheet** (radius 28 at the top, with a grabber) lists the four checks that passed.

| Element | Arabic | English (gloss) |
|---|---|---|
| Header title | مراجعة البيانات | Review data |
| Header step | الخطوة 1 من 4 | Step 1 of 4 |
| Detect tags | 48,215 كم · كامري 2023 | 48,215 km · Camry 2023 |
| Sheet title | تم التحقق من البيانات | Data verified |
| Sheet subtitle | صورة حيّة من الكاميرا · اليوم 9:41 ص | Live camera photo · Today 9:41 AM |
| Check 1 | المركبة — كامري 2023 · ر ب د 4271 · مطابقة | Vehicle — Camry 2023 · plate · matched |
| Check 2 | عداد الكيلومترات — 48,215 كم | Odometer — 48,215 km |
| Check 3 | مؤشر الوقود — أقل من ربع خزان · تحتاج حوالي 50 لتر | Fuel gauge — under a quarter tank · needs about 50 L |
| Check 4 | الموقع — محطة وقود · طريق الملك فهد، الرياض | Location — fuel station · King Fahd Rd, Riyadh |
| Primary button | التالي: ابدأ التعبئة | Next: start fueling |
| Secondary button | إعادة التصوير | Retake |

| Button | Leads to (inferred) |
|---|---|
| التالي: ابدأ التعبئة (fuel icon) | C-03 Start Fueling |
| إعادة التصوير (refresh icon) | C-02 Scan · Live |
| Close (X) | Cancels the flow. (The Flash button exists but is set to 0 % opacity here.) |

**Inputs**: none to edit. This screen only shows what the scan read.
**Validation hints**:
- "صورة حيّة من الكاميرا" (live camera photo) suggests gallery uploads aren't allowed.
- The vehicle has to match the sticker ("مطابقة").
- The location has to be a fuel station.
- The fuel gauge reading sets the expected litres.

**States drawn**: all four checks passed. There is **no failed or mismatch variant** of the Check Row.
**Icons**: check badge, car, road (odometer), gauge, map pin, fuel, refresh.

---

### 3.5 Driver / Fuel C – 03 Start Fueling
**Node** `1:466`

**What it shows**: instructions for the attendant fill. A status illustration (fuel pump icon inside soft concentric green circles), a headline with the fuel grade, a card with the expected numbers, and a green tip saying payment is automatic.

| Element | Arabic | English (gloss) |
|---|---|---|
| Header title | التعبئة | Fueling |
| Header step | الخطوة 2 من 4 | Step 2 of 4 |
| Headline | اطلب تعبئة بنزين 95 | Ask for Petrol 95 |
| Body | بعد انتهاء التعبئة، صوّر شاشة المضخة بحيث يظهر المبلغ وعدد اللترات بوضوح. | After fueling, photograph the pump screen so the amount and litres are clearly visible. |
| Row | الكمية المتوقعة — حوالي 50 لتر | Expected quantity — about 50 L |
| Row | سعر اللتر — 2.33 ر.س | Price per litre — SAR 2.33 |
| Row | المبلغ التقريبي — حوالي 116.50 ر.س | Approx. amount — about SAR 116.50 |
| Tip | الدفع يتم تلقائياً بعد تصوير المضخة. | Payment happens automatically after photographing the pump. |
| Primary button | صوّر شاشة المضخة | Photograph the pump screen |

| Button | Leads to (inferred) |
|---|---|
| صوّر شاشة المضخة (camera icon) | C-04 Pump Camera |
| Back | C-02 Scan · Verified |
| Close (X) | Cancels the flow |

**Inputs**: none.
**Validation hints**: the expected litres and approximate amount form a soft limit for the later pump check (3.7).
**Layout note**: the footer sits right under the tip (y = 624), not pinned to the bottom like the other screens, which leaves an empty band under the button.
**Canvas note**: this frame lies **exactly on top of** `B-11 Done` (`1:364`) at the same position.

---

### 3.6 Driver / Fuel C – 04 Pump Camera
**Node** `1:484`

**What it shows**: a camera aimed at the pump display (SALE/SAR `104.20`, LITRES `44.72`, PRICE `2.33`). It has a guide frame and two hint pills, and **no live detection overlays**: capture is manual.

| Element | Arabic | English (gloss) |
|---|---|---|
| Header title | تصوير شاشة المضخة | Photograph the pump screen |
| Header step | الخطوة 2 من 4 | Step 2 of 4 |
| Top hint | اجعل شاشة المضخة كاملة داخل الإطار | Keep the whole pump screen inside the frame |
| Bottom hint | اضغط زر التصوير عندما تظهر الأرقام بوضوح | Press the shutter when the numbers are clear |

| Button | Leads to (inferred) |
|---|---|
| Shutter | Analysis (not drawn) → C-05 Pump Review |
| Flash / Close / Tips / Zoom | As in 3.2 |

**Inputs**: a **camera capture** of the pump display, read by OCR: amount, litres, price per litre.
**Validation hints**: the whole display must fit inside the frame, and the digits must be legible.
**Asset**: `Photo (camera preview)`, a pump display photo. Its labels are Arabic and English (المبلغ / SALE SAR, الكمية / LITRES, سعر اللتر / PRICE), but that text is in the photo, not in the UI.

---

### 3.7 Driver / Fuel C – 05 Pump Review
**Node** `1:497`

**What it shows**: the captured pump photo (354 × 224, radius 20) with an **"تم تحليل الصورة"** (photo analyzed) badge, then the values read from it as check rows, including a **price match against the station**.

| Element | Arabic | English (gloss) |
|---|---|---|
| Header title | مراجعة الصورة | Review photo |
| Header step | الخطوة 4 من 4 | Step 4 of 4 |
| Photo badge | تم تحليل الصورة | Photo analyzed |
| Title | تأكد من البيانات | Check the data |
| Subtitle | إذا كانت هناك بيانات غير صحيحة، أعد التصوير. | If anything is wrong, retake the photo. |
| Check | المبلغ — 104.20 ر.س | Amount — SAR 104.20 |
| Check | عدد اللترات — 44.72 لتر | Litres — 44.72 L |
| Check | سعر اللتر — 2.33 ر.س | Price per litre — SAR 2.33 |
| Check | مطابقة السعر مع المحطة — السعر مطابق | Price matches the station — price matches |
| Primary button | تأكيد البيانات | Confirm data |
| Secondary button | إعادة التصوير | Retake |

| Button | Leads to (inferred) |
|---|---|
| تأكيد البيانات (check icon) | Payment (no processing screen drawn) → C-06 Paid |
| إعادة التصوير (refresh icon) | C-04 Pump Camera |
| Back | C-04 |
| Close (X) | Cancels the flow |

**Inputs**: none to edit. The driver **can't correct a value**; the only way to fix one is to retake.
**Validation hints**:
- price per litre must match the station's posted price
- amount must equal litres × price (104.20 ≈ 44.72 × 2.33 ✓)
- the amount should be checked against the C-03 estimate and the wallet balance (the screen doesn't say this)

**Progress bar**: it shows **3 segments with 2 filled**, while the label says "4 of 4". See §6.

---

### 3.8 Driver / Fuel C – 06 Paid (final)
**Node** `1:518`

**What it shows**: the payment receipt. A green status pill, a large blue **bank card** (Al Rajhi, driver name, last 4 digits, EMV chip, contactless mark, mada logo, `VISA`, amount `104.20`), a heading, and a breakdown card.

| Element | Arabic | English (gloss) |
|---|---|---|
| Header title | تمت العملية | Completed |
| Header subtitle | اليوم، 9:52 ص | Today, 9:52 AM |
| Status pill | تم الدفع تلقائياً | Paid automatically |
| Card | •••• 4417 · أحمد علي · مصرف الراجحي / alrajhi bank · المبلغ المدفوع ر.س 104.20 · VISA | card no. · holder · bank · amount paid · network |
| Heading | تم الدفع للمحطة | Paid to the station |
| Row | عدد اللترات — 44.72 لتر | Litres — 44.72 L |
| Row | سعر اللتر — 2.33 ر.س | Price per litre — SAR 2.33 |
| Row | مصدر المبلغ — بطاقة المالك | Source of funds — owner's card |
| Row | تم الخصم من — بطاقتك •••• 4417 | Debited from — your card •••• 4417 |
| Row (green, bold) | قيمة التفويض — 104.20 ر.س | Authorization amount — SAR 104.20 |
| Primary button | العودة للرئيسية | Back to home |

| Button | Leads to (inferred) |
|---|---|
| العودة للرئيسية (home icon) | Driver home (not drawn) |
| Close (X) | Driver home. The Back button is set to 0 % opacity on this screen. |

**Inputs**: none.
**States drawn**: success only.
**Content notes**: the card carries **both a mada logo and a "VISA" wordmark**. The source of funds is the "owner's card" while the debit is from "your card"; this matches C-01 step 3 (the owner tops up the driver's card), but the wording needs product sign-off.

---

### 3.9 Driver / Fuel B – 11 Done *(alternate / likely superseded)*
**Node** `1:364`

**What it shows**: a different completion screen. A large check inside a green gradient circle, a success headline, and a receipt card with the vehicle thumbnail, a "matched" badge, amount, quantity and odometer. On the canvas it sits **under** C-03 (same x/y), so it's invisible in normal view. The "B" prefix and C-06's "(final)" label suggest this is an earlier iteration.

| Element | Arabic | English (gloss) |
|---|---|---|
| Header | تمت العملية / اليوم، 9:52 ص | Completed / Today, 9:52 AM |
| Headline | تمت عملية التعبئة بنجاح | Fueling completed successfully |
| Body | تم الدفع وتسجيل العملية في سجل عمليات المركبة لدى المالك. | Paid, and recorded in the vehicle's log for the owner. |
| Vehicle row | كامري 2023 / ر ب د 4271 / badge مطابق | Camry 2023 / plate / Matched |
| Row (green, bold) | المبلغ المدفوع — 104.20 ر.س | Amount paid |
| Row | الكمية — 44.72 لتر | Quantity |
| Row | عداد الكيلومترات — 48,215 كم | Odometer |
| Primary button | العودة للرئيسية | Back to home |

Buttons: home → driver home. Close and Back are both visible.
**Decision needed**: pick C-06 or B-11 as the success screen, or merge them. B-11 is the only one that tells the driver the owner's log was updated.

---

### 3.10 Owner / Home
**Node** `1:600` · 390 × 1028, scrolls

**What it shows**: the owner's Ciro Fuel dashboard.
- **App bar**: back to Ciro Connect, Ciro Fuel logo, profile avatar with a green gradient ring.
- **Fuel wallet card**: Al Rajhi, blue gradient, balance hidden.
- **Vehicles**: horizontal row of photo tiles.
- **Drivers**: row of photo tiles with a category chip.
- **Transactions**: the 3 most recent fueling records.

| Element | Arabic | English (gloss) |
|---|---|---|
| Wallet title | محفظة الوقود | Fuel wallet |
| Bank | مصرف الراجحي / alrajhi bank | Al Rajhi Bank |
| Balance (hidden) | ****** ر.س | SAR ****** |
| Top-up button | شحن الرصيد | Top up |
| Stat | مصروف هذا الشهر — **** ر.س | Spent this month |
| Stat | إجمالي اللترات — *** لتر | Total litres |
| Section | المركبات — عرض الكل | Vehicles — See all |
| Vehicle tiles | لاندكروزر 2024 (ر س ك 1234) · كامري 2023 (ر ب د 4271) · F-150 2024 (ن ط ع 8392) | Land Cruiser · Camry · F-150 |
| Add tile (clipped, see below) | إضافة مركبة | Add vehicle |
| Section | السائقون — عرض الكل | Drivers — See all |
| Driver tiles | أحمد (البيت) · فهد (الشركة) · سعد (بيت وشركة) · خالد (الشركة) | Ahmed (Home) · Fahd (Company) · Saad (Home & Company) · Khaled (Company) |
| Section | سجل العمليات — عرض الكل | Transaction log — See all |
| Txn row | كامري 2023 · 61.2 لتر · اليوم، 9:40 ص · 142.60 ر.س · ✓ تم التحقق | Camry · 61.2 L · Today 9:40 AM · SAR 142.60 · ✓ Verified |
| Txn row | F-150 2024 · 51.0 لتر · أمس، 6:15 م · 118.83 ر.س · ✓ تم التحقق | … Yesterday 6:15 PM |
| Txn row | لاندكروزر 2024 · 41.6 لتر · 14 نوفمبر · 96.93 ر.س · ✓ تم التحقق | … 14 November |

| Button / tap target | Leads to (inferred) |
|---|---|
| Back (chevron, top-left) — layer name "Back to Ciro Connect" | Ciro Connect (the main chat app) |
| Profile avatar | Owner profile (not drawn) |
| Eye-off toggle | Shows the balance. The revealed layout exists only as component variant `1:715`. |
| شحن الرصيد | Wallet top-up (not drawn) |
| عرض الكل × 3 | Vehicles list / Drivers list / Transaction log (none drawn) |
| Vehicle tile | Vehicle details (not drawn) |
| إضافة مركبة tile | Add vehicle (not drawn) |
| Driver tile | Driver details / assignment (not drawn) |
| Transaction row | Transaction details, presumably with the dashboard and pump photos as evidence (not drawn) |

**Inputs**: only the balance visibility toggle.
**States drawn**: populated, balance hidden.

**Layout notes**:
- The **Add Tile** sits at x = −120 inside a clipped, end-aligned row, so it's **out of view**. Either it should scroll in, or it was pushed out by mistake.
- The back button here is at **top-left with a left-pointing chevron**. In the driver flow, Back is at **top-right with a right-pointing chevron**.
- Driver tiles show a **category** (home/company) where other parts of the app show online status (Figma component note on `1:307`).

**Wallet card, revealed variant** (`1:715`, not placed in any frame):
- balance `1840.50 ر.س`, with an eye icon
- `مصروف هذا الشهر 660.00 ر.س`
- `لترات هذا الشهر 284.6 لتر` — note this label differs from the hidden variant's `إجمالي اللترات`
- the top-up button moves to a full-width white button under the stats

---

### 3.11 Supporting assets (not screens)

What the Figma file draws. §5.3 says what to use in the app for each.

| Figma asset | Where | Notes |
|---|---|---|
| Logo / Ciro Fuel lockup (`1:274`) | Owner/Home app bar | Figma note: "Replaces the Ciro Connect logo." |
| Ciro Sticker (mascot + QR) | C-02 frames | The physical sticker on the car dashboard |
| Car/Toyota Camry vector | C-01, B-11 | Illustration (C-01) vs photo (Owner tiles): two styles for the same car |
| Car & person photos | Owner/Home | AI renders labelled "AI Photos" — placeholders only |
| Dashboard / pump photos | C-02, C-04, C-05 | Mock camera feed |
| Al Rajhi logo, mada logo, EMV chip, contactless, "VISA" | Wallet card, C-06 card | Third-party marks. "VISA" is typed text, not the official mark. |
| Illustration/Status | C-03 (fuel), B-11 (check) | Concentric circles + icon |

### 3.12 Arabic vs English

**Only Arabic was drawn.** No English or LTR version of any frame exists. The only Latin text is proper nouns and brand marks: `Ciro`, `F-150 2024`, `alrajhi bank`, `VISA`, `1x`, plus the photographed pump labels. The English glosses in this file are translations for the reader, not design copy.

The app already supports `en` and `ar` through `easy_localization` (`assets/translations/en.json`, `ar.json`) and starts in `en`, so every string above needs keys in both files, and the RTL layouts need LTR mirroring rules.

---

## 4. Reusable components found

| Figma component | Node | Variants / props seen | Used in |
|---|---|---|---|
| Flow Header | `1:50` | `title`, `stepLabel`, `showProgress` | C-01, C-03, C-05, C-06, B-11 |
| Progress | `1:18` | 4 segments in C-01's definition; **3** segments in C-05 | C-05 (hidden elsewhere) |
| Camera Header | `1:173` | `title`, `stepLabel`; Flash can be hidden | C-02 ×3, C-04 |
| Camera Controls | `1:183` | — | C-02 Live, `1:583`, C-04 |
| Scan Chip | `1:201` | **Done / Loading / Pending** (no Failed) | C-02 Live, `1:583` |
| Detect Tag | `1:192` | **Done / Scanning** (no Failed) | C-02 ×3 |
| Detect Box | (rectangle) | dashed white = reading; solid green + fill = done | C-02 ×3 |
| Check Row | instance of `46:1154…` | only the ✓ success variant drawn | C-02 Verified, C-05 |
| Info Row | `1:104` | `label`, `value`; a highlighted variant (17 Bold green value) | C-03, C-06, B-11 |
| Step Row | instance | title, subtitle, icon box | C-01 |
| Section Header | `1:122` | `title`, `action` (optional) | C-01, Owner/Home |
| Button | instance | primary (filled) / secondary (outlined); optional icon | all non-camera screens |
| Status Pill | `1:522` | success | C-06 |
| Match / Analyzed Badge | frames | success | B-11, C-05 |
| Vehicle Tile / Photo | `1:301` | `name`, `plate`, photo fill | Owner/Home |
| Add Tile | instance (`4:6x`) | dashed border | Owner/Home (clipped) |
| Driver Tile / Photo | `1:307` | `name`, `category` | Owner/Home |
| Wallet Card · Al Rajhi | `1:714` | hidden `1:753` / revealed `1:715` | Owner/Home |
| Transaction Row | frames (not a component) | ✓ verified only | Owner/Home |
| Bottom Sheet (Result Sheet) | frame | radius 28, grabber | C-02 Verified |

---

## 5. Build mapping — project assets, fonts and palette

**Rule**: every Figma value below maps to something the app already has:
- colors → `AppColors` ([app_colors.dart](../../../lib/core/theme/app_colors.dart))
- text → `AppTypography` ([app_typography.dart](../../../lib/core/theme/app_typography.dart))
- spacing and radii → `AppConstants` ([app_constants.dart](../../../lib/core/theme/app_constants.dart))
- icons → Material `Icons`
- images → files already in `assets/`, or live and user data

No new color tokens, fonts, icon packages or image assets are added for Ciro Fuel.

**How the result will differ from the Figma file:**

| Figma | In the app |
|---|---|
| Teal green `#0E6B52` | Ciro lime green `AppColors.primary #4CA02A` |
| Cairo font | Montserrat (`AppTypography`). Montserrat has no Arabic letters, so Arabic text uses the phone's built-in Arabic font, the same as the rest of the app today. |
| Al Rajhi blue bank cards | The existing wallet gradient (`primary → walletGradientEnd`), as in `WalletBalanceCard` and `ParentBalanceCard` |
| Lucide-style line icons | Material outlined icons |
| Bank, mada and VISA marks; AI car and people photos; mascot sticker art | Dropped, or replaced by user data, Material icons or existing assets (§5.3) |

**Theme note**: `MaterialApp` uses `ThemeData.dark()` (`lib/main.dart`), while `AppColors` is a light palette. Fuel screens must set backgrounds, text and icon colors from `AppColors` explicitly, as the wallet screens do, instead of relying on `Theme.of(context)` defaults.

### 5.1 Colors → `AppColors`

| Figma value | Role | Use |
|---|---|---|
| `#0E6B52` | Brand green: primary buttons, active progress, success badge, "عرض الكل" links, green values, check circles and icons | `AppColors.primary`. Pressed: `AppColors.primaryDark`. |
| `#0E5A47` | Pay-tip text | `AppColors.primaryDark` |
| `#2EB875`, plus its 12 % fill | Camera detection done: box border, tag and chip checks | `AppColors.primary`; fill = `primary` at 12 % alpha |
| `#E2F3EC`, `#E5F5ED` | Icon boxes, match and analyzed badges, pay tip, status pill, driver category chip | `AppColors.primaryLight` |
| `#0C4A3C → #16654F → #2E8F76` | C-01 vehicle hero card | Gradient `AppColors.primaryDark → AppColors.primary`, so it stays distinct from the wallet card |
| `#003380 → #0056B7 → #2978D9` | Fuel wallet card (Owner/Home) | Gradient `AppColors.primary → AppColors.walletGradientEnd`, the same as `WalletBalanceCard` |
| `#0056B7` | C-06 paid card; top-up button label | Card: the same wallet gradient. Top-up: `AppColors.primary` label on an `AppColors.surface` button |
| `#3AA389 → #0E5443` | Owner avatar ring | Gradient `AppColors.primary → AppColors.secondary` (the logo's two bubble colors) |
| `#F3F6F9`, `#F9FBFC` | Screen and sheet background, add-tile fill | `AppColors.background` |
| `#FFFFFF` | Cards, header buttons, secondary buttons | `AppColors.surface` |
| `#F5F8FA → #E9EFF3` | Car thumbnail background | `AppColors.surfaceVariant` |
| `#18212B` | Main text | `AppColors.textPrimary` |
| `#7B8794`, `#5E6B78` | Subtitles, labels, plates, notes | `AppColors.textSecondary` |
| `#E5EAEF`, `#E3E9EE`, `#EEF2F5` | Card, tile and button borders; inactive progress segment; dividers inside cards | `AppColors.divider` |
| `#D1D9E0`, `#C9D6DE` | Sheet grabber, add-tile dashed border | `AppColors.border` |
| `#0B1411`, dark shades and pills `rgba(10–11,20,17–18, .22–.8)` | Camera screen background, top/bottom shades, hint pills, scanning tag, frozen-frame dim | `Colors.black` and `Colors.black` with alpha. `AppColors` has no dark tokens, and the existing camera screens (`WalletQrScannerScreen`, `ReelCaptureScreen`) use these. |
| `rgba(255,255,255,.14)` and white text/icons | Camera buttons; fuel chip on the hero card | `Colors.white` and `Colors.white` with alpha, as on the existing camera screens |
| Green- and blue-tinted shadows | Buttons, cards, bottom sheet | `AppConstants.elevationSm` / `elevationMd` / `elevationLg` with the default neutral shadow |

Palette colors the design doesn't use yet, needed for the missing states in §7:
- `AppColors.error`: scan failed, sticker mismatch, price mismatch, payment declined. `AllowanceErrorText` and `RequestStatusChip` already use it.
- `AppColors.warning`: waiting for owner approval, low wallet balance.
- `AppColors.success`: `RequestStatusChip` uses it for "approved". If Fuel's transaction status chips reuse that widget, "تم التحقق" will be the darker `success` green rather than `primary`. Pick one and use it everywhere.

### 5.2 Text → `AppTypography` (Montserrat)

Figma uses 17 sizes; they collapse onto the existing styles. Only color and weight are overridden; no new sizes.

| Figma (Cairo) | Role | Use |
|---|---|---|
| 32 Bold | Amount on the C-06 paid card | `headline1`, white |
| 22 Bold | Status headline ("اطلب تعبئة بنزين 95", "تمت عملية التعبئة بنجاح") | `headline2` |
| 22 Bold, white | Vehicle name on the C-01 hero card | `headline3`, white |
| 20 Bold | Sheet and block titles ("تم التحقق من البيانات", "تأكد من البيانات", "تم الدفع للمحطة") | `headline3` |
| 19 Bold | Section headers ("المركبات", "السائقون", "سجل العمليات", "خطوات العملية") | `headline3` |
| 17 Bold | Flow / Camera header title | `subtitle1` (white on camera screens) |
| 17 SemiBold | Button labels | `buttonText` (secondary button: color `primary`) |
| 17 Bold, green | Highlighted value (amount paid, authorization amount) | `subtitle1`, color `primary` |
| 16 Bold | Transaction amount (Owner/Home) | `body1`, weight w700 |
| 15 Bold / SemiBold, 14.5 SemiBold | Step titles, vehicle name in rows, check-row titles, info-row values | `body1`, weight w600 |
| 15 Regular | Card captions ("المركبة المخصصة لك", "محفظة الوقود") | `body1`, white at 85 % on the cards |
| 14, 13.5, 13 | Tile names, info-row labels, sheet subtitle, notes, wallet stat labels, driver names | `body2` |
| 13.5 SemiBold, green | "عرض الكل" links, status pill | `body2`, color `primary`, weight w600 |
| 12.5, 12 | Header step label, row subtitles, camera hints, chips, badges, detect tags | `caption` |
| 11.5, 11 | Driver category chip, plate under tiles, "تم التحقق" label, currency in rows | `caption` |
| 26 Black "VISA", 9.4 "alrajhi bank" | Bank-card marks | Not used (§5.3) |
| Logo lockup | Owner/Home app bar | `logoMark` + `logoTagline` (§5.3) |

**Arabic and letter spacing**: `buttonText` (0.8), `overline` (1.2) and `logoTagline` (5) add letter spacing. Letter spacing pulls joined Arabic letters apart, so:
- Arabic button labels need `buttonText` with letter spacing 0.
- `overline` isn't used for any Arabic text above.
- `logoTagline` is only for the Latin word "FUEL".

**Amounts**: format every SAR amount with the existing `Money` entity and `MoneyText` widget (`lib/features/family_allowance/…/money_text.dart`). They already handle halalas, `SAR` / `ر.س` and the locale. `MoneyText` reads its currency label from the `allowance.currency` key, so Fuel needs that label available under a shared key.

**Masked balance**: when hidden, show `****`, the same as `WalletBalanceCard` and `ParentBalanceCard`, rather than Figma's asterisk icons.

### 5.3 Images → `assets/`

| Figma | Use in the app |
|---|---|
| Ciro Fuel logo lockup | `assets/logo.png`, then "ciro" in `AppTypography.logoMark` and "FUEL" in `AppTypography.logoTagline`. This is the same composition as `AppLogoWidget` (`lib/core/theme/app_logo.dart`), which currently hard-codes "CONNECT" and needs a tagline option. `assets/bd563dcd….png` (the "ciro WALLET" lockup) is the precedent if a designer later exports a Fuel lockup image. |
| B-11 success illustration | `assets/right_check.png` via `WalletPaymentStatusIcon(isSuccess: true)`. C-06 keeps its own layout: the status pill uses `Icons.check_circle` on `primaryLight`, and the card uses the wallet gradient (§5.1). |
| Payment failed, scan failed (missing states, §7) | `assets/failed.png` via `WalletPaymentStatusIcon(isSuccess: false)` |
| C-03 status illustration (pump inside rings) | No image. `Icons.local_gas_station_outlined` in `primary`, on `primaryLight` circles. |
| Receipt / empty transaction log (missing, §7) | `assets/invoice.png` |
| Car illustration (C-01, B-11) and car photos (tiles, transaction rows) | The vehicle's photo from the backend; fallback `Icons.directions_car_outlined` on `surfaceVariant`. The Figma images are AI placeholders. |
| Driver and owner photos | The user's profile avatar, as elsewhere in the app; fallback `Icons.person_outline` |
| Ciro sticker (mascot + QR) | It's a physical sticker. Scan its QR with `mobile_scanner`, as `WalletQrScannerScreen` already does. Where the app needs to picture it (a tips sheet), use `assets/logo.png`. |
| Dashboard and pump photos | Live preview from the `camera` package, already used by `ReelCaptureScreen` |
| Guide-frame corners, detect boxes | Drawn as borders in `Colors.white` (reading) and `AppColors.primary` (done) |
| Al Rajhi logo, mada logo, VISA wordmark, EMV chip | **Dropped.** The project has none of these, and they're third-party marks. Show the holder name and "•••• 4417" only. If the contactless mark stays, use `Icons.contactless`. |

### 5.4 Spacing and radii → `AppConstants`

| Figma | Use |
|---|---|
| Screen side padding 18 | `defaultScreenPadding` (16) |
| Gaps 4 / 6–8 / 12–16 / 20–28 | `spacingXs` / `spacingSm` / `spacingMd` / `spacingLg` |
| Cards, tiles, wallet and vehicle cards (radius 18–24) | `radiusLg` (20) |
| Buttons, header buttons, icon boxes (radius 13–16) | `radiusMd` (12), i.e. `defaultRadius` |
| Bottom sheet top corners (28) | `sheetRadius` |
| Chips, pills, badges | `pillRadius` |
| Header buttons (48) and primary/secondary buttons (52) | Height `spacingXxl` (48) |
| Shadows | `elevationSm` (buttons), `elevationMd` (cards), `elevationLg` (bottom sheet) |

### 5.5 Icons → Material `Icons`

The app uses Material icons everywhere. Its only SVG icons are the four reels actions. Use outlined variants to stay close to the Figma line style.

| Figma icon | Where | Use |
|---|---|---|
| Chevron (Back) | Flow header, Owner app bar | `Icons.arrow_back` (Flutter mirrors it in RTL) |
| X (Close) | Flow and camera headers | `Icons.close` |
| Fuel pump | Fuel chip, step 2, "Next" button, price-per-litre row, C-03 | `Icons.local_gas_station_outlined` |
| Scan frame | Step 1, camera hints | `Icons.qr_code_scanner` |
| Map pin | C-01 note, location check | `Icons.location_on_outlined` |
| Credit card | Step 3, pay tip | `Icons.credit_card` |
| Camera | "صوّر شاشة المضخة" | `Icons.photo_camera_outlined` |
| Refresh | "إعادة التصوير" | `Icons.refresh` |
| Check | Confirm button, badges, check rows, status pill | `Icons.check` / `Icons.check_circle` |
| Loader | Scanning tag and chip | `CircularProgressIndicator` (small) |
| Flash | Camera header | `Icons.flash_on` / `Icons.flash_off`, as in `ReelCaptureScreen` |
| Info (Tips) | Camera controls | `Icons.info_outline` |
| Shutter | Camera controls | A 76 px white ring, the same size as `RecordButton` in reels (which is red, for video) |
| Car | Vehicle check row | `Icons.directions_car_outlined` |
| Road | Odometer check row | `Icons.add_road` |
| Gauge | Fuel-gauge check row | `Icons.speed` |
| Wallet | Amount check row | `Icons.account_balance_wallet_outlined` |
| Droplet | Litres check row | `Icons.water_drop_outlined` |
| Shield with check | Price-match check row | `Icons.verified_user_outlined` |
| Home | "العودة للرئيسية" | `Icons.home_outlined` |
| Plus | Top-up, add tile | `Icons.add` |
| Eye / eye-off | Balance toggle | `Icons.visibility` / `Icons.visibility_off`, as in `WalletBalanceCard` |

### 5.6 Existing widgets that already cover parts of Fuel

| Fuel need | Existing widget or screen |
|---|---|
| Fuel wallet card with hide/show balance | `WalletBalanceCard` (payment), `ParentBalanceCard` (family allowance) |
| Transaction rows | `WalletTransactionTile` |
| Payment-failed screen (missing, §7) and the B-11 success image | `WalletPaymentStatusScreen` + `WalletPaymentStatusIcon`. C-06 keeps its own receipt layout. |
| Ciro sticker QR scan | `WalletQrScannerScreen` (`mobile_scanner`) |
| Camera capture with flash (odometer, pump) | `ReelCaptureScreen` (`camera`) |
| Wallet top-up (missing screen) | `WalletAddAmountScreen`, `AmountNumpadInput` |
| SAR amounts | `Money`, `MoneyText` |
| Transaction status chip (verified / pending / rejected) | `RequestStatusChip` pattern |
| Inline error text | `AllowanceErrorText` |

---

## 6. Design inconsistencies to resolve

1. **Step numbering doesn't add up.**
   - C-01 says "4 steps", but its Steps card lists 3.
   - Both C-02 Live and C-02 Verified say step 1 of 4.
   - C-03 and C-04 both say step 2 of 4.
   - `1:583` says step 3 of 4.
   - C-05 says step 4 of 4, but its progress bar has **3** segments with 2 filled.
2. **Duplicate frame name**: `1:437` and `1:583` are both called "Driver / Fuel C – 02 Scan · Verified". `1:583` is actually an odometer-only live scan, and its single chip says Done while its tag still says "reading".
3. **Overlapping frames**: `B-11 Done` (`1:364`) is hidden under `C-03` (`1:466`). There are two competing success screens (B-11 vs C-06).
4. **Close and Back positions**:
   - Flow Header puts Close on the left and Back on the right.
   - Camera Header puts Close on the right.
   - Owner/Home puts Back on the top-left with a left-pointing chevron.

   *Partly resolved by §5.5: Back is `Icons.arrow_back` in the app bar's leading slot, which Flutter places and mirrors by text direction. Where Close goes is still open.*
5. **Wallet card variants**: both are named `Property 1=Default`; the litres label differs (`إجمالي اللترات` vs `لترات هذا الشهر`); the top-up button moves.
6. **Add Tile** is clipped out of the visible vehicles row on Owner/Home.
7. **Payment wording**: the C-06 card shows both mada and VISA (both marks are dropped in the app, §5.3). The rows "source: owner's card" vs "debited from: your card" still need product sign-off.
8. **Two near-identical light greens**: `#E2F3EC` vs `#E5F5ED`. *Resolved by §5.1: both become `AppColors.primaryLight`.*
9. **C-03 footer** isn't pinned to the bottom like the other screens.
10. **Mock data mismatch**: the owner's log shows a Camry transaction today at 9:40 AM for 61.2 L / SAR 142.60, while the driver flow for the same Camry today (9:41–9:52) shows 44.72 L / SAR 104.20.

---

## 7. Screens that look missing

### Driver flow — error and edge states (none are drawn)

| # | Missing screen / state | Why it's needed |
|---|---|---|
| 1 | **Driver home / dashboard** (the screen C-01 starts from and "العودة للرئيسية" returns to) | `Driver` and `fuel dash-driver` sections are empty |
| 2 | No vehicle assigned / choose between several vehicles | C-01 assumes exactly one assigned car |
| 3 | Camera permission denied / camera unavailable | All capture steps depend on it |
| 4 | Location permission denied / **not at a fuel station** | C-01 note + location check imply a geofence; no blocking screen is drawn |
| 5 | Scan failed: odometer unreadable, gauge unreadable, timeout | Scan Chip has no **Failed** variant; Detect Tag has no error variant |
| 6 | **Ciro sticker not found / QR doesn't match this vehicle** | The core anti-fraud check; only the success path is drawn |
| 7 | Verified sheet with a failed check (vehicle mismatch, odometer lower than last reading, wrong location) | Check Row only has a ✓ variant |
| 8 | Tips sheet (Tips "i" button) | The button exists, its target doesn't |
| 9 | Flash on, other zoom levels | Only the default toggle states are drawn |
| 10 | Cancel confirmation ("Cancel this fueling?") on Close (X) | Every screen has X; mid-flow exit has no guard |
| 11 | Pump photo **analyzing / processing** state | C-05 already shows "تم تحليل الصورة" |
| 12 | Pump photo unreadable / blurry | Only the retake button hints at this |
| 13 | **Price doesn't match the station** / amount far above the estimate / amount > wallet balance | C-05 has a price-match check but no failure state |
| 14 | **Payment processing** | Nothing between "تأكيد البيانات" and "Paid" |
| 15 | **Payment declined / insufficient owner balance / network error** | Only success is drawn |
| 16 | Owner approval pending (if amounts over a limit need approval) | The copy implies auto-pay; the policy isn't shown |
| 17 | Driver fueling history / past receipts | No driver-side log at all |

### Owner side

| # | Missing screen / state | Why it's needed |
|---|---|---|
| 18 | `fuel dash-owner` section | Empty; only Owner/Home exists |
| 19 | Wallet balance shown, as a full screen | Only exists as component variant `1:715` |
| 20 | **Top-up** flow (شحن الرصيد) — amount, card, confirmation, success/failure | Primary CTA on the wallet card |
| 21 | Vehicles list (عرض الكل) | Linked from the section header |
| 22 | **Add vehicle** (plate, model, fuel type, **link/pair Ciro sticker**) | The Add Tile exists; the sticker pairing step is essential for C-02's match |
| 23 | Vehicle details (assigned driver, fuel type, odometer history, transactions) | Vehicle tiles are tappable |
| 24 | Drivers list / **Add or invite driver** / driver details / assign a vehicle / set the category (البيت / الشركة) | No add-driver entry point is drawn at all |
| 25 | Transaction log (عرض الكل) with filters | Linked from the section header |
| 26 | **Transaction details** showing the evidence (dashboard photo, odometer, pump photo, location, price match) | Owners need to audit the "تم التحقق" status |
| 27 | Transaction statuses other than "تم التحقق" (pending, rejected, flagged) | Only verified rows are drawn |
| 28 | Owner notifications ("Ahmed fueled the Camry — SAR 104.20") | Not drawn |
| 29 | Spending limits / rules per driver or vehicle | Implied by auto-pay; not drawn |
| 30 | Owner profile (avatar tap) | Not drawn |
| 31 | Owner/Home **empty state** (no vehicles / drivers / transactions), **loading** skeleton, **error** state | Only the populated state is drawn |
| 32 | First-run onboarding for Ciro Fuel (choose role owner/driver, link bank card) | No entry from Ciro Connect is drawn |

### Cross-cutting

| # | Missing | Note |
|---|---|---|
| 33 | **NFC** | Nothing NFC-related exists in the file. The vehicle tag is a **QR sticker**, and the contactless mark on the card is decorative. If NFC tags are planned, pairing and tap-to-verify screens are needed. |
| 34 | **Station** selection / map / station details | Stations only appear as text in the location check row |
| 35 | English / LTR versions of every screen | The app ships `en` and `ar` and starts in `en` |
| 36 | Dark mode | Not drawn (the camera screens are dark by nature) |
| 37 | `Solutions` section | Empty; purpose unknown |

---

## 8. Real UI (2026-12-07)

**Source**: `screenshots/real_ui/` — `owner_home.png`, `step1-verifi.png` (start), `step2-verifi.png` (dashboard scan), `reaming-verifi-steps.png` (review data, fueling, pump scan, odometer scan, pump review, receipt). They show the same screens and numbers as the Figma frames in §3, restyled. Rule: **take the look, keep the behavior** of the spec.

### 8.1 Tokens

Fuel screens use `FuelColors` and the Cairo font (`presentation/widgets/fuel_style.dart`). The rest of the app keeps `AppColors` and Montserrat.

| Token | Value | Use |
|---|---|---|
| `primary` | `#0E6B52` | Buttons, links, icons, check circles, active progress |
| `primaryDark` | `#0E5A47` | Pressed, tip text, hero gradient |
| `primaryLight` | `#E2F3EC` | Icon boxes, chips, tips, status pill |
| `detect` | `#2EB875` | Camera: a field that has locked |
| `background` | `#F3F6F9` | Page background |
| `surface` | `#FFFFFF` | Cards, header buttons |
| `textPrimary` / `textSecondary` | `#18212B` / `#7B8794` | Text |
| `divider` / `border` | `#E9EEF2` / `#E1E7EC` | Lines inside cards / card and button borders |
| Hero gradient | `#0C4A3C → #16654F → #3A9F86` | Car card on the start screen |
| Wallet gradient | `#4FB66A → #137068 → #0D5466 → #0B4A5A → #47B36A` | Wallet card on the owner home and the receipt |
| Camera chrome | white 14 % buttons, `#0A1411` at 60 % pills | Camera header, hint pill, field chips |

**Font**: Cairo 400–800, bundled in `assets/fonts/cairo/` (SIL OFL 1.1, `OFL.txt` alongside), never fetched at runtime. Letter spacing stays 0 in Arabic.

### 8.2 What is built where the real UI and the spec differ

| # | Real UI | Built |
|---|---|---|
| R-1 | The start screen shows "your assigned car" before anything identifies it, and goes straight to the camera. | The start screen keeps the steps card and the tag tap / QR scan (FR-010, FR-015). The car hero card shows once the session opens (FR-012). |
| R-2 | "4 steps" with 3 listed; step labels 1, 1, 2, 2, 3, 4. | Four numbered steps: 1 dashboard before, 2 fueling and pump display, 3 dashboard after and tank level, 4 payment. The tag tap starts the session and is not numbered. Replaces the numbering of spec D-8. |
| R-3 | Step 1 reads the fuel gauge; the review sheet says "under a quarter tank, needs about 50 L". | The camera reads no gauge (FR-030). The review sheet lists the car, odometer, range and station, and the driver **picks** the gauge position there, with its liters (FR-045, spec A-1). No "needs about N L" line. |
| R-4 | The fueling screen shows an expected quantity and an approximate amount. | It shows the fuel to ask for, its published price and when it was updated (FR-037). |
| R-5 | Manual shutter; "press the shutter when the numbers are clear". | Reading locks by itself (FR-022). The shutter place holds a ring that shows reading is automatic; it cannot be pressed. |
| R-6 | The odometer-only scan ("step 3 of 4") has no tank level. | Kept: the level was picked at step 1 and is sent with this step (spec A-1). Only when the phone no longer has it does this review sheet ask where the gauge was **before** fueling (FR-045). |
| R-7 | The pump review comes after the odometer scan. | It comes right after the pump scan, before the dashboard-after step (FR-042, FR-047). Its check rows turn to warnings for FR-042. |
| R-8 | "Price matches the station". | "Matches the published price" (one national price). |
| R-9 | Receipt with an Al Rajhi / mada / VISA bank card and "debited from your card". | The wallet card with the Ciro logo, the amount and the live payment status pill (FR-050, FR-051). No bank or card marks, no card numbers. |
| R-10 | Owner home card "fuel wallet" with Al Rajhi branding; monthly figures hidden with the balance. | "Ciro wallet" with the Ciro logo (one shared wallet). The eye hides the balance only; this month's spending and liters stay visible (FR-083). |
| R-11 | Driver chips: home / company / both. | The ownership categories of the cars the driver drives: private, family, business (FR-066, D-6). |
| R-12 | Transaction rows: "✓ verified". | The payment status (FR-051). |
| R-13 | Back chevron on step screens. | Back on the home and the start screen only. Session screens have Close, which asks first (FR-057). |
| R-14 | Model year on car names (Camry 2023). | Brand and model only; the car has no year field. |
| R-15 | Zoom "1x" button. | Not added (not in the spec). |
| R-16 | Back on the owner home sits at the end side. | Back sits at the start side, as on every other Fuel screen. |
| R-17 | Only the owner home is drawn; the driver home is not (§7 #1). | *(2026-12-13)* Fuel home has an **owner side** and a **driver side** (spec FR-002, FR-075). Owned cars and driven cars are never on the same side. A user who is both gets an **Owner / Driver** switch (مالك / سائق) under the top bar; it is remembered on the phone. Placement below. |

#### 8.3 Fuel home sides (R-17)

| Piece | Owner side | Driver side |
|---|---|---|
| Top bar (Back, `FuelLogo`) and the Owner / Driver switch (only when both apply) | ✅ | ✅ |
| Waiting owner requests, unpaid banner (FR-033, FR-055) | ✅ | — |
| `FuelWalletCard` with **Top up**, this month's spending and liters (FR-060, FR-083) | ✅ | — |
| "Vehicles / المركبات" with **Add car** (owned cars) | ✅ | — |
| "Drivers / السائقون" row (R-11) | ✅ | — |
| "Recent fuelings / سجل العمليات" (R-12) | ✅ | — |
| Resume banner (FR-056) and **Start fueling** (FR-002) | ✅ | ✅ |
| "My cars / سياراتي" (driven cars, FR-075): one car → `VehicleHeroCard` with the owner's name, like `step1-verifi.png`; several → side-scrolling `CarCard`s | — | ✅ |
| Invitations entry (FR-072) | — | ✅ |
| Prices and stations links | ✅ | ✅ |

Switch style: a pill-shaped two-option control on a white card with the `#E5EAEF` border; the picked option is filled with the primary green and white text, the other is secondary text. It sits between the top bar and the first card, full width, 44 px high.

Screens the real UI does not draw (rejection, payment failed, expired, can't read, car form and detail, invitations, history, detail, prices, stations, top-up, and the loading, empty, offline and error states) use the same tokens and shared widgets.

## 9. Prototype UI (2026-12-17)

**Source**: the design team's prototype at `/Users/zeyadmostafa/Downloads/Project/app/lib/` (37 files, 8 screens, Arabic, sample data). Requirements: [spec.md, Prototype UI](../spec.md#prototype-ui-2026-12-17) (PU-001 to PU-101). Decisions: research R33–R46. Rule: **take the look, the wording and the screen order; keep the behavior**. Where this section and §8 differ, this section wins (it replaces R-4, R-9, R-10 and R-15).

### 9.1 Tokens

`FuelColors` keeps its names; the values change (R34).

| Token | §8.1 value | Prototype value | Use |
|---|---|---|---|
| `primary` | `#0E6B52` | `#116A51` | Buttons, links, icons, active states |
| `primaryDark` | `#0E5A47` | `#0A4E3C` | Pressed, vehicle card gradient end |
| `primaryLight` | `#E2F3EC` | `#E3F1EC` | Status pill, icon boxes, chips |
| `detect` | `#2EB875` | `#22C55E` | Locked camera chip, detection labels |
| `background` | `#F3F6F9` | `#F6F8F8` | Page background, bottom bars |
| `surface` | `#FFFFFF` | `#FFFFFF` | Cards, header buttons |
| `textPrimary` | `#18212B` | `#1E293B` | Titles, values |
| `textSecondary` | `#7B8794` | `#9E9E9E` | Subtitles, labels |
| `divider` | `#E9EEF2` | `#F5F5F5` | Lines inside cards |
| `border` | `#E1E7EC` | `#EEEEEE` | Card and outlined button borders |
| Vehicle card gradient (`hero`) | `#0C4A3C → #16654F → #3A9F86` | `#1E8465 → #116A51 → #0A4E3C`, shadow `#116A51` 28 % | Start screen vehicle card |
| Wallet gradient (`wallet`) | 5-stop green to teal | `#0A4A4B → #0B3C47 → #072B36` + painted glows `#28B463` 55 %, `#229954` 45 %, slashes white 4 % | Home wallet card |
| Camera pill | `#0A1411` 60 % | black 45 %, border white 12 % | Instruction pills |
| Camera button | white 14 % | white 18 %, border white 22 %, frosted (R36) | Close, flash, tips, zoom |
| Camera chip | — | black 55 %, border white 15 %; locked: `detect` | Status chips |
| Receipt bank card | — | `#004CB7`, shadow 28 % | Receipt only (PU-081) |
| Error, warning, info | §8.1 | unchanged (the prototype draws no error states) | |

| Size | Value |
|---|---|
| Radius: card / vehicle card / wallet and sheet / primary button / review buttons / header button / pill | 22 / 26 / 28 / 18 / 16 / 14 / 50 |
| Height: primary button / review primary / review secondary / header button / camera round button | 56 / 54 / 52 / 44 / 46 |
| Page padding | 18 horizontal, 14 vertical; bottom bar 18, 8, 18, 18 |
| Type (Cairo) | page title 18 w700 (receipt 18 w800) · step subtitle 12.5 w500 `textSecondary` · "Ask for" title 22 w800 · section title 18 w700 · body 13.5 w500, line height 1.6 · primary button 16.5–17 w700 · row label 13 w500 · row value 14 w700 · chip 12 w600 |

### 9.2 Screens → files

| # | Prototype | Fuel files | Change |
|---|---|---|---|
| P1 | Home top bar + wallet card | `fuel_home_page.dart` (`_TopBar`), `fuel_wallet_card.dart`, `fuel_logo.dart` | Logo image, avatar ring, painted wallet card, masking of all three figures (PU-090–PU-093) |
| P2 | New fueling | `fuel_start_page.dart`, `vehicle_hero_card.dart` | Vehicle card before the tag (PU-013), four-step card, station reminder, **Start** opens the tag prompt |
| P3, P6, P7 | Cameras | `capture_screen.dart`, `camera_header.dart`, `scan_field_chips.dart`, `guide_box_overlay.dart`, `read_tips_sheet.dart` | Prototype chrome around the automatic ring, zoom, Ciro code chip, tips sheet (PU-020–PU-024) |
| P4 | Step 1 review | `locked_values_panel.dart` (before), `gauge_picker.dart`, `check_row.dart`, new `value_marks_overlay.dart` | Photo on top with labels, sheet with rows and the gauge pick (PU-030–PU-032) |
| P5 | Fueling | `fuel_to_ask_view.dart`, `fuel_to_ask_cubit.dart` | Badge, summary card with the estimate, auto-pay banner (PU-040, PU-041) |
| — | Pump review (not drawn) | `locked_values_panel.dart` (pump) | Prototype review look, warnings, **Next** sends (PU-052) |
| P8 | Step 4 review | new `step_four_review.dart`, used by `dashboard_capture_view.dart` in after mode | Tabs, carousel, data cards, Confirm and Retake (PU-050, PU-051, PU-053) |
| P9 | Transaction completed | `fuel_result_view.dart`, new `receipt_bank_card.dart`, `payment_status_chip.dart` | Static bank card, pill, rows (PU-080–PU-083) |
| All | — | `fuel_style.dart`, `fuel_page_text.dart`, `flow_header.dart` | Tokens, theme, header (PU-001, PU-006, PU-007) |

### 9.3 Assets (R35)

`assets/icons/fuel/`: `qr`, `green_fuel`, `fuel`, `pin`, `green_pin`, `road`, `drop`, `shield`, `wallet`, `plus`, `exchange`, `home`, `info`, `close`, `flash_on`, `flash_off`, `credit`, `car`, `indicator`, `wifi`, `car_side` (from the prototype's sedan SVG), and, for the receipt card only, `bank_icon`, `blue_bank_icon`, `mada` (all `.svg`); `fuel_nozzle.png`; `ciro_fuel_logo.png`. Not used: `car.png` and `Toyota Camry.png` (a real car model), `driver.png` (a real person).

### 9.4 Copy

Arabic is the prototype's text unless marked *new*; English is written to match. `{n}` is a step number, `{x}` a value.

| Screen | Arabic | English |
|---|---|---|
| Header pattern | الخطوة {n} من 4 | Step {n} of 4 |
| Start | عملية تعبئة جديدة · 4 خطوات • أقل من 3 دقائق | New fueling · 4 steps · under 3 minutes |
| Start | المركبة المخصصة لك | Your assigned car |
| Start | *new* المس ملصق السيارة للتعرّف عليها | Tap the car tag to identify the car |
| Start | خطوات العملية | Process steps |
| Start, step 1 | صوّر العداد وكود Ciro — لقطة واحدة للعداد والملصق المثبّت بجانبه | Photograph the odometer and Ciro code — one shot of the odometer and the sticker beside it |
| Start, step 2 | التعبئة وتصوير المضخة — صوّر شاشة المضخة بعد انتهاء التعبئة | Fuel and photograph the pump — photograph the pump display when fueling ends |
| Start, step 3 | *new* صوّر العداد بعد التعبئة — صوّر العداد مرة أخرى بعد انتهاء التعبئة | Photograph the odometer after fueling — photograph the odometer again when fueling ends |
| Start, step 4 | الدفع تلقائياً — *new* يُدفع المبلغ للمحطة تلقائياً | Payment, automatically — the station is paid automatically |
| Start | تأكد أنك داخل محطة الوقود قبل البدء · ابدأ العملية | Make sure you're inside the fuel station before you start · Start |
| Camera 1 | صوّر العداد وكود Ciro · وجّه الكاميرا نحو العداد وملصق Ciro معاً | Photograph the odometer and Ciro code · Point the camera at the odometer and the Ciro code together |
| Chips | كود Ciro · العداد · *new* المدى · المبلغ · اللترات · سعر اللتر | Ciro code · Odometer · Range · Amount · Liters · Price per liter |
| Cameras | *new* ثبّت الهاتف، القراءة تلقائية | Hold steady, reading automatically |
| Tips | تعليمات تصوير العداد وكود Ciro, تعليمات تصوير شاشة المضخة, تعليمات تصوير العداد بعد التعبئة, three tips each as drawn · فهمت | How to photograph the odometer and Ciro code / the pump display / the odometer after fueling · Got it |
| Review 1 | مراجعة البيانات · تم التحقق من البيانات · صورة حيّة من الكاميرا • {x} | Review data · Data verified · Live camera photo · {x} |
| Review 1 rows | المركبة · عداد الكيلومترات · *new* المدى · مؤشر الوقود · الموقع · مطابقة · *new* تمت قراءة كود Ciro | Vehicle · Odometer · Range · Fuel gauge · Location · Matches · Ciro code read |
| Review 1 | التالي: ابدأ التعبئة · إعادة التصوير | Next: start fueling · Retake |
| Fueling | التعبئة · اطلب تعبئة {x} · بعد انتهاء التعبئة، صوّر شاشة المضخة بحيث يظهر المبلغ وعدد اللترات بوضوح. | Fueling · Ask for {x} · When fueling ends, photograph the pump display so the amount and liters are clear. |
| Fueling card | الكمية المتوقعة · حوالي {x} لتر · سعر اللتر · المبلغ التقريبي · حوالي {x} ر.س | Expected quantity · about {x} L · Price per liter · Approximate amount · about {x} SAR |
| Fueling | الدفع يتم تلقائياً بعد تصوير المضخة. · صوّر شاشة المضخة | Payment is made automatically after you photograph the pump. · Photograph the pump display |
| Camera 2 | تصوير شاشة المضخة · اجعل شاشة المضخة كاملة داخل الإطار | Photograph the pump display · Keep the whole pump display inside the frame |
| Pump review | *new* مراجعة المضخة · تم تحليل الصورة · *new* مطابق للسعر المعتمد · *new* التالي: صوّر العداد | Pump review · Image analyzed · Matches the published price · Next: photograph the odometer |
| Camera 3 | صوّر العداد · وجّه الكاميرا نحو العداد | Photograph the odometer · Point the camera at the odometer |
| Step 4 | مراجعة الصورة · العداد قبل التعبئة · شاشة المضخة · العداد بعد التعبئة | Review photos · Odometer before · Pump display · Odometer after |
| Step 4 | تأكد من البيانات · إذا كانت هناك بيانات غير صحيحة، أعد التصوير. · تأكيد البيانات | Check the data · If any data is wrong, retake the photo. · Confirm data |
| Step 4 rows | مؤشر الوقود قبل · ملصق Ciro · تم التحقق بنجاح · *new* اللترات المضافة · حالة التوثيق · *new* جميع الصور موثّقة | Fuel gauge before · Ciro code · Verified · Liters added · Documentation · All photos documented |
| Receipt | تمت العملية · اليوم، {x} · تم الدفع تلقائياً · تم الدفع للمحطة · العودة للرئيسية | Transaction completed · Today, {x} · Paid automatically · Paid to the station · Back to home |
| Receipt rows | عدد اللترات · سعر اللتر · مصدر المبلغ: بطاقة المالك · قيمة التفويض · المبلغ المدفوع | Liters · Price per liter · Source: Owner's card · Authorization amount · Amount paid |
| Home | *new* محفظة Ciro · شحن الرصيد · مصروف هذا الشهر · لترات هذا الشهر | Ciro wallet · Top up · This month's spending · This month's liters |

Not used, because they break a requirement: "أقل من ربع خزان • تحتاج حوالي 50 لتر" (PU-031), "اضغط زر التصوير عندما تظهر الأرقام بوضوح" (PU-022), "يحوّل المالك المبلغ لبطاقتك" (the driver's card isn't paid), "مؤشر الوقود بعد: ممتلئ (F)" (PU-051), "تم الخصم من: بطاقتك •••• 4417" (PU-081), "محفظة الوقود" (R-10), "جميع الصور متطابقة" (nothing compares the photos with each other).
