# Coverage Comparison Report

## 1. Baseline Coverage: v2.0.1 vs v2.1.5

All baseline tests use the same 4 input seeds per API.

| API | Metric | v2.0.1 | v2.1.5 | Change |
|---|---|---:|---:|---:|
| tjLoadImage | Regions | 2.60% | 3.02% | +0.42 pp |
| tjLoadImage | Functions | 6.25% | 6.25% | 0.00 pp |
| tjLoadImage | Lines | 3.55% | 3.45% | -0.10 pp |
| tjLoadImage | Branches | 2.01% | 2.40% | +0.39 pp |
| tjDecompress2 | Regions | 12.11% | 12.40% | +0.29 pp |
| tjDecompress2 | Functions | 19.90% | 19.55% | -0.35 pp |
| tjDecompress2 | Lines | 14.52% | 13.91% | -0.61 pp |
| tjDecompress2 | Branches | 10.44% | 11.27% | +0.83 pp |

### Baseline observations

- v2.1.5 has higher region and branch coverage for both APIs.
- Function coverage is unchanged for tjLoadImage and slightly lower for tjDecompress2.
- Line coverage is slightly lower in v2.1.5 for both APIs.
- Overall, baseline coverage is similar between the two versions.

## 2. Fuzzing Campaign Coverage

Results from three completed campaigns on libjpeg-turbo v2.0.1.

| Campaign | API | Fuzzer | Runtime | Executions | Coverage / Edges | Crashes |
|---|---|---|---:|---:|---|---:|
| 1 | tjLoadImage | AFL++ | 6h | 203,739,891 | Bitmap coverage: 28.57%; 8/28 edges | 1 |
| 2 | tjDecompress2 | AFL++ | 6h | ~47.4M | Map density: 20.00% / 36.67% | 0 |
| 3 | tjLoadImage | Honggfuzz | 6h | 230,092,117 | Edge coverage: 7/13 (53%) | 10 |

**Note:** AFL++ bitmap coverage/map density and Honggfuzz edge coverage are fuzzer-native metrics. They are not directly comparable to LLVM source coverage (regions, functions, lines, branches) in the baseline table.

## 3. Fourth Campaign – Pending

| Campaign | API | Fuzzer | Runtime | Executions | Coverage | Crashes |
|---|---|---|---|---|---|---|
| 4 | tjDecompress2 | Honggfuzz | 6h | Pending | Pending | Pending |

### Fourth campaign results

- Executions: Pending
- Edge coverage: Pending
- Corpus size: Pending
- Crashes: Pending
- Timeouts: Pending
- Crash analysis: Pending

## 4. Overall Observations

- Baseline coverage between v2.0.1 and v2.1.5 is broadly similar.
- The two completed tjLoadImage fuzzing campaigns found crashes on v2.0.1.
- The 11 crash artifacts from AFL++ and Honggfuzz were replayed against ASan/UBSan-instrumented v2.1.5. None produced ASan or UBSan diagnostics; all returned NULL.
- The fourth campaign is pending, so its results will be added after completion.

