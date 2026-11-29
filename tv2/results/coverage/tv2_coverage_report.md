# TV2 – Báo cáo tổng hợp Code Coverage

## 1. Mục tiêu

Tổng hợp kết quả coverage của bốn campaign API fuzzing trên libjpeg-turbo v2.0.1:

1. AFL++ – `tjLoadImage`
2. AFL++ – `tjDecompress2`
3. Honggfuzz – `tjLoadImage`
4. Honggfuzz – `tjDecompress2`

TV2 sử dụng hai loại coverage:
- LLVM Source-Based Code Coverage: Region, Function, Line, Branch.
- Honggfuzz feedback edge coverage.

Hai loại coverage có cách đo và ý nghĩa khác nhau, không được quy đổi trực tiếp cho nhau.

## 2. Phương pháp đo

### 2.1. LLVM Source-Based Code Coverage

Các binary coverage được build với:
- `-fprofile-instr-generate`
- `-fcoverage-mapping`

Input được replay để tạo profile `.profraw`, sau đó tổng hợp bằng `llvm-profdata` và thống kê bằng `llvm-cov report`.

Các kết quả hiện có là coverage của tập input đã replay, không phải coverage tích lũy trong toàn bộ campaign.

### 2.2. Honggfuzz edge coverage

Edge coverage được lấy từ thống kê feedback cuối campaign của Honggfuzz.

Đây là metric riêng của Honggfuzz, không tương đương LLVM line, region hoặc branch coverage.

## 3. Tổng hợp LLVM coverage

| Campaign | Input replay | Region | Function | Line | Branch |
|---|---:|---:|---:|---:|---:|
| AFL++ – tjLoadImage | 4 | 2.55% | 6.58% | 3.68% | 2.08% |
| AFL++ – tjDecompress2 | 8 | 12.60% | 20.56% | 15.03% | 10.88% |
| Honggfuzz – tjLoadImage (crash replay) | 10 | 2.21% | 5.76% | 3.25% | 1.77% |
| Honggfuzz – tjDecompress2 | Chưa LLVM replay | -- | -- | -- | -- |

Lưu ý:
- Honggfuzz `tjLoadImage` chỉ replay 10 crash artifacts, không phải toàn bộ corpus 168 input.
- Corpus thực tế của Honggfuzz `tjDecompress2` không còn trong thư mục output; các file `.honggfuzz.cov` còn lại là feedback files, không phải input corpus. Vì vậy chưa thể tạo LLVM profile cho campaign này.

## 4. Tổng hợp Honggfuzz edge coverage

| Campaign | Iterations | Corpus cuối | Edge coverage | Crashes | Timeouts |
|---|---:|---:|---:|---:|---:|
| Honggfuzz – tjLoadImage | 230.092.117 | 168 | 7/13 (53%) | 10 | 28 |
| Honggfuzz – tjDecompress2 | 64.059.954 | 34.997 | 7/11 (63%) | 0 | 60.368 |

Edge coverage trên là số liệu feedback cuối campaign do Honggfuzz báo cáo. Không so sánh trực tiếp các tỷ lệ này với LLVM coverage ở mục 3.

## 5. Phân tích theo campaign

### 5.1. AFL++ – tjLoadImage

| Metric | Coverage |
|---|---:|
| Region | 2.55% |
| Function | 6.58% |
| Line | 3.68% |
| Branch | 2.08% |
| Input replay | 4 |

Module `rdppm.c`:
- Region: 30.08%.
- Line: 29.80%.
- Branch: 24.80%.

Module `turbojpeg.c`:
- Region: 5.20%.
- Line: 7.93%.
- Branch: 3.79%.

Các input replay đã tiếp cận được một phần đáng kể logic đọc PPM trong `rdppm.c`.

### 5.2. AFL++ – tjDecompress2

| Metric | Coverage |
|---|---:|
| Region | 12.60% |
| Function | 20.56% |
| Line | 15.03% |
| Branch | 10.88% |
| Input replay | 8 |

Coverage theo module:

| Source file | Region | Line | Branch |
|---|---:|---:|---:|
| jdmarker.c | 51.06% | 55.34% | 38.43% |
| jdhuff.c | 58.50% | 78.36% | 43.46% |
| turbojpeg.c | 10.02% | 12.04% | 8.31% |

Đây là campaign có LLVM coverage cao nhất trong các phép đo replay hiện tại.

### 5.3. Honggfuzz – tjLoadImage

LLVM replay trên 10 crash artifacts:

| Metric | Coverage |
|---|---:|
| Region | 2.21% |
| Function | 5.76% |
| Line | 3.25% |
| Branch | 1.77% |

Coverage theo module:

| Source file | Region | Line | Branch |
|---|---:|---:|---:|
| rdppm.c | 21.85% | 25.10% | 19.20% |
| turbojpeg.c | 4.55% | 6.89% | 2.98% |

Kết quả này chỉ phản ánh 10 crash artifacts được replay. Không đại diện cho toàn bộ corpus Honggfuzz.

Ở cấp campaign, Honggfuzz ghi nhận:
- 230.092.117 iterations.
- Trung bình 10.651 exec/s.
- Corpus 168 input.
- Edge coverage 7/13 (53%).
- 10 crash artifacts, 28 timeouts.

Các crash artifacts được xác định thuộc cùng nhóm heap-buffer-overflow tại `get_word_rgb_row()` trong `rdppm.c:550`, không phải 10 lỗ hổng độc lập.

### 5.4. Honggfuzz – tjDecompress2

Campaign hoàn thành khoảng 6 giờ:
- 64.059.954 iterations.
- Trung bình 2.965 exec/s.
- Corpus 34.997 files.
- 34.981 new units.
- Edge coverage 7/11 (63%).
- 0 crash.
- 60.368 timeouts.
- Peak RSS 449 MB.

Không có LLVM replay coverage do corpus input không còn trong output. Các file `.honggfuzz.cov` không được sử dụng thay thế input để replay.

## 6. So sánh và nhận xét

- AFL++ `tjDecompress2` có LLVM coverage cao nhất trong các tập input replay hiện có.
- Hai campaign `tjLoadImage` có LLVM coverage tổng thể thấp hơn nhưng đã tiếp cận logic PPM trong `rdppm.c`.
- Honggfuzz `tjLoadImage` phát hiện nhóm lỗi heap-buffer-overflow tại `rdppm.c:550`.
- Honggfuzz `tjDecompress2` mở rộng corpus lên 34.997 input và đạt 63% edge coverage nhưng không phát hiện crash.
- Không thể dùng edge coverage để kết luận campaign có LLVM line/branch coverage cao hơn.

## 7. Giới hạn phương pháp

1. LLVM coverage hiện tại được tính từ input replay, không phải profile tích lũy toàn campaign.
2. Số input replay giữa các campaign không đồng đều.
3. Honggfuzz `tjLoadImage` chỉ replay 10 crash artifacts.
4. Honggfuzz `tjDecompress2` chưa có LLVM replay do thiếu input corpus.
5. Edge coverage của Honggfuzz và LLVM Source-Based Code Coverage là hai metric khác nhau.
6. Coverage cao không tự động đồng nghĩa với khả năng phát hiện vulnerability cao.

## 8. Kết luận

TV2 đã thực hiện bốn campaign API fuzzing bằng AFL++ và Honggfuzz. Các phép đo LLVM replay cho thấy `tjDecompress2` bằng AFL++ có coverage cao nhất trong những tập input được đánh giá. Honggfuzz `tjLoadImage` phát hiện một nhóm crash heap-buffer-overflow tại `rdppm.c:550`. Honggfuzz `tjDecompress2` mở rộng corpus đáng kể và đạt 63% edge coverage nhưng không tìm thấy crash.

Kết quả kết hợp LLVM coverage và Honggfuzz edge coverage cung cấp hai góc nhìn bổ sung: LLVM cho biết mức độ thực thi mã nguồn của input replay, trong khi edge coverage phản ánh feedback khám phá đường đi của fuzzer trong campaign.

## Fuzzing Performance

The following table summarizes the execution throughput of the four TV2 fuzzing campaigns. All campaigns ran for approximately 6 hours.

| Fuzzer | API | Total Executions / Iterations | Average Speed |
|---|---|---:|---:|
| AFL++ | `tjLoadImage` | 203,739,891 | 9,432 exec/s |
| AFL++ | `tjDecompress2` | ~47.4 million | ~2,194 exec/s* |
| Honggfuzz | `tjLoadImage` | 230,092,117 | 10,651 exec/s |
| Honggfuzz | `tjDecompress2` | 64,059,954 | 2,965 exec/s |

\* The AFL++ `tjDecompress2` speed is estimated from approximately 47.4 million executions over 21,600 seconds. It is not a directly recorded `execs_per_sec` value.

**Performance notes:**
- Honggfuzz `tjLoadImage` achieved the highest recorded average throughput at 10,651 exec/s.
- AFL++ `tjLoadImage` reached 9,432 exec/s.
- `tjDecompress2` campaigns were slower than `tjLoadImage` campaigns in the recorded runs.
- Throughput is affected by the API workload, harness implementation, input corpus, and fuzzer configuration. These figures should not be interpreted as a direct benchmark of the fuzzers themselves.
