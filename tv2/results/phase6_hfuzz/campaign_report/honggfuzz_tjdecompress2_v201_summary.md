# Honggfuzz Campaign Report – tjDecompress2 v2.0.1

## 1. Mục tiêu

Fuzz API `tjDecompress2()` của libjpeg-turbo v2.0.1 bằng Honggfuzz 2.6, sử dụng persistent mode và feedback-driven mode.

Mục tiêu là đánh giá khả năng khám phá input, mở rộng corpus, tăng edge coverage và phát hiện lỗi trong đường xử lý JPEG decompression.

## 2. Cấu hình

| Thuộc tính | Giá trị |
|---|---|
| Fuzzer | Honggfuzz 2.6 |
| Target API | tjDecompress2 |
| Target version | libjpeg-turbo v2.0.1 |
| Mode | Feedback Driven Mode |
| Threads | 11 |
| CPUs | 22 |
| Timeout | 1 giây |
| Runtime | 21.600 giây (~6 giờ) |
| Initial corpus | 4 files |
| Maximum input size | 10.240 bytes |

## 3. Kết quả campaign

| Metric | Kết quả |
|---|---:|
| Iterations | 64.059.954 |
| Average speed | 2.965 exec/s |
| Crashes | 0 |
| Unique crashes | 0 |
| Verified crashes | 0 |
| Timeouts | 60.368 |
| Corpus size | 34.997 files |
| New units added | 34.981 |
| Edge coverage | 7/11 (63%) |
| PC coverage metric | 1.010.738 |
| Peak RSS | 449 MB |
| Slowest unit | 88.556 ms |

## 4. Phân tích

### 4.1. Corpus exploration

Corpus tăng từ 4 input ban đầu lên 34.997 files, với 34.981 new units được ghi nhận.

Điều này cho thấy feedback-driven fuzzing đã tạo và lưu được nhiều input mới trong quá trình khám phá đường xử lý `tjDecompress2()`.

### 4.2. Edge coverage

Honggfuzz ghi nhận edge coverage 7/11, tương đương 63%.

Đây là edge coverage theo feedback metric của Honggfuzz. Chỉ số này không tương đương LLVM Source-Based Code Coverage và không thể chuyển trực tiếp thành line, region hoặc branch coverage.

### 4.3. Crash và timeout

Campaign không ghi nhận crash, unique crash hoặc verified crash.

Có 60.368 timeout với giới hạn 1 giây/input. Các input vượt giới hạn bị kết thúc bằng SIGKILL. Timeout không mặc định đồng nghĩa với vulnerability.

### 4.4. Hiệu năng

Campaign đạt trung bình 2.965 exec/s với 11 threads và peak RSS 449 MB.

## 5. Kết luận

Trong khoảng 6 giờ fuzzing, Honggfuzz trên `tjDecompress2()` đã mở rộng corpus lên 34.997 files và đạt 63% edge coverage theo metric của Honggfuzz. Campaign không phát hiện crash.

Kết quả cho thấy khả năng khám phá input đáng kể, nhưng chưa kích hoạt được crash trong thời gian thử nghiệm. Điều này không chứng minh API không tồn tại vulnerability.
