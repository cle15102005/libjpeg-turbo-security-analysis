# Báo cáo so sánh TV1 và TV2 – CLI Fuzzing vs API Fuzzing

## 1. Mục tiêu

So sánh kết quả fuzzing của hai hướng tiếp cận trên libjpeg-turbo v2.0.1:

- TV1: CLI fuzzing bằng AFL++ trên `cjpeg`.
- TV2: API fuzzing bằng AFL++ và Honggfuzz trên `tjLoadImage`, `tjDecompress2`.

Các tiêu chí gồm tốc độ thực thi, coverage, corpus exploration và khả năng phát hiện crash.

## 2. Khác biệt phương pháp

| Tiêu chí | TV1 | TV2 |
|---|---|---|
| Interface | CLI `cjpeg` | API TurboJPEG |
| Fuzzer | AFL++ + CMPLOG | AFL++ và Honggfuzz |
| Execution mode | Forkserver one-shot | Persistent mode |
| Coverage | LLVM Source-Based | LLVM replay và Honggfuzz edge feedback |
| Build coverage | `-O0` | `-O1` |

Hai nhóm khác nhau về harness, đường xử lý, fuzzer và mức tối ưu hóa. Vì vậy, coverage chỉ mang tính đối chiếu tham khảo, không phải phép so sánh thực nghiệm hoàn toàn tương đương.

## 3. Kết quả TV1

TV1 chạy hai campaign, mỗi campaign 5 giờ:

| Campaign | Line | Region | Branch | Max exec/s | New crashes |
|---|---:|---:|---:|---:|---:|
| cjpeg – unguided | 37.83% | 20.74% | 19.47% | 2,330.44 | 0 |
| cjpeg – seeded | 37.68% | 20.60% | 19.20% | 1,670.06 | 0 |

Campaign unguided đạt 37.83% line coverage và bão hòa từ giờ thứ 3. Campaign seeded tăng từ 36.03% lên 37.68% ở giờ thứ 5.

Không campaign nào phát hiện crash mới.

## 4. Kết quả LLVM coverage của TV2

| Campaign | Input replay | Region | Function | Line | Branch |
|---|---:|---:|---:|---:|---:|
| AFL++ – tjLoadImage | 4 | 2.55% | 6.58% | 3.68% | 2.08% |
| AFL++ – tjDecompress2 | 8 | 12.60% | 20.56% | 15.03% | 10.88% |
| Honggfuzz – tjLoadImage | 10 crash artifacts | 2.21% | 5.76% | 3.25% | 1.77% |
| Honggfuzz – tjDecompress2 | Chưa LLVM replay | -- | -- | -- | -- |

Đây là coverage tính từ các input replay, không phải coverage tích lũy toàn campaign.

## 5. Kết quả Honggfuzz edge coverage của TV2

| Campaign | Iterations | Corpus cuối | Average exec/s | Edge coverage | Crashes | Timeouts |
|---|---:|---:|---:|---:|---:|---:|
| tjLoadImage | 230.092.117 | 168 | 10.651 | 7/13 (53%) | 10 | 28 |
| tjDecompress2 | 64.059.954 | 34.997 | 2.965 | 7/11 (63%) | 0 | 60.368 |

Edge coverage là metric feedback riêng của Honggfuzz, không tương đương LLVM line, region hoặc branch coverage.

## 6. Đối chiếu hiệu năng

TV1 đạt tốc độ cao nhất 2.330,44 exec/s.

TV2 ghi nhận:
- AFL++ `tjLoadImage`: khoảng 9.432 exec/s.
- Honggfuzz `tjLoadImage`: khoảng 10.651 exec/s.
- Honggfuzz `tjDecompress2`: khoảng 2.965 exec/s.

Các số liệu cho thấy một số campaign API fuzzing có tốc độ cao hơn CLI fuzzing. Persistent mode có thể giảm overhead khởi tạo tiến trình, nhưng chưa thể quy toàn bộ chênh lệch cho interface vì harness, fuzzer, input và cấu hình chạy khác nhau.

## 7. Đối chiếu coverage

TV1 đạt line coverage cao nhất 37.83%. Trong các phép đo LLVM replay của TV2, `tjDecompress2` bằng AFL++ đạt 15.03% line coverage.

Không nên kết luận CLI fuzzing bao phủ mã nguồn tốt hơn API fuzzing chỉ từ hai tỷ lệ này, vì:
- TV1 đo trên CLI `cjpeg`, TV2 đo trên API cụ thể.
- TV1 dùng `-O0`, TV2 dùng `-O1`.
- TV2 coverage là kết quả replay số lượng input giới hạn.
- Campaign Honggfuzz `tjDecompress2` chưa có LLVM replay.

Ở góc độ Honggfuzz, `tjLoadImage` đạt 53% edge coverage và `tjDecompress2` đạt 63%. Đây là số liệu feedback của Honggfuzz, chỉ dùng để so sánh hai campaign Honggfuzz theo metric mà công cụ báo cáo; không đối chiếu trực tiếp với phần trăm LLVM của TV1.

## 8. Đối chiếu khả năng phát hiện lỗi

TV1:
- Xác nhận CVE-2020-13790 bằng PoC trên v2.0.1.
- Không phát hiện crash mới trong hai campaign CLI 5 giờ.
- CVE-2021-46822 được bàn giao cho TV2 kiểm tra qua API.

TV2:
- AFL++ `tjLoadImage` phát hiện heap-buffer-overflow tại `get_word_rgb_row()` trong `rdppm.c:550`.
- Honggfuzz `tjLoadImage` ghi nhận 10 crash artifacts thuộc cùng một nhóm lỗi, không phải 10 vulnerability độc lập.
- Honggfuzz `tjDecompress2` không phát hiện crash trong 6 giờ.
- Không được đồng nhất crash tại `rdppm.c:550` với lỗi CVE-2020-13790 tại `rdppm.c:434`; đây là các vị trí và kết quả kiểm thử khác nhau.

## 9. Kết luận

TV1 cung cấp baseline CLI fuzzing với line coverage 37.83%, tốc độ tối đa 2.330,44 exec/s và không phát hiện crash mới trong hai campaign 5 giờ.

TV2 cho thấy lợi thế tốc độ ở một số campaign API persistent fuzzing. Đặc biệt, `tjLoadImage` đã phát hiện nhóm heap-buffer-overflow tại `rdppm.c:550`, trong khi Honggfuzz `tjDecompress2` mở rộng corpus lên 34.997 input và đạt 63% edge coverage nhưng không phát hiện crash.

Hai hướng tiếp cận bổ trợ cho nhau: CLI fuzzing kiểm tra pipeline xử lý ảnh qua giao diện chương trình, còn API fuzzing nhắm trực tiếp vào các hàm thư viện. Cần giữ riêng LLVM coverage và Honggfuzz edge coverage khi phân tích kết quả để tránh so sánh sai metric.

## 10. Hướng cải thiện

1. Thu thập và replay toàn bộ corpus TV2 để có LLVM coverage đầy đủ hơn.
2. Dùng cùng compiler optimization và cùng phạm vi source khi so sánh LLVM coverage.
3. Thu thập coverage tại các mốc thời gian tương đương giữa TV1 và TV2.
4. Chuẩn hóa input, harness và điều kiện chạy nếu cần đo riêng Interface Overhead.
