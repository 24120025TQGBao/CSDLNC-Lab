# Quy ước chung cho kịch bản demo FitLife Hub

Mã truy vấn phụ theo phân hệ là **HV-TVP** (hội viên và check-in), **PT-TVP** (lịch PT và nhân sự), **CN-TVP** (chi nhánh và báo cáo) và **BL-TV** (bán lẻ và hóa đơn). KB1–KB9 giữ nguyên vì các mã này đã duy nhất.

## Miền giá trị và quyền sử dụng gói

[db/constants.sql](../db/constants.sql) là nguồn literal cho các script SQLCMD và bộ sinh. Các mẫu SQL trong Word hiển thị giá trị đã khai triển để dễ đối chiếu. Miền trạng thái lấy từ sheet hiện hành `THIET_KE_THUOC_TINH` và các CHECK của DDL. Dùng `MaDV` để nhận dạng dịch vụ. `LoaiDong` dùng `SP` và `GOI`. Lịch PT hủy dùng `Hủy`, hóa đơn và gói hủy dùng `Đã hủy`.

KB7 gán `MaCNApDung` khi thanh toán. PT và vé Spa dùng chi nhánh bán, với điều kiện chi nhánh cung cấp dịch vụ đó. Gym, Yoga và Group X lưu NULL và được dùng tại bất kỳ chi nhánh nào cung cấp dịch vụ. KB1 và KB3.1 kiểm tra giá trị đã lưu. Kích hoạt, đặt lịch và hủy gói giữ phạm vi ban đầu.

## Khóa và đối soát

Bật RCSI cho cả hai cấu hình đo. Các lượt đọc thông thường chạy dưới READ COMMITTED có phiên bản theo câu lệnh. Các bước đọc để quyết định ghi lấy khóa tường minh trong cùng giao dịch và xác thực lại sau khi lấy khóa.

- Thứ tự khóa cập nhật dùng chung là `NHAN_VIEN → HOA_DON → HOI_VIEN → TON_KHO → GOI_DA_MUA → CHECK_IN → LICH_HEN_PT → LICH_SU_DIEM → TH_CHI_TIEU_NGAY → TH_DOANH_THU_NGAY`. Bỏ qua bảng không dùng. Khóa nhiều dòng theo khóa chính tăng dần, kho theo `(MaCN, MaSP)`. Dùng thao tác seek từng khóa theo thứ tự đã sắp khi nhiều dòng có thể tranh chấp. Đọc tham chiếu bình thường dưới RCSI. Giữ khóa gói cho đến khi kết thúc giao dịch sử dụng hoặc hủy gói.
- KB7 và KB8 khóa hóa đơn theo PK, sau đó khóa hội viên trước tồn kho và gói. Các đường tạo hoặc sửa dòng hóa đơn dùng cùng khóa hóa đơn. KB8 khóa tất cả gói nguồn trước khi kiểm tra check-in và lịch đã hoàn thành. KB3.2 đọc mã gói bằng RCSI, khóa gói, rồi khóa lịch và kiểm tra lại mã gói cùng trạng thái. KB3.1 khóa nhân viên, hội viên, gói, rồi lịch. KB1 khóa hội viên, gói, rồi lượt check-in. Tác vụ KB9 chạy ngoài giờ với tác vụ ghi bán lẻ tạm ngưng trong lúc cập nhật hạng hàng loạt.
- Upsert bảng tổng hợp dùng `UPDATE ... WITH (UPDLOCK, HOLDLOCK)` tìm theo đủ khóa chính, rồi `INSERT` nếu thiếu, trong cùng giao dịch. Khóa phạm vi bảo vệ cả khóa chưa tồn tại. Chốt thời điểm sự kiện một lần cho mỗi giao dịch.
- Doanh thu ghi dấu cộng theo ngày thanh toán và dấu trừ theo ngày hủy tại chi nhánh hóa đơn; hủy hóa đơn chưa thanh toán không có bút toán. KB6 đọc hai nhánh sự kiện và dùng một bút toán đếm trên mỗi hóa đơn ở mỗi nhánh. Giữ nguyên doanh thu ngày thanh toán khi hủy ở ngày sau. Chi tiêu hợp lệ của hội viên được giảm ở ngày thanh toán gốc theo quy tắc riêng của KB8.
- Khi sửa tổng hợp KB6, khóa đúng dòng hoặc khoảng khóa `(Ngay, MaCN)` trước, rồi tính lại từ một câu lệnh đọc RCSI. Mọi giao dịch thanh toán/hủy có bút toán ngày đó phải qua cùng khóa và commit hóa đơn cùng tổng hợp. Chạy đối soát lịch sử theo cùng quy trình. Đối chứng đo hiệu năng dùng cùng tập bút toán như đối soát.
- KB5 chụp đầu giờ H với `ThoiGianVao <= H AND (ThoiGianRa IS NULL OR ThoiGianRa > H)`. Tính hội viên phân biệt và giữ các lượt vào trước ngày báo cáo nếu còn hiện diện. Do đó truy vấn tổng quát có thể đọc các phân vùng cũ.

## Cấu hình dữ liệu và đo kiểm

Nguồn cấu hình chung là [data-gen/volume.json](../data-gen/volume.json). Kỳ lịch sử gồm 12/12/2025–11/12/2026, chốt lúc 00:00 ngày 12/12/2026 theo giờ Việt Nam. Chỉ giờ tập trong `LICH_HEN_PT` được sinh thêm đến hết 25/12/2026. Ngày hết hạn và hạn sử dụng có thể vượt mốc chốt. Cấu hình benchmark có 80.000 hội viên và 12 chi nhánh. Số dòng thực và sức chứa từng chi nhánh lấy từ `manifest.json`. Tần suất nghiệp vụ trong mẫu phân tích là tải mô phỏng. Chi phí trang đọc và thời gian phản hồi phải lấy từ phép đo.

Bộ sinh tạo hóa đơn, bút toán, gói, ca PT và lượt vào từ sự kiện. Lập lịch nhu cầu PT rồi mới cấp gói với tổng ít nhất 5.300 gói PT ở benchmark. Tính `SucChua` từ số lượt hiện diện đồng thời lớn nhất theo chi nhánh và phần dự trữ làm tròn, khoảng 450–520 cho benchmark. Nạp với CHECK và FK bật rồi chạy `data-gen/verify.sql`.

Ưu tiên demo hai filtered unique index theo `Đã đặt`, KB6 tổng hợp so với hóa đơn gốc và KB9 tính lại hạng. Chỉ phân vùng tháng trên `CHECK_IN.ThoiGianVao`. Giữ clustered index `(ThoiGianVao, MaCheckIn)` ở cả hai cấu hình, PK nonclustered toàn cục và chỉ mục unique lượt mở trên PRIMARY ngoài partition scheme. Đo riêng tác động của phân vùng và chỉ mục ngày theo chi nhánh. Báo KB1/KB2 là đường truy cập theo hội viên, không có loại bỏ phân vùng theo ngày. Các chỉ mục bổ sung trên danh mục nhỏ và phân vùng HOA_DON hoặc LICH_HEN_PT là giả thuyết yếu; cấu hình demo giữ hai bảng này nguyên khối.

Trên cả bộ smoke và bộ benchmark (6,42 triệu dòng `CHECK_IN`), actual plan của KB1 và KB2 đều seek theo MaHV trên `UX_CHECK_IN_LuotMo`. Khi có lượt mở, clustered key lookup dùng địa chỉ dòng từ chỉ mục toàn cục và đọc đúng 1 phân vùng (`Actual Partition Count = 1`). Điều kiện MaHV không tạo partition elimination theo ngày. Kết quả đo trên benchmark cho thấy `I1` (`IX_HOA_DON_MaHV_TrangThai`) giảm KB1 warm từ `28–30 ms` xuống `~3 ms` (`KB1+KB2`: `66–69 ms` → `10 ms`), giữ `p95 = 40,9 ms` (`< 50 ms`) ở tải đồng thời `c = 50` (xem chi tiết tại `docs/FL13-FL16-checkin-index-partition-report.md` và `report/Report2.pdf`).
