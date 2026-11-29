# Phase 2 — CVE-2021-46822 Verification

## 1. Objective

Verify CVE-2021-46822 through the TurboJPEG API `tjLoadImage()`.
Compare vulnerable libjpeg-turbo v2.0.1 with patched v2.1.5 using
the same PoC and ASan/UBSan instrumentation.

## 2. Source versions

| Version | Git tag | Commit |
|---|---|---|
| 2.0.1 | 2.0.1 | bb3d325624526c91646bb9af9578d7198c082d51 |
| 2.1.5 | 2.1.5 | 3b19db4e6e7493a748369974819b4c5fa84c7614 |

## 3. PoC

File: `seeds/poc_targeted/poc_cve_2021_46822.ppm`

- Format: Binary PPM (P6)
- Dimensions: 16 x 16
- Maxval: 65535 (16-bit)
- Output pixel format: `TJPF_GRAY`
- SHA-256: `fa278f00039eb60576bf167ed52d531e7b54530280fb9abe58af6234ca4e6227`

## 4. Build configuration

Compiler: Clang 20.1.2

CMake flags:
`-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1`

Other options:
`-DENABLE_SHARED=0 -DWITH_TURBOJPEG=1 -DWITH_SIMD=0`

Build directories:
- `/workspace/build/v201_asan`
- `/workspace/build/v215_asan`

Note: CMake defaulted to Release. The generated compile flags also
contained `-O3 -DNDEBUG`; therefore `-O1` was not necessarily the
effective optimization level. Sanitizers were enabled.

## 5. API reproducer

Source: `tv2/harness/repro_tjloadimage.c`

The reproducer calls `tjLoadImage()` with `TJPF_GRAY`.

Binaries:
- `/workspace/build/repro_tjloadimage_v201`
- `/workspace/build/repro_tjloadimage_v215`

## 6. Execution

Both versions were tested with the same PoC using:

`ASAN_OPTIONS=detect_leaks=0:abort_on_error=1`

`UBSAN_OPTIONS=print_stacktrace=1`

Logs:
- `v201_tjLoadImage_TJPF_GRAY.log`
- `v215_tjLoadImage_TJPF_GRAY.log`

## 7. Results

| Version | Result | Exit code |
|---|---|---:|
| 2.0.1 | ASan detected heap-buffer-overflow, WRITE of size 1 in `get_word_rgb_row()` at `rdppm.c:550`, reached through `tjLoadImage()` | 134 |
| 2.1.5 | `tjLoadImage()` returned NULL; no ASan crash | 1 |

The v2.1.5 return code 1 is the reproducer's expected error path
when the API rejects the input; it is not a crash.

## 8. Conclusion

The PoC triggers a heap-buffer-overflow through `tjLoadImage()` in
libjpeg-turbo v2.0.1. In v2.1.5, the same input is rejected and the
API returns NULL without an ASan crash.

This verifies the vulnerable-versus-patched behavior through the
TurboJPEG API, independently of the cjpeg CLI test.
