# AFL++ Campaign 1: tjLoadImage() - libjpeg-turbo v2.0.1

## Configuration
- Target API: tjLoadImage()
- Version: libjpeg-turbo 2.0.1
- Fuzzer: AFL++ 5.04a
- Harness: /workspace/tv2/build/afl_tjloadimage_v201
- Seeds: /workspace/tv2/seeds/safe/
- Duration: 21600 seconds (6 hours)
- Memory limit: none (-m none)
- Timeout: 1000 ms (+)

## Fuzzing results
- Executions: 203,739,891
- Average execution speed: 9,432.40 exec/s
- Bitmap coverage: 28.57%
- Edges found: 8 / 28
- Corpus count: 4
- Favored corpus: 2
- Saved crashes: 1
- Saved hangs: 0
- Total timeouts: 24,281
- Stability: 100%
- Completed by reaching the configured time limit.

## Crash analysis
- Crash signal: SIGABRT (signal 6)
- Crash input size: 562 bytes
- Reproduced independently with the AFL harness.
- ASan finding: heap-buffer-overflow, WRITE of size 1.
- Faulting function: get_word_rgb_row()
- Source: rdppm.c:550
- Call path: tjLoadImage() -> get_word_rgb_row()
- Input format: P6 PPM, 16x16, Maxval 65535.
- Pixel data size: 547 bytes; expected size for a complete image: 1536 bytes.

The stack trace matches the previously observed CVE-2021-46822 failure path.
The AFL-generated input has a different SHA-256 from the original PoC.
This is recorded as a reproduced crash in the same known failure path,
not as a newly confirmed vulnerability.

## Preserved AFL crash
- File: /workspace/tv2/seeds/poc_targeted/poc_afl_tjloadimage_v201.ppm
- SHA-256: 524262ce9ee5749641a664a4999e57ce2b5b522d4546ebfdebc832520b2bea9d
- Original AFL crash metadata and fuzzer_stats are preserved in:
  /workspace/tv2/results/phase6_afl/tjloadimage_v201_foreground/default/

## Notes
- Original CVE PoC is a separate file and is not overwritten.
- AFL crash has not been minimized.
