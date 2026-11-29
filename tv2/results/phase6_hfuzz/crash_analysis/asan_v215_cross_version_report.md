# Cross-Version Crash Replay Report: v2.0.1 → v2.1.5

## 1. Objective
Replay crash artifacts found by AFL++ and Honggfuzz on libjpeg-turbo v2.0.1 against v2.1.5 to check whether the crashes remain reproducible.

## 2. Test Setup
- Target API: `tjLoadImage()`
- Pixel format: `TJPF_GRAY`
- Target version: libjpeg-turbo v2.1.5
- Instrumentation: AddressSanitizer (ASan) + UndefinedBehaviorSanitizer (UBSan)
- Harness: `repro_tjloadimage.c`

## 3. Crash Replay Results

| Fuzzing source | Original version | Artifacts tested | ASan errors |
|---|---|---:|---:|
| AFL++ | v2.0.1 | 1 | 0 |
| Honggfuzz | v2.0.1 | 10 | 0 |
| **Total** | | **11** | **0** |

All 11 inputs caused `tjLoadImage()` to return `NULL`. No ASan or UBSan diagnostics were found in the replay logs.

## 4. Conclusion
None of the 11 crash artifacts from the v2.0.1 `tjLoadImage()` fuzzing campaigns reproduced a memory error detectable by ASan on v2.1.5.

This result applies only to the tested artifacts. It does not establish that all vulnerabilities or crashes in v2.0.1 are fixed in v2.1.5.

## 5. Evidence
- AFL++ crash: `phase6_afl/tjloadimage_v201_foreground/default/crashes/`
- Honggfuzz crashes: `phase6_hfuzz/crash_analysis/honggfuzz_crashes/`
- Replay logs: `phase6_hfuzz/crash_analysis/asan_v215_replay/`
- ASan binary: `build/asan_v215/repro_tjloadimage_v215_asan`
