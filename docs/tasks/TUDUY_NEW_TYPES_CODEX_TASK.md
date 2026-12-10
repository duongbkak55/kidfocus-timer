# Codex task: Luyện tư duy — dạng bài mới (tuổi & lịch, chẵn lẻ, phân số bằng hình)

Written by Claude 27/10/2026. Priority 4 — do this AFTER WEB_FUNNEL (docs/tasks/WEB_FUNNEL_CODEX_TASK.md) and
TUDUY_GAMIFY (docs/tasks/TUDUY_GAMIFY_CODEX_TASK.md) are reported green.
Branch: `feat/tuduy-new-types`, created from `feat/tuduy-gamify` (so new types join the unlock order). If GAMIFY is not
done yet, branch from local `main` and leave a TODO where the unlock list is. Do not push, merge or deploy.
Report: docs/tasks/TUDUY_NEW_TYPES_CODEX_REPORT.md.

## 0. Hard rules (unchanged from phase 2 / 2B, plus new ones)
- All existing tests stay untouched and green. New tests: shared/learning/tests/tuduy-newtypes.test.js.
- Every item's answer comes from a solver; the test file has its OWN independent checker (do not import the generator's
  solver). TUDUY_N=10000 per type × level × band: exactly one correct answer, every visible number in range, explanation
  ends with the solver's answer, hint never reveals the answer.
- Bands today: `4-5` (max 10, level-1 UI), `5-6` (max 10), `l1` (max 20, no carry/borrow across ten via
  TuDuyArithmetic.step). Keep those rules exactly for any item shown in those bands.
- No exam wording ("Đề thi", "điểm"), no timers, no ranking. Short prompts (≤ 2 lines at 360 px), always with a picture.
- Engine stays DOM-free in a new file `shared/learning/www/tuduy/tuduy-newtypes-core.js` with the same API shape as
  phase 2B: `generate(type, level, rng, max)`; export `NEW_TYPES` and TYPE_INFO entries. Android loads the same file
  (check the app's asset list / WebView loader, not only web index.html; add to service-worker precache list).

## 1. Phase A — fits current bands (build first)

### 1.1 `calendar` — Thứ trong tuần (emoji 📅, shelf "Số & phép tính" → new shelf, see §3)
Week strip of 7 cards: Thứ Hai, Thứ Ba, Thứ Tư, Thứ Năm, Thứ Sáu, Thứ Bảy, Chủ nhật (exact Vietnamese spelling, Chủ nhật
lowercase "n"). Input: `choice` with the 7 day names (or 3–4 of them for 5–6).
- L2 (5–6, l1): "Hôm nay là Thứ Ba. Ngày mai là thứ mấy?" / "Hôm qua là thứ mấy?" / "2 ngày nữa là thứ mấy?" (offset −2..+3,
  must wrap Chủ nhật → Thứ Hai sometimes).
- L3 (l1 only): small month grid (one real month, starting weekday random): "Ngày 5 là Thứ Hai. Ngày 12 là thứ mấy?"
  (+7 / −7 / +14 only) or "Thứ Tư đầu tiên là ngày 3. Thứ Tư tiếp theo là ngày mấy?" (numpad, answer ≤ 31 — calendar dates
  are labels, NOT arithmetic, so the ≤ 20 limit does not apply to the date shown, but the step must be exactly +7/−7).
- Explanation: highlight the walk card by card ("Thứ Ba → Thứ Tư → Thứ Năm"); for L3 "Cùng thứ thì cách nhau 7 ngày".
- Hint: "Đếm từng ngày trên dải lịch nhé." / "Cùng một thứ cách nhau mấy ngày?"
- Independent test: build the month with JS `Date` (real year/month), read weekday with getDay(), compare.

### 1.2 `parity` — Chẵn và lẻ (emoji ⚫⚪)
Definition shown visually: objects paired two-by-two; if one is left alone → lẻ.
- L2 (5–6): picture of n objects (2..10) arranged in pairs → choice "Chẵn" / "Lẻ". Explanation shows the pairs + the
  leftover. Also "Bạn nào cầm số chẵn?" — 4 kids with numbers, exactly one even (or exactly one odd).
- L3 (l1, max 20): (a) missing number in an even/odd step-2 sequence ("2, 4, ?, 8" / "11, 13, ?, 17"), every term ≤ 20;
  (b) "Chọn tất cả số lẻ" multi-select among 5 numbers (reuse `condition`'s multi-select mode if present; else choice of
  the one odd-out). No rule-memorising questions like "lẻ + lẻ = ?" in Phase A.
- Hint: "Xếp thành từng cặp, có thừa ra một cái không?"
- Independent test: `n % 2`; for the sequence, recompute from first term and step 2; exactly one option satisfies.

### 1.3 `ageCalc` — Bài toán tuổi (emoji 🎂), l1 only in Phase A
Pictures: kids with a birthday cake showing candles = age. Ages of children 1..12 only (no adults in Phase A, because
adult ages exceed 20).
- L2: "Năm nay An 7 tuổi. Em kém An 3 tuổi. Em mấy tuổi?" / "An hơn em 2 tuổi" / "Sang năm An mấy tuổi?" /
  "2 năm trước An mấy tuổi?" — one step.
- L3: two steps, using the key idea "hiệu số tuổi không đổi": "Năm nay An 8 tuổi, em 5 tuổi. 3 năm nữa An hơn em mấy
  tuổi?" (answer 3 — trap option = 6) or "Năm nay An 6 tuổi, em 3 tuổi. Khi An 9 tuổi thì em mấy tuổi?".
- Every step legal under TuDuyArithmetic.step(…, 20). Choice of 3 numbers including the classic trap.
- Explanation always says "Mỗi năm ai cũng thêm 1 tuổi, nên hai bạn vẫn hơn kém nhau … tuổi."
- Independent test: simulate years from a facts object {ageA, ageB, shift} year by year; check answer and that the trap
  option differs from the answer.

## 2. Phase B — new band `l2` (Lớp 2–3). BUILD BEHIND A FLAG, DO NOT SHOW BY DEFAULT
Duong has not yet decided whether the web gets a 4th band button. Implement band `l2` in the engine + tests, but the UI
shows it only when `?band=l2` is in the URL or flag `TUDUY_L2 = true` (default false). Do not add the button to
index.html headers yet. `l2`: max 100, carry/borrow allowed (add a `max === 100` branch to TuDuyArithmetic.step; keep
10/20 behaviour byte-identical — existing tests must prove it).

### 2.1 `ageCalc` L2/L3 at band l2
Adults allowed (mẹ/bố 25..45, ông bà 55..75 not needed). "Mẹ hơn An 28 tuổi. An 7 tuổi. Mẹ mấy tuổi?", "Khi An bằng tuổi
chị bây giờ (10 tuổi) thì chị mấy tuổi?" Same independent simulation test.

### 2.2 `calendar` at band l2
Month grid reasoning up to +21 / −14; "Tháng này có 30 ngày, ngày 30 là thứ mấy?"; which month has 31 days is OUT (memory).

### 2.3 `parity` at band l2
Rules: chẵn + chẵn, lẻ + lẻ, chẵn + lẻ → result parity (choice Chẵn/Lẻ), with 2-digit numbers ≤ 100; "Có 15 bạn xếp
thành từng đôi, có bạn nào đứng một mình không?".

### 2.4 `fraction` — Phân số bằng hình (emoji 🍕), l2 only
Unit and simple fractions as PICTURES only, no computation: 1/2, 1/3, 1/4, 2/4, 3/4, 2/3.
- L2: "Hình nào được tô 1/4?" — 3–4 shapes (circle sectors, rectangle strips, square grids). Exactly one is right; one
  distractor MUST be the classic trap "4 phần không bằng nhau, tô 1 phần".
- L3: "Hình nào tô bằng một nửa?" with 2/4 or 3/6 shown as the correct option (equivalence by area), or "Phần tô màu là
  mấy phần mấy?" choice among 4 fraction labels.
- Render fractions as stacked numerator/denominator (CSS/SVG), not "1/4" plain text, in the options; screen-reader label
  "một phần tư".
- Independent test: compute shaded area / total area from the SVG geometry data (polygon areas, sector angles) — not from
  the generator's label — AND verify the parts are equal for every option labelled as equal; exactly one option matches.
- M11 note: this is the first item kind that uses "equal parts" (multiplicative idea). It is allowed ONLY in band l2;
  tests must assert `fraction` never appears for 4-5 / 5-6 / l1.

## 3. UI
- New shelf "Đời sống & quy luật số" holding `calendar`, `parity`, `ageCalc`, `fraction` (only types valid for the band
  appear; `fraction` never appears unless l2). Keep the shelf order: Số & phép tính / Quy luật / Hình & vị trí / Câu đố ô
  số / Đời sống & quy luật số.
- Mix mode: new types at most 1 per 5-question session until the child has played the type once (avoid surprise).
- 4-5 band: nothing new in this task (Phase A types are too abstract for level-1 UI) — confirm in the report.
- GAMIFY: append the new types at the END of the unlock order (shown as locked cards with the usual "+3⭐" text).
  Existing children's unlocked set must not change. Badges unchanged.
- Layout tests at 360 and 412 px: week strip (7 cards must fit in 1 row at 412, may wrap to 4+3 at 360), month grid,
  fraction option grid (2×2).
- Analytics: no new event names; existing `tuduy_start`/`tuduy_done` already carry the type — check that the type id
  is passed for the new types.

## 4. Deliverables
- tuduy-newtypes-core.js, UI wiring, Android asset loading, service-worker precache bump.
- tuduy-newtypes.test.js; run `TUDUY_N=10000 node --test shared/learning/tests/*.test.js` and the Android unit tests
  touching tuduy (report counts, before vs after).
- Report with: 3 JSON examples per type × level × band, screenshots 390×844 (question + explanation) for each new type
  in docs/tasks/tuduy-newtypes-screenshots/, the item kinds you dropped because they could not be made unambiguous,
  and any wording you were unsure of (Claude will review Vietnamese wording in G2).
- Commit on feat/tuduy-new-types only. Do not merge into main, do not push, do not deploy.
