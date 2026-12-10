# TV4 — Bounded Model Checking & Bonus

**Member:** Hoàng Quốc Huy (TV4)
**Branch:** `model-checking`
**Tools:** ESBMC 8.8.0, CBMC (`--unwind 8`)
**Target versions:** `libjpeg-turbo v1.5.90` (vulnerable) vs. `v2.1.5.1` (patched)

---

## 1. Introduction and Objectives

### 1.1. What is Bounded Model Checking

Model checking is a *formal verification* technique. Instead of running a program on individual test inputs, it **mathematically explores all possible input values** to decide whether a safety property can ever be violated. The word *bounded* means loop unwinding is capped — here at `--unwind 8` — so the problem is finite and solvable in a bounded time. When a violation exists, the checker returns a **counterexample**: the concrete input values that trigger the fault.

### 1.2. Role in the project

This part complements the group's dynamic and static tracks:

- **Fuzzing (TV1, TV2)** discovers bugs by generating random inputs; it may miss rarely reached branches.
- **Static analysis (TV3)** scans the code by patterns; it is prone to false positives.
- **Model checking (TV4)** *proves* the presence or absence of a fault over **every input within the bound**, giving a strong, deterministic conclusion: the fault exists in the vulnerable version and has been removed in the patched version.

### 1.3. Scope and objectives

| Task | Description |
|---|---|
| **Model Checking (core)** | 5 harnesses for 5 CVEs (4 bug classes), run with **both ESBMC and CBMC** (`--unwind 8`). Goal: `v1.5.90` → `VERIFICATION FAILED` with a counterexample; `v2.1.5.1` → `VERIFICATION SUCCESSFUL`. |
| **Bonus — Patch Verification** | Independently patch CVE-2018-14498 and verify it with ASan + model checking: the fault fires before the patch and is clean after it. |

The 5 CVEs were chosen because they can be faithfully modeled by bounded model checking, and they span **4 distinct bug classes**: divide-by-zero (CWE-369), integer overflow (CWE-190), heap out-of-bounds read (CWE-125), and heap out-of-bounds write (CWE-787).

---

## 2. Model Checking: Method and Results

### 2.1. Harness design

Each CVE is modeled by one standalone C harness (`model_checking/harnesses/`). A harness declares the untrusted inputs as non-deterministic values (`nondet_*`), constrains them to their realistic range with `__ESBMC_assume`, reproduces the vulnerable computation, and asserts the **safety property** that must hold (e.g. an index must stay within the allocated buffer). A `#ifdef PATCHED` block switches the harness between the `v1.5.90` logic and the `v2.1.5.1` fix. Every harness is checked by **both ESBMC and CBMC** at `--unwind 8`.

> Note on flags: ESBMC 8.8 enables array-bounds, pointer and divide-by-zero checks by default, so only `--overflow-check` is passed explicitly (passing the other `*-check` flags is rejected as an unrecognised option). CBMC takes the checks as explicit flags.

### 2.2. Results

All 20 runs (5 CVEs × 2 tools × 2 versions) match the expected outcome. ESBMC and CBMC agree on every case; each run completes in under 1 second.

| CVE | Bug class (CWE) | ESBMC v1.5.90 | ESBMC v2.1.5.1 | CBMC v1.5.90 | CBMC v2.1.5.1 |
|---|---|---|---|---|---|
| CVE-2018-1152 | Divide-by-Zero (369) | FAILED | SUCCESSFUL | FAILED | SUCCESSFUL |
| CVE-2018-20330 | Integer Overflow (190) | FAILED | SUCCESSFUL | FAILED | SUCCESSFUL |
| CVE-2018-14498 | Heap OOB Read (125) | FAILED | SUCCESSFUL | FAILED | SUCCESSFUL |
| CVE-2020-13790 | Heap OOB Read (125) | FAILED | SUCCESSFUL | FAILED | SUCCESSFUL |
| CVE-2021-46822 | Heap OOB Write (787) | FAILED | SUCCESSFUL | FAILED | SUCCESSFUL |

*`FAILED` = `VERIFICATION FAILED` (a counterexample was found); `SUCCESSFUL` = `VERIFICATION SUCCESSFUL` (no violating input exists within the bound).*

### 2.3. Counterexample analysis

For the vulnerable version, each checker returns concrete values that trigger the fault:

| CVE | Counterexample (key values) | Why it breaks |
|---|---|---|
| CVE-2018-1152 | `biWidth = 1073741824` | `biWidth * 4` is exactly 2³², which wraps to `row_width = 0` in 32-bit, then `MAX_ALLOC_CHUNK / row_width` divides by zero. |
| CVE-2018-20330 | `width = 524288`, `height = 524288` | `pitch*height = 2⁴⁰` overflows the 32-bit signed size, so `malloc` is given a wrong (too-small) size. |
| CVE-2018-14498 | `biClrUsed = 129`, `t = 254` | The colormap holds only 129 entries, but pixel byte `t = 254` indexes `colormap[254]` — 125 entries past the end. |
| CVE-2020-13790 | `maxval = 123`, `px = 238` | `rescale[]` is allocated with 124 entries (`maxval+1`), but raw byte `px = 238` indexes `rescale[238]` out of bounds. |
| CVE-2021-46822 | `width = 3` (grayscale buffer) | The row buffer is `width × 1` bytes (grayscale), but the loop writes 3 bytes (R,G,B) per pixel, overrunning the buffer from the second pixel on. |

These are the key advantage of model checking: it does not merely report *that* a fault exists, it hands back the exact input that reaches it. The same harnesses on `v2.1.5.1` return `VERIFICATION SUCCESSFUL`, proving the fixes close the fault for every input within the bound.

---

## 3. Bonus — Patch Verification (CVE-2018-14498)

### 3.1. The vulnerability

CVE-2018-14498 is a heap out-of-bounds read in the BMP reader. In `get_8bit_row` (`rdbmp.c`), each pixel byte `t` (0–255) is used directly as a colormap index, `colormap[0][t]`, while the colormap is allocated with only `biClrUsed` entries. A crafted BMP whose pixels point past the palette makes the reader read beyond the allocated buffer.

### 3.2. The patch

The fix records the real palette length and bounds-checks every colormap lookup before indexing:

```c
/* new field: remembers the colormap length (= biClrUsed) */
int cmaplen = source->cmap_length;
...
t = GETJSAMPLE(*inptr++);
if (t >= cmaplen) ERREXIT(cinfo, JERR_BMP_BADCMAP);   /* patch */
*outptr++ = colormap[0][t];
```

The diff is saved to `model_checking/results/patch_cve_2018_14498.diff`.

### 3.3. Verification

Both the original and the patched source are built with **AddressSanitizer + UBSan** (`clang -O1`), then the same PoC BMP is run through each binary:

- **Unpatched `v1.5.90`:** ASan reports `heap-buffer-overflow`, a READ of size 1 in `get_8bit_row` (`rdbmp.c:209`) — the fault reproduces.
- **Patched:** the reader stops with `Unsupported BMP colormap format` (the new `ERREXIT`) and produces **no sanitizer report** — the out-of-bounds read is gone.

The `Unsupported BMP colormap format` message *is* the patch working: it is the `ERREXIT(JERR_BMP_BADCMAP)` rejecting a pixel that points outside the palette, instead of reading past the buffer. A valid BMP (every pixel index within the palette) is unaffected, so the fix adds no regression.

This result is cross-checked by model checking: the `cve_2018_14498` harness returns `VERIFICATION FAILED` on the `v1.5.90` model and `VERIFICATION SUCCESSFUL` on the patched (`-DPATCHED`) model — the dynamic (ASan) and formal (ESBMC/CBMC) evidence agree.

---
