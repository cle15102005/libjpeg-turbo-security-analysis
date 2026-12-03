# TV2 – Honggfuzz Crash Analysis (libjpeg-turbo v1.5.90)

## 1. Tổng quan

- Target: libjpeg-turbo v1.5.90
- Fuzzing targets:
  - tjLoadImage()
  - jpeg_skip_scanlines()
- Fuzzer: Honggfuzz
- Duration: approximately 4 hours per target
- Total crashes collected: 11,412
  - tjLoadImage: 7,100
  - skip_scanlines: 4,312
- All collected crashes were replayed using ASan/UBSan binaries.
- Total replay attempts: 25,612
  - tjLoadImage: 21,300 (3 pixel formats: gray, rgb, rgba)
  - skip_scanlines: 4,312

## 2. Main Findings

### Finding 1 – BMP Heap Buffer Over-read

- CVE: CVE-2018-14498
- API: tjLoadImage()
- Source: rdbmp.c
- Function: get_8bit_row()
- Source locations: lines 181–211
- Sanitizer: AddressSanitizer
- Error: heap-buffer-overflow / out-of-bounds read
- Description:
  Malformed BMP input triggers an out-of-bounds memory read while
  processing 8-bit BMP rows.
- Assessment: Reproduced behavior matching the CVE's affected code path.

### Finding 2 – PPM Heap Buffer Overflow

- CVE: CVE-2021-46822
- API: tjLoadImage()
- Source: rdppm.c:540–550
- Function: get_word_rgb_row()
- Sanitizer: AddressSanitizer
- Error: heap-buffer-overflow
- Description:
  Malformed 16-bit PPM input triggers an out-of-bounds memory access
  while processing RGB pixel data.
- Assessment: Reproduced behavior matching the CVE's affected code path.

### Finding 3 – NULL Pointer Dereference

- CVE: Not assigned
- API: jpeg_skip_scanlines()
- Source: jdapistd.c:325
- Function: read_and_discard_scanlines()
- Sanitizer: AddressSanitizer + UndefinedBehaviorSanitizer
- Error:
  - UBSan: member access within null pointer of type
    struct jpeg_color_deconverter
  - ASan: SEGV on unknown address
- Description:
  A malformed JPEG input triggers a NULL pointer access during
  scanline skipping.
- Assessment:
  Potential new bug. Requires duplicate checking and root-cause
  validation before claiming a new vulnerability.

## 3. Replay Summary

| Target | Crash files | Replay attempts |
|---|---:|---:|
| tjLoadImage | 7,100 | 21,300 |
| skip_scanlines | 4,312 | 4,312 |
| Total | 11,412 | 25,612 |

Note: Replay attempts are not unique vulnerabilities. Multiple crashes
may share the same root cause.

## 4. Conclusion

The analysis identified:
- 2 findings matching known CVEs:
  - CVE-2018-14498
  - CVE-2021-46822
- 1 additional NULL pointer dereference requiring further validation.

Final status: 2 CVE-related findings reproduced + 1 potential new bug.

## 5. Evidence

- Original Honggfuzz crash corpus:
  - phase6_hfuzz_rerun_4h/tjloadimage_v1590/
  - phase6_hfuzz_rerun_4h/skip_scanlines_v1590/
- Replay results:
  - all_replays/all_replays.csv
  - all_replays/groups.csv
  - all_replays/group_logs/
- ASan/UBSan binaries:
  - tv2/build/v1590/repro_tjloadimage
  - tv2/build/v1590/repro_skip_scanlines
