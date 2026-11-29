# Honggfuzz Crash Reproduction - tjLoadImage v2.0.1

## Campaign
- Fuzzer: Honggfuzz 2.6
- API: tjLoadImage()
- Target: libjpeg-turbo 2.0.1
- Runtime: 21600 seconds (~6 hours)
- Iterations: 230,092,117
- Unique crashes reported: 10
- Timeouts: 28
- Corpus size: 168

## ASan Verification
All 10 Honggfuzz crash artifacts were replayed using
the AFL++ ASan-instrumented tjLoadImage harness.

- Confirmed reproductions: 10/10
- Error: heap-buffer-overflow
- Function: get_word_rgb_row()
- Source: rdppm.c:550
- API path: tjLoadImage()

## Assessment
All 10 artifacts share the same ASan failure location.
They should be treated as one crash group, not 10
independent vulnerabilities.

The failure path is consistent with the previously
reproduced CVE-2021-46822 behavior. Exact root-cause
equivalence has not been independently established.

## Raw evidence
- asan_reproduction.log
- Original Honggfuzz artifacts: /workspace/tv2/results/coverage/
