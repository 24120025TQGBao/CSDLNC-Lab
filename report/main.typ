#set document(
  title: "Báo cáo Đồ án Thực hành — Hệ thống Quản lý Phòng tập FitLife Hub (Giai đoạn 1 & 2)",
  author: ("Thiều Quới Gia Bảo", "Đỗ Quỳnh Anh Thư", "Nguyễn Khánh Đăng", "Nguyễn Hoàng Như Dung"),
)

#set page(
  paper: "a4",
  margin: (top: 2.2cm, bottom: 2.2cm, left: 2.2cm, right: 2.2cm),
  numbering: "1",
  number-align: center,
)

#set text(
  font: "Libertinus Serif",
  size: 10.5pt,
  lang: "vi",
)

#set par(
  justify: true,
  leading: 0.65em,
)

#set heading(numbering: "1.1.")
#show heading.where(level: 1): it => {
  v(0.6em)
  text(size: 15pt, weight: "bold", it)
  v(0.3em)
}
#show heading.where(level: 2): it => {
  v(0.5em)
  text(size: 12.5pt, weight: "bold", it)
  v(0.2em)
}
#show heading.where(level: 3): it => {
  v(0.4em)
  text(size: 11pt, weight: "bold", it)
  v(0.15em)
}
#show heading.where(level: 4): it => {
  v(0.3em)
  text(size: 10.5pt, weight: "bold", it)
  v(0.1em)
}

#set table(
  stroke: 0.5pt + luma(140),
  inset: 4.5pt,
)
#show table.cell: set par(justify: false)

#show raw: set text(font: "Liberation Mono", size: 8.2pt)
#show table.cell: it => {
  show raw: set text(size: 7.4pt)
  it
}
#show raw.where(block: false): it => highlight(
  fill: luma(244),
  extent: 1pt,
  radius: 2pt,
  it,
)
#show raw.where(block: true): block.with(
  width: 100%,
  fill: luma(248),
  stroke: 0.5pt + luma(200),
  inset: 8pt,
  radius: 3pt,
  breakable: true,
)

// ========================= TRANG BÌA =========================
#page(numbering: none)[
  #set align(center)
  #v(0.5cm)
  #text(size: 12pt)[ĐẠI HỌC QUỐC GIA THÀNH PHỐ HỒ CHÍ MINH] \
  #text(size: 12pt, weight: "bold")[TRƯỜNG ĐẠI HỌC KHOA HỌC TỰ NHIÊN] \
  #text(size: 12pt, weight: "bold")[KHOA CÔNG NGHỆ THÔNG TIN]

  #v(2.0cm)
  #text(size: 15pt, weight: "bold")[CƠ SỞ DỮ LIỆU NÂNG CAO] \
  #v(0.4cm)
  #text(size: 14pt, weight: "bold")[ĐỒ ÁN THỰC HÀNH] \
  #v(0.9cm)
  #text(size: 20pt, weight: "bold")[BÁO CÁO GIAI ĐOẠN 2] \
  #v(0.25cm)
  #text(size: 12pt, style: "italic")[(Tổng hợp Giai đoạn 1 và Giai đoạn 2)] \
  #v(0.9cm)
  #text(size: 17pt, weight: "bold")[HỆ THỐNG QUẢN LÝ PHÒNG TẬP FITLIFE HUB]

  #v(1.8cm)
  #align(left)[
    #set par(justify: false)
    *Giảng viên thực hành:* ThS. Tiết Gia Hồng \
    *Lớp:* CQ2024/1 \
    *Nhóm:* 3 \
    *Mã đề tài:* 2627.ADB.01

    #v(0.6cm)
    *Thành viên thực hiện:*
    #v(0.2cm)
    #table(
      columns: (1fr, 2fr),
      stroke: none,
      inset: (x: 0pt, y: 3pt),
      align: (left, right),
      [24120025], [Thiều Quới Gia Bảo],
      [24120143], [Đỗ Quỳnh Anh Thư],
      [24120171], [Nguyễn Khánh Đăng],
      [24120175], [Nguyễn Hoàng Như Dung],
    )
  ]

  #v(1fr)
  #text(size: 11pt)[Thành phố Hồ Chí Minh, Tháng 12 năm 2026]
  #v(0.5cm)
]

// ========================= MỤC LỤC =========================
#counter(page).update(1)
#outline(title: "Mục lục", depth: 3, indent: auto)
#pagebreak()

= Kết quả triển khai đồ án

== Phân chia công việc và đánh giá kết quả giai đoạn 1

- Nhóm triển khai và phân chia công việc trên công cụ Jira của Atlassian, được tổng hợp lại theo bảng ở dưới:

#table(
  columns: (auto, 1.2fr, 3fr, 2.1fr),
  align: left,
  inset: 5pt,
  table.header(
    [*MSSV*],
    [*Thành viên*],
    [*Công việc và sản phẩm phụ trách*],
    [*Đánh giá đóng góp*],
  ),
  [24120025], [Thiều Quới Gia Bảo],
  [Đặc tả, mô tả quy trình, lập bảng tần suất và thiết kế phân hệ hội viên, gói tập và check-in. Phụ trách đầu việc thiết kế CSDL chung.],
  [Đã hoàn thành các đầu việc của phân hệ và thiết kế CSDL chung. Góp ý cho đặc tả lịch hẹn PT và quản lý nhân sự.],
  [24120143], [Đỗ Quỳnh Anh Thư],
  [Đặc tả và thiết kế phân hệ lịch hẹn PT và quản lý nhân sự. Phụ trách kiểu dữ liệu và rà soát lược đồ của phân hệ.],
  [Đã hoàn thành đặc tả, thiết kế, xác định kiểu dữ liệu và rà soát lược đồ của phân hệ. Phản biện đặc tả bán lẻ, tồn kho, hóa đơn và điểm thưởng.],
  [24120171], [Nguyễn Khánh Đăng],
  [Đặc tả và thiết kế phân hệ chi nhánh, dịch vụ và báo cáo thống kê. Mô tả quy trình và lập bảng tần suất. Đánh giá kết quả phân hệ hội viên, gói tập và check-in (KAN-16).],
  [Đã hoàn thành đặc tả, thiết kế, mô tả quy trình và bảng tần suất của phân hệ phụ trách. Đã hoàn thành đánh giá kết quả phân hệ hội viên, gói tập và check-in.],
  [24120175], [Nguyễn Hoàng Như Dung],
  [Đặc tả và thiết kế phân hệ bán lẻ, tồn kho, hóa đơn và điểm thưởng. Mô tả quy trình và lập bảng tần suất.],
  [Đã hoàn thành đặc tả, thiết kế, mô tả quy trình và bảng tần suất của phân hệ phụ trách. Góp ý cho đặc tả chi nhánh và dịch vụ.],
)

- Đánh giá kết quả chung:
  - *Đặc tả nghiệp vụ.* Nhóm đã mô tả các luồng đăng ký và quản lý hội viên, mua và sử dụng gói dịch vụ, check-in và check-out, đặt lịch PT, bán hàng và thanh toán, quản lý tồn kho, điều chuyển nhân sự và lập báo cáo. Đặc tả cũng làm rõ cách xử lý các trường hợp như hủy lịch PT, hủy hóa đơn đã thanh toán và quên check-out.
  - *Phân tích tần suất.* Các bảng tần suất ghi nhận chức năng, thao tác, số lượt ước tính và mức độ sử dụng. Check-in, check-out và tra cứu lượt đang mở là các thao tác có tải cao. Thanh toán và đặt lịch PT cũng được ưu tiên vì mỗi giao dịch có thể cập nhật nhiều dữ liệu liên quan. Các tần suất là ước lượng phục vụ thiết kế và xây dựng tải thử nghiệm.
  - *Thiết kế luận lý.* Lược đồ gồm 18 quan hệ. Báo cáo đã xác định khóa, phụ thuộc hàm và dạng chuẩn, đồng thời mô tả ý nghĩa và khả năng nhận giá trị `NULL` của các thuộc tính.

== Phân chia công việc và đánh giá kết quả giai đoạn 2

Trong giai đoạn 2, nhóm tiếp tục điều phối công việc trên Jira (`FL-01` đến `FL-28`, lưu vết qua `jira_import_*.csv`) và GitHub (quy trình nhánh tính năng + Pull Request review chéo trước khi gộp vào `master`):

#table(
  columns: (auto, 1.1fr, 2.85fr, 0.72fr, 1.85fr),
  align: (left, left, left, center, left),
  inset: 4.5pt,
  table.header(
    [*MSSV*],
    [*Thành viên*],
    [*Công việc và sản phẩm phụ trách (Giai đoạn 2)*],
    [*Hoàn thành*],
    [*Đánh giá đóng góp*],
  ),
  [24120025], [Thiều Quới Gia Bảo],
  [Thiết kế DDL chuẩn (`db/01_schema.sql`), phân vùng `CHECK_IN` (`db/05_partition.sql`), tối ưu kiểu dữ liệu vật lý, bộ sinh & kiểm chứng dữ liệu (`data-gen/`), Docker auto-init; cài thủ tục KB1–KB2 (`FL-01`), kiểm thử biên & race 2 chi nhánh (`FL-08`), benchmark phân vùng & index Check-in (`FL-13`/`FL-16`), tổng hợp Ma trận Truy vấn – Quan hệ, thiết kế Index/Trigger chung, hợp nhất `db/04_indexes.sql`; xây dựng khung ứng dụng demo React + Express & phân hệ Check-in + Performance Lab (`FL-20`).],
  [*100%*],
  [Hoàn thành toàn bộ hạ tầng DB, bộ sinh 6,42 triệu dòng, thủ tục KB1–KB2, benchmark `FL-13`/`FL-16`, tài liệu kiến trúc và ứng dụng demo `FL-20` chạy thật trên bộ benchmark.],
  [24120143], [Đỗ Quỳnh Anh Thư],
  [Đặc tả kịch bản & mẫu phân tích truy vấn PT/QLNS (13 truy vấn chi tiết trong `docs/`; 6 kịch bản lõi trình bày đầy đủ kèm bảng tóm tắt 7 truy vấn phụ `PT-TVP1–6b` ở Mục 5.4); cài thủ tục KB3.1–KB3.3\*, KB4.1–KB4.3\* (`FL-02`); bộ test đồng thời chống đặt trùng 3 phiên (`FL-09`), test tránh deadlock giữa KB3.2 và KB8 (`FL-10`), bộ fixture tái lập 22 ca (`FL-14`); review Clustered Index & đo hiệu năng Nonclustered Index `I3` kèm write penalty (`FL-17`); xây dựng phân hệ Lịch hẹn PT & Quản lý nhân sự của ứng dụng demo (`FL-21`) và hoàn thiện phần báo cáo phân hệ (`FL-25`).],
  [*100%*],
  [Hoàn thành toàn bộ 6 thủ tục, bộ test đồng thời (`FL-09`/`FL-10`/`FL-14` đạt 100%, 0 deadlock), benchmark `FL-17` kèm file `.sqlplan` SSMS, đối chiếu write penalty thực nghiệm và 4 màn hình demo `FL-21` chạy thật trên bộ benchmark.],
  [24120171], [Nguyễn Khánh Đăng],
  [Đặc tả kịch bản & mẫu phân tích truy vấn Chi nhánh & Báo cáo (8 truy vấn); cài thủ tục KB5 lấp đầy theo giờ, KB6 doanh thu ngày & đối soát, quản trị chi nhánh `CN-TVP5/6` (`FL-05`/`FL-06`/`FL-07`); đo kiểm 4 cấu hình `C1`–`C4` cho KB5 (`KB5a`, `KB5b`, `KB5-SP`) và so sánh KB6 `SUMMARY` vs `SOURCE` kèm 60 file `.sqlplan` (`FL-19`); xây dựng phân hệ Chi nhánh & Báo cáo của ứng dụng demo (`FL-23`) và hoàn thiện phần báo cáo phân hệ (`FL-27`).],
  [*100%*],
  [Hoàn thành toàn bộ 6 thủ tục báo cáo & quản trị chi nhánh, đo kiểm đầy đủ 4 cấu hình `C1`–`C4` kèm 8 ảnh Execution Plan SSMS, xác nhận `0` sai lệch đối soát KB6 và tích hợp hoàn chỉnh phân hệ ứng dụng `FL-23` trên `master`.],
  [24120175], [Nguyễn Hoàng Như Dung],
  [Đặc tả kịch bản & mẫu phân tích truy vấn Bán lẻ – Tồn kho – Hóa đơn – Điểm thưởng (10 truy vấn); cài thủ tục KB7 thanh toán nguyên tử (`FL-03`), KB8 hủy hóa đơn 7 ngày (`FL-04`), KB9 xét hạng hằng đêm & SQL Agent job (`FL-12`); review Clustered Index 9 bảng, benchmark 3 index `B1`–`B3` (`I4`–`I6`), sửa KB8 dùng `@KichHoatSomNhat`, đo cache lạnh & chi phí ghi (`feature/index-banle`); xây dựng phân hệ Bán lẻ, Hóa đơn & Hạng của ứng dụng demo (`FL-22`) và hoàn thiện phần báo cáo phân hệ (`FL-26`).],
  [*100%*],
  [Hoàn thành toàn bộ thủ tục bán lẻ (`FL-03`/`FL-04`/`FL-12` đạt 47/47 ca test), benchmark đầy đủ warm/cold cache & write penalty, loại được index 199 MB trên `CHECK_IN`, và tích hợp hoàn chỉnh phân hệ ứng dụng `FL-22` trên `master`.],
)

#figure(
  box(stroke: 0.5pt + luma(200), radius: 3pt, inset: 4pt, image("figures/jira_dashboard.jpg", width: 98%)),
  caption: [Tổng quan tiến độ quản lý công việc trên Jira (73 mục công việc đạt 100% *Done*, phân bổ đều cho cả 4 thành viên)],
  supplement: [Hình],
)

- Đánh giá kết quả chung giai đoạn 2:
  - *Thiết kế vật lý & chuẩn hóa dữ liệu thử nghiệm.* Nhóm xây dựng bộ sinh dữ liệu tất định (`seed = 262701`) tạo hơn *7,53 triệu dòng* (trong đó `CHECK_IN` có *6.423.103 dòng* trên 12 tháng, 80.000 hội viên, 163.872 hóa đơn, 160.061 lịch PT), vượt qua 100% kiểm tra toàn vẹn của `data-gen/verify.sql`.
  - *Cài đặt thủ tục, hàm & kiểm thử đồng thời.* Toàn bộ *21 Stored Procedures* (KB1–KB9, quản trị chi nhánh, đối soát, tác vụ nền) và *3 hàm người dùng (UDF)* cùng thứ tự khóa chung chống deadlock dưới `RCSI` đã vượt qua kiểm thử đơn vị và kiểm thử tranh chấp song song (`0` double-booking, `0` double-check-in, `0` deadlock).
  - *Tối ưu Partition & Index dựa trên số đo thực tế.* Trên SQL Server 2022 Developer, nhóm chốt phân vùng tháng `CHECK_IN` (`15` phân vùng `RANGE RIGHT`) và bộ *6 Nonclustered Index* (`I1`–`I6`, tổng `~301 MB`) sau khi chủ động loại bỏ các ứng viên gây *write penalty* hoặc làm chậm kế hoạch thực thi.
  - *Ứng dụng demo mức ứng dụng.* Xây dựng và hợp nhất hoàn chỉnh ứng dụng web Node.js + Express (`api/`) và React + Vite (`web/`, bảng màu *Jade Pebble Morning*) kết nối song song hai CSDL (`FitLifeHub` Baseline và `FitLifeHubPartitioned` Tuned), đo thời gian thực thi SQL thực tế đến từng mili-giây (`ms`), hoàn thiện cả 4 phân hệ vận hành (`FL-20`–`FL-23`) cùng Phòng Đo Hiệu Năng trên `master`.

== Ghi chú sử dụng LLMs của nhóm trong cả hai giai đoạn
- Trong giai đoạn 1 và giai đoạn 2, nhóm đã sử dụng các LLMs (Gemini, Claude, ChatGPT) để hỗ trợ:
  - Giai đoạn 1: sinh tài liệu gợi ý nghiệp vụ, gợi ý thiết kế ERD và lược đồ quan hệ, rà soát câu từ và định dạng báo cáo.
  - Giai đoạn 2: hỗ trợ viết khung script sinh dữ liệu Python (`data-gen/generate.py`), rà soát cú pháp T-SQL/thứ tự khóa chống deadlock trong các Stored Procedures, sinh script đo `STATISTICS IO/TIME` tự động, hỗ trợ thiết kế giao diện React + Express demo và biên tập báo cáo Typst.
- Toàn bộ kết quả đo hiệu năng (`ms`, `logical reads`, `Actual Partition Count`, file `.sqlplan`) và kết quả kiểm thử đồng thời trong báo cáo đều được *chạy trực tiếp trên SQL Server 2022 Developer* từ dữ liệu thật của nhóm, không sử dụng số liệu ước đoán thay cho số đo thực nghiệm.
- Riêng các giả định quy mô tải ban đầu ở giai đoạn 1 (do khó tiếp cận số liệu vận hành thực tế của chuỗi phòng tập lớn) được giữ nguyên làm cơ sở xây dựng bộ sinh `benchmark` và kiểm thử tải ở giai đoạn 2.
#pagebreak()

// Mục 2 (bản tái cấu trúc theo toàn hệ thống). Không bao gồm ER/RM.
// Bảng tần suất gộp một bảng duy nhất, nhóm theo quy trình.

#let freq(..groups) = table(
	columns: (1.3fr, 2.7fr, 1.7fr, auto),
	align: (left, left, left, center),
	table.header([*Chức năng*], [*Mô tả*], [*Tần suất*], [*Mức độ*]),
	..groups.pos().map(g => (
		table.cell(colspan: 4, fill: luma(235))[*#g.at(0)*],
		..g.at(1).flatten(),
	)).flatten(),
)

= Mô tả quy trình nghiệp vụ

== Tổng quan hệ thống

- FitLife Hub gồm 12 chi nhánh tại các thành phố lớn, dùng chung một cơ sở dữ liệu trung tâm. Mỗi chi nhánh cung cấp phòng tập (Gym / Yoga / GroupX), dịch vụ HLV cá nhân (PT 1-1), Spa / Sauna và cửa hàng bán thực phẩm bổ sung, phụ kiện.
- Các đối tượng tham gia: *hội viên*; *lễ tân* và *nhân viên bán hàng* (lập hóa đơn, đăng ký hội viên); *PT* (dạy buổi 1-1); *Quản lý chi nhánh* (tồn kho, hủy hóa đơn, thông tin chi nhánh mình); *Ban giám đốc* (vai trò tài khoản ở mức ứng dụng, không phải nhân viên thuộc một chi nhánh nên không lưu trong NHAN_VIEN).
- Chuỗi nghiệp vụ chính: hội viên đăng ký, được lập hóa đơn mua gói hoặc sản phẩm, thanh toán; thanh toán cấp gói đã mua; hội viên dùng gói qua check-in (Gym / Yoga / GroupX / Spa) hoặc đặt lịch PT; mọi giao dịch cập nhật điểm, chi tiêu, tồn kho và doanh thu; báo cáo đọc từ dữ liệu lưu sẵn.
- Các lượt tra cứu, kiểm tra và báo cáo được nhắc ở nhiều quy trình có thể thuộc cùng một thao tác; không cộng cơ học các tần suất này thành số giao dịch độc lập.

*Giả định quy mô làm cơ sở cho các tần suất.* Các số dưới đây là ước lượng của nhóm (xem mục ghi chú sử dụng LLMs), dùng để suy ra tần suất ở bảng cuối mục này và để xây dựng tải thử nghiệm.

#table(
	columns: (2fr, 1.2fr, 3fr),
	align: left,
	table.header([*Đại lượng*], [*Giá trị*], [*Nguồn / ghi chú*]),
	[Số chi nhánh], [12], [Theo đề bài.],
	[Số hội viên toàn hệ thống], [60.000], [Theo lượt quét xét hạng hằng đêm.],
	[Lượt check-in mỗi ngày], [20.000], [Khoảng 1.700 lượt/chi nhánh/ngày; trên 10.000 lượt trong 3 giờ cao điểm 17:00 - 20:00 (theo đề bài).],
	[Lịch sử check-in tăng], [Trên 300.000 dòng/tháng], [Theo đề bài; ước lượng của nhóm cao hơn (khoảng 600.000 dòng/tháng từ 20.000 lượt/ngày).],
	[Hóa đơn mỗi ngày], [1.500], [3.000 dòng; 1.350 hóa đơn có hội viên; 1% bị hủy sau thanh toán.],
	[Lịch hẹn PT mỗi ngày], [300 - 500], [Đặt, tra cứu và cập nhật trạng thái.],
)

== Dữ liệu nền

=== Hồ sơ hội viên

- Hồ sơ hội viên dùng chung cho 12 chi nhánh. Một hội viên có thể mua nhiều gói và sử dụng dịch vụ tại nhiều chi nhánh, tùy phạm vi của gói đã mua.
- Mỗi hội viên có mã hội viên, họ tên, số điện thoại, email, CCCD, giới tính, ngày sinh, ngày đăng ký và trạng thái (đang hoạt động / bị khóa / ngừng sử dụng). Hệ thống cũng lưu sẵn điểm hiện có, hạng hội viên và tổng chi tiêu 12 tháng gần nhất cho chương trình thân thiết.
- Hội viên đã có hóa đơn, gói đã mua hoặc lượt check-in thì không bị xóa; chỉ chuyển sang trạng thái bị khóa hoặc ngừng sử dụng.
- Ràng buộc: mã hội viên là duy nhất; CCCD không được trùng (nếu có); số điện thoại và email phải đúng định dạng (ví dụ số điện thoại bắt đầu bằng 0 hoặc +84, email có đủ phần tên miền); ngày sinh không được sau ngày hiện tại, ngày đăng ký không nằm trong tương lai; hội viên bị khóa hoặc ngừng sử dụng không được check-in và không được mua gói mới; cập nhật hồ sơ không làm thay đổi hóa đơn, gói đã mua, lịch sử điểm hoặc lịch sử check-in.

=== Chương trình thân thiết

- Chương trình có ba hạng: Silver, Gold, Platinum. Mỗi hội viên thuộc đúng một hạng, mặc định là Silver. Hạng được xét theo tổng chi tiêu trong 12 tháng gần nhất, tính trượt theo ngày (ví dụ ngày 26/10/2026 tính từ 27/10/2025 đến hết 26/10/2026).
- Ngưỡng hạng và ưu đãi do nhóm đề xuất: Silver dưới 20 triệu đồng, giảm giá sản phẩm 0%; Gold từ 20 triệu đến dưới 50 triệu đồng, giảm 5%; Platinum từ 50 triệu đồng trở lên, giảm 10%. Ưu đãi theo hạng chỉ áp dụng cho dòng sản phẩm.
- Để việc thanh toán không bị chậm, hệ thống lưu sẵn điểm hiện có và tổng chi tiêu 12 tháng của từng hội viên, đồng thời tổng hợp chi tiêu của từng hội viên theo ngày (tổng thành tiền các hóa đơn đã thanh toán và chưa bị hủy, nhóm theo ngày thanh toán gốc).
- Mọi biến động điểm được ghi vào lịch sử điểm gồm: hội viên, hóa đơn liên quan (có thể để trống với điều chỉnh), loại giao dịch, số điểm (dương hoặc âm) và thời điểm. Các loại giao dịch điểm: tích điểm, dùng điểm, hoàn do hủy, trừ do hủy, điều chỉnh. Mỗi giao dịch điểm chỉ được ghi một lần, kể cả khi hệ thống nhận được yêu cầu lặp.
- Tích điểm: khi hóa đơn của hội viên được thanh toán thành công, điểm cộng bằng phần nguyên của thành tiền sau giảm chia cho 100.000 (ví dụ 1.250.000 đồng được 12 điểm). Mỗi hóa đơn chỉ được tích điểm một lần.
- Dùng điểm (giả định của nhóm: 1 điểm bằng 1.000 đồng giảm giá): số điểm dùng không vượt số điểm hội viên đang có trước khi cộng điểm của chính hóa đơn này; giá trị giảm không vượt 50% tổng tiền và không vượt số tiền còn lại sau ưu đãi hạng. Điểm chỉ bị trừ khi thanh toán thành công, và hai quầy không thể cùng dùng một số điểm của một hội viên.
- Ràng buộc: điểm hiện có không âm và luôn bằng tổng các biến động điểm trong lịch sử điểm của hội viên; tổng chi tiêu 12 tháng phải đối chiếu được với các hóa đơn gốc.

=== Danh mục gói và dịch vụ

- Hệ thống tách *danh mục gói* (các gói đang bán) khỏi *gói hội viên đã mua*, để một gói được bán cho nhiều hội viên ở nhiều thời điểm.
- Danh mục dịch vụ gồm Gym, Yoga, GroupX, PT 1-1, Spa/Sauna. Mỗi gói thuộc đúng một dịch vụ; loại gói (Gym / Yoga / GroupX / PT 1-1 / Spa) chính là dịch vụ của gói.
- Mỗi gói trong danh mục có mã gói, dịch vụ, tên gói, thời hạn (3, 6 hoặc 12 tháng), số buổi, giá tiền và trạng thái (đang bán / ngừng bán).
- Số buổi là tổng số lượt sử dụng: gói PT 1-1 có số buổi là số nguyên dương; vé Spa lẻ có đúng 1 lượt; gói không giới hạn lượt thì không có số buổi. Vé Spa lẻ có thời hạn sử dụng 3 tháng kể từ ngày thanh toán.
- Mỗi gói đã mua ghi nhận: gói được mua, hóa đơn và dòng hóa đơn phát sinh, chi nhánh áp dụng (để trống nếu dùng được toàn hệ thống), ngày kích hoạt (để trống đến lần sử dụng đầu tiên), ngày hết hạn (để trống đến khi kích hoạt, trừ vé Spa lẻ), số buổi còn lại và trạng thái (chưa kích hoạt / đang hiệu lực / hết hạn / đã hủy). Hội viên sở hữu gói được xác định từ hóa đơn phát sinh.
- Mua thêm hoặc gia hạn không có thao tác riêng: mỗi lần mua tạo một gói đã mua mới, các lần mua được giữ riêng biệt để biết hội viên có quyền sử dụng gì tại từng thời điểm. Nhiều gói cùng loại được phép chồng thời gian.
- Quyền sử dụng gói được kiểm tra theo hội viên sở hữu (xác định từ hóa đơn), thời hạn, phạm vi chi nhánh và dịch vụ chi nhánh cung cấp.
- Cổng quét chỉ gán các dịch vụ phòng tập (Gym, Yoga, GroupX, Spa/Sauna). Gói PT 1-1 không cấp quyền qua cổng; quyền dùng gói PT được kiểm tra khi đặt lịch.
- Ràng buộc:
	- Mỗi gói đã mua phát sinh từ đúng 1 dòng gói đã thanh toán và thuộc về hội viên trên hóa đơn đó. Gói được mua phải khớp với gói trên dòng hóa đơn. Mỗi dòng gói chỉ có số lượng 1 và phát sinh tối đa 1 gói đã mua.
	- Giá tiền của gói phải lớn hơn 0; thời hạn chỉ là 3, 6 hoặc 12 tháng; số buổi là số nguyên dương với gói giới hạn lượt và để trống với gói không giới hạn lượt.
	- Với gói giới hạn lượt, số buổi còn lại từ 0 đến số buổi của gói; với gói không giới hạn lượt thì không có số buổi còn lại.
	- Hết buổi không có nghĩa là hết hạn theo thời gian. Gói PT hết buổi thì không đặt được lịch mới, nhưng các lịch đã đặt hợp lệ vẫn được thực hiện.
	- Đổi giá niêm yết không ảnh hưởng hóa đơn cũ. Gói đã bán thì không được sửa dịch vụ, loại gói, thời hạn hoặc số buổi; muốn thay đổi phải tạo gói mới. Gói đã được tham chiếu thì không bị xóa.
	- Gói ngừng bán không thêm được vào hóa đơn mới nhưng các gói đã mua vẫn giữ nguyên hiệu lực.

=== Sản phẩm và tồn kho

- Danh mục sản phẩm bán lẻ (whey protein, thực phẩm bổ sung, bình nước, thảm yoga, phụ kiện) dùng chung cho 12 chi nhánh.
- Mỗi sản phẩm có mã do hệ thống cấp, tên, loại, đơn vị tính, giá bán và trạng thái (đang bán / ngừng kinh doanh). Giá bán lớn hơn 0 và thống nhất toàn hệ thống.
- Số lượng tồn kho được quản lý riêng cho từng chi nhánh: mỗi sản phẩm tại mỗi chi nhánh có đúng một số lượng tồn, là số nguyên không âm. Khi thêm sản phẩm mới, hệ thống đặt số tồn bằng 0 tại tất cả chi nhánh đang hoạt động.
- Số tồn thay đổi do bốn việc: bán hàng (trừ khi hóa đơn được thanh toán thành công), hủy hóa đơn đã thanh toán (cộng lại đúng một lần), nhập hàng và kiểm kê. Nhập hàng và kiểm kê do Quản lý chi nhánh cập nhật trực tiếp cho chi nhánh mình. Mỗi tháng, nhân viên kiểm đếm hàng thực tế tại chi nhánh và báo cho Quản lý; Quản lý cập nhật số tồn theo số đã kiểm đếm.
- Đổi giá chỉ áp dụng cho hóa đơn lập sau đó; hóa đơn cũ giữ giá đã bán. Sản phẩm đã có trong hóa đơn không bị xóa; sản phẩm ngừng kinh doanh không thêm được vào hóa đơn mới nhưng vẫn xuất hiện trong lịch sử và báo cáo.
- Ràng buộc: khi bán, chỉ kiểm tra tồn tại chi nhánh lập hóa đơn, không dùng tồn của chi nhánh khác hay tồn tổng; việc kiểm tra đủ hàng và trừ tồn phải diễn ra liền nhau, để nhiều quầy bán cùng lúc không bán vượt số hàng hiện có, số tồn không bao giờ âm; sản phẩm bán lẻ không cấp quyền vào phòng tập.

=== Chi nhánh, dịch vụ và cổng quét

- Mỗi chi nhánh có mã, tên, địa chỉ, số điện thoại, giờ mở cửa, giờ đóng cửa, sức chứa (số hội viên tối đa có mặt cùng lúc), trạng thái và Quản lý (để trống khi chưa gán).
- Hệ thống có danh mục dịch vụ và cho biết chi nhánh nào cung cấp dịch vụ nào (ví dụ chi nhánh 1 có Gym, chi nhánh 2 có Gym và hồ bơi).
- Mỗi chi nhánh có các cổng quét. Mỗi cổng được định danh bằng mã chi nhánh và mã thiết bị, và được gán đúng một dịch vụ mà chi nhánh cung cấp. Dịch vụ của cổng quyết định loại gói được kiểm tra khi hội viên quét thẻ hoặc mã QR.
- Khai trương: Ban giám đốc tạo hồ sơ chi nhánh, gán Quản lý, và hệ thống đặt số tồn bằng 0 cho mọi sản phẩm đang kinh doanh tại chi nhánh mới. Quản lý chi nhánh cập nhật số điện thoại, giờ hoạt động và danh mục dịch vụ của chi nhánh mình; dữ liệu này được dùng ngay cho việc đặt lịch, mua gói và check-in.
- Chi nhánh tạm ngưng hoặc đóng cửa không nhận giao dịch mới (hóa đơn, check-in, lịch hẹn), nhưng toàn bộ lịch sử vẫn được giữ.
- Ràng buộc:
	- Mã chi nhánh là duy nhất; giờ mở cửa sớm hơn giờ đóng cửa; sức chứa là số nguyên lớn hơn 0.
	- Mỗi chi nhánh có tối đa một Quản lý; người đó phải có chức vụ Quản lý chi nhánh và đang công tác tại chính chi nhánh.
	- Cặp (MaCN, MaThietBi) là duy nhất. Cặp (MaCN, MaDV) của cổng phải thuộc danh sách dịch vụ chi nhánh cung cấp và không được là PT 1-1.
	- Không thay đổi chi nhánh hoặc dịch vụ của cổng đã có lịch sử check-in; khi thay đổi mục đích sử dụng, tạo định danh cổng mới để bảo toàn ý nghĩa lịch sử.
	- Chi nhánh đã phát sinh dữ liệu thì không bị xóa; chỉ đổi trạng thái.
	- Chỉ được chuyển chi nhánh sang tạm ngưng hoặc đóng cửa khi không còn gói đang hiệu lực áp dụng riêng cho chi nhánh đó (gói áp dụng toàn hệ thống không bị ảnh hưởng), và phải chuyển giao hoặc hủy các lịch PT đã đặt từ thời điểm đó trở đi.
	- Chỉ Ban giám đốc được thêm chi nhánh hoặc đổi trạng thái; Quản lý chỉ sửa thông tin liên lạc và danh mục dịch vụ của chi nhánh mình.

=== Nhân sự và lịch sử công tác

- Nhân sự gồm HLV (PT), lễ tân, Quản lý chi nhánh và nhân viên bán hàng.
- Mỗi nhân viên có mã nhân viên (dạng NV001, không mang tiền tố chức vụ), họ tên, số điện thoại, chức vụ, lương cơ bản (lớn hơn 0), chi nhánh hiện tại và trạng thái làm việc.
- Lịch sử công tác ghi từng đợt làm việc của nhân viên: nhân viên, chi nhánh, thời điểm bắt đầu và thời điểm kết thúc (để trống nếu đang công tác). Các đợt công tác của cùng một nhân viên không được chồng thời gian; mỗi đợt là khoảng nửa mở [bắt đầu, kết thúc). Tại một thời điểm, mỗi nhân viên làm tại đúng 1 chi nhánh. Quy tắc gán Quản lý được trình bày ở mục Chi nhánh, dịch vụ và cổng quét.

== Quy trình nghiệp vụ

=== Đăng ký và tra cứu hội viên

- Đăng ký: lễ tân nhập thông tin; hệ thống kiểm tra định dạng và trùng CCCD, cấp mã hội viên, đặt trạng thái đang hoạt động, hạng Silver, điểm 0 và chi tiêu 0.
- Tra cứu: nhân viên tìm hội viên theo mã, số điện thoại, email hoặc CCCD để bán gói, gia hạn, xem gói đang sở hữu và lịch sử sử dụng. Tra cứu khi lập hóa đơn hiển thị thêm hạng và điểm.
- Khóa / mở khóa hồ sơ do nhân viên có thẩm quyền thực hiện theo quy định vận hành.

=== Lập hóa đơn

- Lễ tân hoặc nhân viên bán hàng lập hóa đơn. Một hóa đơn có thể chứa cùng lúc dòng gói dịch vụ và dòng sản phẩm.
- Hóa đơn ghi chi nhánh lập, nhân viên lập, hội viên (để trống với khách vãng lai chỉ mua sản phẩm), ngày lập, trạng thái (chờ thanh toán / đã thanh toán / đã hủy), hình thức thanh toán (tiền mặt / VNPay / thẻ), ngày thanh toán, ngày hủy (chỉ có khi hóa đơn đã hủy), tổng tiền và giảm giá.
- Mỗi dòng hóa đơn là một gói hoặc một sản phẩm (không phải cả hai), kèm số lượng, đơn giá chốt tại thời điểm lập và số tiền giảm của dòng. Thành tiền của dòng bằng số lượng nhân đơn giá, trừ giảm giá của dòng (tính khi cần, không lưu).
- Hệ thống tự gán mã hóa đơn, ngày lập, nhân viên lập và chi nhánh. Nhân viên lập phải đang công tác tại chi nhánh đó theo lịch sử công tác.
- Hóa đơn có dòng gói bắt buộc phải có hội viên hợp lệ. Khách vãng lai chỉ được mua sản phẩm và không tích điểm.
- Với dòng sản phẩm, hệ thống kiểm tra sản phẩm còn kinh doanh và tồn đủ tại chi nhánh lập hóa đơn. Với dòng gói, hệ thống kiểm tra gói đang bán.
- Tổng tiền bằng tổng (số lượng nhân đơn giá) của các dòng; giảm giá của hóa đơn bằng tổng giảm giá các dòng; số tiền phải trả bằng tổng tiền trừ giảm giá. Giảm giá của hóa đơn từ 0 đến tổng tiền, và giảm giá của mỗi dòng từ 0 đến thành tiền trước giảm của dòng đó.
- Hạng và điểm được lấy từ dữ liệu đã lưu, không tính lại lịch sử tại quầy. Giảm giá do dùng điểm được chia cho các dòng theo tỷ lệ thành tiền của từng dòng sau ưu đãi hạng. Số tiền chia cho mỗi dòng làm tròn xuống đến đồng; phần dư cộng vào dòng cuối cùng còn đủ giá trị để giảm. Giảm giá của một dòng gồm giảm theo hạng và phần giảm do dùng điểm chia cho dòng đó; tổng giảm giá các dòng phải bằng giảm giá của hóa đơn.
- Hủy hóa đơn chờ thanh toán: hủy trực tiếp, không ảnh hưởng tồn kho và điểm.

=== Thanh toán

- Chọn một hình thức. Với tiền mặt, nhân viên nhập số tiền khách đưa. Với VNPay / thẻ, hệ thống chờ kết quả từ cổng thanh toán; nếu thất bại, hóa đơn vẫn ở trạng thái chờ thanh toán để chọn hình thức khác.
- Khi thanh toán thành công, các việc sau phải cùng hoàn tất hoặc cùng không xảy ra (một việc lỗi thì tất cả được hoàn lại):
	+ chuyển hóa đơn sang đã thanh toán, ghi hình thức và ngày thanh toán;
	+ kiểm tra lại và trừ tồn từng dòng sản phẩm;
	+ tạo gói đã mua cho từng dòng gói, ở trạng thái chưa kích hoạt: để trống ngày kích hoạt và ngày hết hạn (riêng vé Spa lẻ ghi ngay ngày hết hạn bằng ngày thanh toán cộng 3 tháng), đặt số buổi còn lại bằng số buổi của gói (gói không giới hạn lượt thì không có số buổi còn lại);
	+ ghi nhận điểm dùng và điểm tích, cập nhật điểm, tổng chi tiêu và chi tiêu theo ngày của hội viên; sau mỗi thanh toán chỉ cộng giá trị hóa đơn vừa thanh toán rồi so với ngưỡng để nâng hạng ngay nếu đủ, không tính lại toàn bộ hóa đơn lịch sử;
	+ cộng vào doanh thu ngày.
- Mỗi hóa đơn chỉ chuyển từ chờ thanh toán sang đã thanh toán một lần; nếu cổng thanh toán gửi lại kết quả thì hệ thống không xử lý lại.

=== Kích hoạt gói, check-in và check-out

*Kích hoạt gói.* Gói thường (Gym / Yoga / GroupX) được kích hoạt ở lần check-in thành công đầu tiên; gói PT 1-1 ở lần đặt lịch thành công đầu tiên; vé Spa lẻ ghi ngày kích hoạt ở lần check-in thành công (hạn dùng không đổi). Với gói thường và gói PT, ngày hết hạn bằng ngày kích hoạt cộng thời hạn của gói. Hoàn buổi PT không thay đổi các mốc đã ghi.

*Hiệu lực.* Khi đã có, ngày hết hạn phải sau ngày kích hoạt. Gói chưa kích hoạt (và chưa bị hủy, vé Spa lẻ chưa quá hạn) được phép dùng cho lần sử dụng đầu tiên. Gói đã kích hoạt còn hiệu lực về thời gian khi thời điểm xét nằm từ ngày kích hoạt đến trước ngày hết hạn (cận trên loại trừ) và gói chưa bị hủy.

*Check-in.*
- Mỗi lượt check-in ghi nhận: hội viên, chi nhánh, gói đã mua được dùng để xác thực, cửa hoặc thiết bị quét, giờ vào và giờ ra (để trống khi hội viên chưa check-out).
- Gói không giới hạn lượt chỉ được kiểm tra theo thời hạn và phạm vi chi nhánh; check-in không làm giảm số buổi.
- Vé Spa lẻ cho phép một lượt đến sử dụng Spa tại chi nhánh. Khi hội viên check-in bằng vé Spa, hệ thống kiểm tra vé còn hạn, còn lượt và chi nhánh có cung cấp Spa; việc ghi nhận check-in và trừ 1 lượt phải diễn ra cùng lúc. Hội viên vẫn được check-out sau khi lượt vé đã bị trừ.
- Khi check-in, hệ thống chỉ xét các gói còn hiệu lực, phù hợp chi nhánh và cấp quyền sử dụng dịch vụ tương ứng. Nếu nhiều gói cùng cấp quyền đó, ưu tiên gói không giới hạn lượt. Vé Spa lẻ chỉ được dùng và trừ lượt khi không có gói không giới hạn lượt hợp lệ cấp quyền sử dụng Spa; gói Gym, Yoga hoặc PT không cấp quyền Spa không thay thế vé Spa.
- Các bước:
	+ hội viên quét thẻ hoặc mã QR tại cửa;
	+ thiết bị gửi định danh hội viên, mã chi nhánh và mã thiết bị;
	+ hệ thống xác định hội viên, kiểm tra hội viên và chi nhánh đang hoạt động; tra cứu cổng theo (MaCN, MaThietBi) để xác định dịch vụ cần sử dụng; nếu không tìm thấy cổng thì từ chối;
	+ tìm gói thuộc hội viên, chưa kích hoạt hoặc còn hiệu lực, chưa bị hủy, phù hợp phạm vi chi nhánh và có dịch vụ trùng với dịch vụ của cổng; với vé Spa lẻ, vé phải còn lượt; nếu nhiều gói đáp ứng thì ưu tiên gói không giới hạn lượt;
	+ kiểm tra hội viên chưa có lượt vào nào chưa check-out;
	+ nếu hợp lệ thì ghi nhận lượt check-in với giờ ra để trống, kích hoạt gói nếu đây là lần dùng đầu tiên, và nếu dùng vé Spa lẻ thì trừ 1 lượt cùng lúc. Chỉ cho vào khi toàn bộ việc này thành công; nếu không hợp lệ hoặc có lỗi thì từ chối tại cửa.
- Yêu cầu về tải: giờ cao điểm 17:00 - 20:00 có trên 10.000 lượt hội viên quét thẻ/QR check-in đồng thời trên toàn hệ thống; việc kiểm tra quyền vào cần phản hồi dưới 50 ms; lịch sử check-in tăng trên 300.000 dòng mỗi tháng.

*Check-out và quên check-out.* Hệ thống tìm lượt check-in đang mở của hội viên và ghi giờ ra; nếu không có lượt đang mở thì báo lỗi. Hệ thống không kiểm tra lại hạn gói hoặc số lượt còn lại khi check-out. Hội viên quên check-out: nhân viên có thẩm quyền đóng lượt đang mở bất thường theo chính sách đã thống nhất.

*Ràng buộc.*
- Mỗi lượt check-in gắn với đúng 1 hội viên, 1 chi nhánh và 1 gói đã mua hợp lệ tại thời điểm vào; giờ ra không sớm hơn giờ vào.
- Mỗi hội viên có tối đa một lượt chưa check-out trên toàn hệ thống; quy tắc này cũng chặn việc quét trùng do thiết bị gửi lại.
- Việc kiểm tra quyền vào và ghi nhận lượt vào phải cùng thành công; nếu không ghi nhận được thì không cho vào.
- Yêu cầu bị từ chối không tạo lượt check-in. Lượt check-in đã hoàn tất không được xóa hoặc sửa tùy ý.
- Kiểm tra quyền vào cổng khác với kiểm tra quyền đặt lịch PT (đặt lịch PT còn phải kiểm tra số buổi và PT rảnh).

=== Lịch hẹn PT

- Mỗi lịch hẹn PT ghi nhận: hội viên, PT (là một nhân viên), chi nhánh, gói PT 1-1 bị trừ buổi, ngày giờ tập, trạng thái (đã đặt / đã hoàn thành / hủy), thời điểm hủy và điểm đánh giá. Điểm đánh giá từ 1 đến 5, có thể để trống nếu chưa đánh giá và chỉ nhập cho buổi đã hoàn thành.
- Khi đặt lịch, hệ thống kiểm tra quyền sử dụng gói theo các điều kiện chung ở mục Danh mục gói và dịch vụ; thời điểm xét hiệu lực là giờ tập. Gói phải thuộc loại PT 1-1 và còn buổi. Nếu đây là lần đặt thành công đầu tiên của gói thì ghi ngày kích hoạt bằng thời điểm đặt và tính ngày hết hạn từ mốc đó; giờ tập phải trước ngày hết hạn.
- PT phải đang công tác tại chi nhánh đặt vào thời điểm đó (đối chiếu lịch sử công tác).
- Mỗi ca PT 1-1 kéo dài đúng 60 phút, bắt đầu đúng đầu giờ, phải sau thời điểm đặt lịch và nằm trọn trong giờ hoạt động của chi nhánh (`[GioMoCua, GioDongCua]`). Một PT không được có hai lịch đã đặt trong cùng một khung giờ, kể cả khi hai hội viên đặt cùng lúc: chỉ một yêu cầu được chấp nhận, hội viên còn lại được thông báo khung giờ đã kín. Một hội viên cũng không được có hai lịch đã đặt trong cùng một khung giờ.
- Lịch mới mặc định ở trạng thái đã đặt và tạm trừ ngay 1 buổi của gói. Chỉ lịch đã đặt mới được chuyển sang đã hoàn thành hoặc hủy. Nếu hội viên hủy trước giờ tập 2 giờ, hệ thống ghi nhận thời điểm hủy và hoàn lại 1 buổi.
- Khi đã qua thời điểm kết thúc buổi tập (giờ tập cộng 60 phút), nhân viên chuyển lịch đã đặt sang đã hoàn thành nếu buổi tập đã diễn ra, hoặc hội viên vắng mặt nhưng PT đã có mặt và sẵn sàng dạy; các trường hợp này không hoàn buổi. Nếu buổi tập không thể diễn ra do PT hoặc chi nhánh, nhân viên chuyển lịch sang hủy và hoàn lại 1 buổi cho hội viên.
- Mọi lịch đã hoàn thành, kể cả trường hợp hội viên vắng mặt nêu trên, đều được tính vào số buổi dạy và hoa hồng của PT.

=== Hủy hóa đơn đã thanh toán

- Do Quản lý chi nhánh thực hiện trong vòng 7 ngày kể từ ngày thanh toán. Hóa đơn chuyển sang đã hủy, tồn kho được cộng lại đúng một lần, các gói chưa sử dụng bị hủy.
- Không cho hủy hóa đơn nếu có dòng gói đã phát sinh check-in hoặc buổi PT đã hoàn thành. Hóa đơn không bị xóa. Hệ thống đồng thời chuyển các lịch PT đã đặt (dùng gói thuộc hóa đơn này) sang hủy và hủy các gói tương ứng. Các dòng của hóa đơn bị loại khỏi báo cáo bán chạy.
- Điều chỉnh điểm và chi tiêu: hoàn lại điểm đã dùng và thu hồi điểm đã tích. Nếu sau khi hoàn điểm mà số điểm hiện có không đủ để thu hồi thì chỉ thu hồi tối đa bằng số điểm đang có; lịch sử điểm ghi đúng số điểm thực tế đã hoàn hoặc đã trừ. Đồng thời trừ thành tiền hóa đơn khỏi chi tiêu của ngày thanh toán gốc; nếu ngày đó vẫn thuộc kỳ 12 tháng hiện tại thì giảm tương ứng tổng chi tiêu 12 tháng. Hệ thống không hạ hạng ngay; việc hạ hạng (nếu có) để đợt xét hằng đêm xử lý.
- Doanh thu và số hóa đơn được ghi giảm vào ngày hủy, tại chi nhánh của hóa đơn gốc; số liệu ngày thanh toán gốc không bị sửa, nên doanh thu hoặc số hóa đơn của một ngày có thể âm.
- Toàn bộ thay đổi khi hủy phải cùng hoàn tất hoặc cùng không xảy ra.

=== Điều chuyển nhân sự và hoa hồng PT

- Điều chuyển sang chi nhánh mới (khác chi nhánh hiện tại): hệ thống tự đóng đợt công tác cũ, tạo đợt mới và cập nhật chi nhánh hiện tại. Với PT, trước khi điều chuyển từ ngày X phải kiểm tra còn lịch đã đặt tại chi nhánh cũ từ ngày X trở đi hay không; nếu có thì phải chuyển giao cho PT khác hoặc hủy lịch trước.
- Hoa hồng PT trong tháng chỉ tính trên các lịch đã hoàn thành trong tháng. Hoa hồng mỗi buổi bằng 30% thành tiền (sau giảm giá) của dòng gói PT chia cho tổng số buổi PT của gói tại thời điểm mua. Tổng thu nhập tháng của PT bằng lương cơ bản cộng tổng hoa hồng. Các chức vụ khác không có hoa hồng.
- Chi nhánh của buổi tập là MaCN ghi trên lịch hẹn. Khi đặt lịch, hệ thống đối chiếu giờ tập với các đợt công tác của PT để xác nhận PT đang công tác tại chi nhánh đó. Vì không cho điều chuyển PT khi còn lịch đã đặt tại chi nhánh cũ, MaCN của lịch không thay đổi về sau. Hoa hồng và doanh thu buổi dạy được tính về chi nhánh MaCN này; doanh thu bán gói tính cho chi nhánh lập hóa đơn.

=== Báo cáo thống kê

- Báo cáo gồm hai cấp.
- *Cấp chi nhánh*: doanh thu ngày / tháng / quý / năm; danh sách hội viên check-in theo khung giờ; số hội viên hiện diện theo giờ; gói và sản phẩm bán chạy; tồn kho; lịch sử tập và lịch hẹn của hội viên; hiệu suất HLV (số buổi dạy đã hoàn thành); hội viên sắp hết hạn hoặc lâu ngày chưa quay lại.
- *Cấp công ty*: doanh thu toàn hệ thống và so sánh giữa các chi nhánh; gói mang lại doanh thu cao nhất trong 6 tháng gần nhất; tỷ lệ phân bổ hạng Silver / Gold / Platinum; quản lý nhân sự toàn hệ thống (điều chuyển, lương, hoa hồng).
- *Doanh thu*: doanh thu được tổng hợp theo ngày cho từng chi nhánh, tách doanh thu gói và doanh thu sản phẩm (sau giảm giá) cùng số hóa đơn. Khi thanh toán, cộng vào ngày thanh toán; khi hủy, ghi giảm theo mục Hủy hóa đơn đã thanh toán. Báo cáo ngày, tháng, quý, năm đọc từ số liệu tổng hợp theo ngày, không quét lại toàn bộ hóa đơn.
- *Hội viên hiện diện*: tại thời điểm t, số hội viên hiện diện là số lượt check-in có giờ vào không sau t và (chưa check-out hoặc giờ ra sau t). Tỷ lệ lấp đầy tại t bằng số hội viên hiện diện chia cho sức chứa của chi nhánh. Báo cáo theo giờ lấy số liệu tại đầu mỗi giờ.
- *Hiệu suất HLV*: số buổi dạy đã hoàn thành và điểm đánh giá trung bình (bỏ qua các buổi chưa đánh giá).

== Quy tắc xuyên suốt

- *Giao dịch nguyên tử.* Thanh toán, hủy hóa đơn, check-in bằng vé Spa, đặt lịch PT và điều chuyển nhân sự cập nhật nhiều dữ liệu; các cập nhật trong một giao dịch phải cùng hoàn tất hoặc cùng không xảy ra.
- *Chống xử lý lặp.* Kết quả lặp từ cổng thanh toán không áp dụng lại; mỗi giao dịch điểm chỉ ghi một lần (nhận diện bằng mã yêu cầu); mỗi hóa đơn chỉ ghi vào số liệu tổng hợp một lần khi thanh toán và một lần khi hủy; yêu cầu hủy lặp không hoàn tồn hoặc đảo số liệu lần thứ hai; quét trùng do thiết bị gửi lại bị chặn bởi quy tắc một lượt đang mở.
- *Dữ liệu lưu sẵn và đối chiếu.* Điểm hiện có, chi tiêu 12 tháng, hạng, số buổi còn lại và các bảng tổng hợp theo ngày được lưu sẵn để phục vụ truy vấn nhanh và được cập nhật cùng giao dịch nguồn. Mỗi đêm, ngoài giờ cao điểm, hệ thống xét lại hạng (tính lại chi tiêu 12 tháng từ số liệu theo ngày, hạ hạng nếu không còn đủ; hệ thống không hạ hạng ngay lúc thanh toán) và cuối ngày đối chiếu số liệu tổng hợp với hóa đơn gốc.
- *Khoảng thời gian nửa mở.* Mốc hết hạn của gói và các đợt công tác là cận trên loại trừ.
- *Giữ lịch sử.* Hội viên, hóa đơn, gói đã mua, lượt check-in, sản phẩm, chi nhánh và cổng quét đã phát sinh dữ liệu không bị xóa; chỉ đổi trạng thái. Giá, thời hạn, số buổi đã chốt trên hóa đơn không đổi theo danh mục.

== Bảng tần suất chức năng

#freq(
	("Hội viên và chương trình thân thiết", (
		("Đăng ký hội viên", "Kiểm tra dữ liệu, phát hiện trùng CCCD, tạo hồ sơ mới.", "50 - 100 lần/ngày (toàn hệ thống)", "Trung bình"),
		("Tra cứu hội viên", "Tìm theo mã, số điện thoại, email, CCCD (gồm tra cứu khi lập hóa đơn).", "1.400 - 2.000 lần/ngày; cao điểm 190 lần/giờ", "Cao"),
		("Xem chi tiết hồ sơ", "Hiển thị thông tin hội viên, hạng, điểm và các gói đang sở hữu.", "500 - 1.000 lần/ngày", "Cao"),
		("Cập nhật thông tin hội viên", "Sửa thông tin liên hệ, thông tin cá nhân.", "50 - 100 lần/ngày", "Trung bình"),
		("Khóa / mở khóa hồ sơ", "Đổi trạng thái hội viên theo quy định vận hành.", "5 - 20 lần/ngày", "Thấp"),
		("Thống kê hội viên theo trạng thái", "Đếm hội viên hoạt động, bị khóa, ngừng sử dụng.", "1 - 2 lần/ngày/chi nhánh", "Thấp"),
		("Tích điểm", "Tính điểm từ thành tiền; ghi lịch sử, cộng điểm và chi tiêu.", "1.350 lần/ngày", "Cao"),
		("Kiểm tra nâng hạng sau thanh toán", "So tổng chi tiêu đã lưu với ngưỡng, nâng hạng nếu đủ.", "1.350 lần kiểm tra/ngày; 20 lần nâng hạng thực sự", "Cao"),
		("Tra cứu điểm và hạng", "Xem điểm hiện có, hạng, lịch sử điểm.", "1.000 lần/ngày", "Cao"),
		("Sử dụng điểm thưởng", "Quy đổi điểm thành giảm giá; chỉ trừ khi thanh toán thành công.", "100 lần/ngày", "Trung bình"),
		("Xét lại hạng định kỳ", "Tính lại chi tiêu 12 tháng từ số liệu tổng hợp theo ngày, hạ hạng nếu không đủ.", "1 lần/ngày; quét 60.000 hội viên", "Thấp"),
		("Thống kê phân bổ hạng", "Số lượng, tỷ lệ Silver / Gold / Platinum toàn hệ thống.", "3 lần/tuần", "Thấp"),
	)),
	("Gói dịch vụ", (
		("Tra cứu danh sách gói", "Xem gói theo loại, giá, thời hạn và giới hạn lượt.", "500 - 1.000 lần/ngày", "Cao"),
		("Xem chi tiết gói", "Xem giá, thời hạn, số buổi hoặc lượt sử dụng.", "300 - 600 lần/ngày", "Cao"),
		("Tạo gói đã mua sau thanh toán", "Tạo gói đã mua cho từng dòng gói của hóa đơn, gồm mua thêm / gia hạn.", "1.000 dòng gói/ngày", "Cao"),
		("Tra cứu hạn và số buổi còn lại", "Xem ngày hết hạn và số buổi còn lại; hiển thị là không giới hạn với gói không giới hạn lượt.", "500 - 1.000 lần/ngày", "Cao"),
		("Cập nhật danh mục gói", "Thêm gói mới, sửa tên / giá; chỉ sửa thời hạn và số buổi khi gói chưa được bán.", "2 - 10 lần/tháng", "Thấp"),
		("Thống kê gói sắp hết hạn", "Danh sách hội viên có gói sắp hết hạn theo chi nhánh.", "1 lần/ngày/chi nhánh", "Thấp"),
	)),
	("Check-in và check-out", (
		("Check-in / xác thực quyền vào", "Quét thẻ / QR, kiểm tra gói (hạn, phạm vi chi nhánh, lượt còn lại), ghi nhận lượt vào; vé Spa bị trừ lượt khi check-in thành công.", "Trên 10.000 lần/3 giờ cao điểm; 20.000 lần/ngày", "Cao"),
		("Check-out", "Ghi giờ ra cho lượt đang mở.", "Trên 10.000 lần/3 giờ cao điểm; 20.000 lần/ngày", "Cao"),
		("Tra cứu lượt check-in đang mở", "Xác định hội viên đang trong phòng tập, hỗ trợ check-out và chống quét trùng.", "20.000 - 40.000 lần/ngày", "Cao"),
		("Tra cứu lịch sử check-in của hội viên", "Xem lượt vào / ra theo khoảng ngày và chi nhánh.", "100 - 300 lần/ngày", "Trung bình"),
		("Danh sách hội viên check-in trong ngày", "Theo chi nhánh, khung giờ.", "3 - 5 lần/ngày/chi nhánh", "Trung bình"),
		("Danh sách hội viên đang tập", "Các lượt chưa có giờ ra tại chi nhánh.", "10 - 20 lần/ngày/chi nhánh", "Trung bình"),
		("Báo cáo lượng hội viên theo giờ", "Đếm hội viên hiện diện theo khung giờ và chi nhánh.", "1 - 2 lần/ngày/chi nhánh", "Trung bình"),
		("Tra cứu hội viên lâu ngày chưa quay lại", "Hội viên không có check-in trong một khoảng thời gian.", "1 lần/ngày hoặc 1 lần/tuần/chi nhánh", "Thấp"),
		("Đóng lượt check-in quên check-out", "Nhân viên ghi giờ ra cho lượt đang mở bất thường.", "5 - 20 lần/ngày (giả định)", "Thấp"),
	)),
	("Lịch hẹn PT", (
		("Đặt lịch hẹn", "Hội viên đặt lịch với PT, kiểm tra trùng lịch và gói PT (KB3.1).", "300 - 500 lần/ngày", "Cao"),
		("Tra cứu lịch hẹn", "Tra cứu khi hội viên đến tập 1-1 theo chi nhánh, PT hoặc hội viên (PT-TVP2).", "300 - 500 lần/ngày", "Cao"),
		("Cập nhật trạng thái / hủy lịch hẹn", "Chuyển sang đã hoàn thành (ghi nhận buổi dạy) hoặc hủy (hoàn buổi) (KB3.2).", "300 - 500 lần/ngày", "Cao"),
		("Chuyển giao lịch hẹn PT", "Chuyển lịch đã đặt sang HLV khác cùng chi nhánh khi điều chuyển hoặc nghỉ việc, không trừ thêm buổi (KB3.3*).", "50 - 80 lần/tháng", "Thấp"),
		("Đánh giá buổi tập", "Hội viên chấm điểm từ 1 đến 5 cho buổi đã hoàn thành (PT-TVP3).", "100 - 300 lần/ngày (giả định)", "Trung bình"),
		("Lịch sử lịch hẹn", "Lịch hẹn của hội viên và PT, xem đã hoàn thành chưa (PT-TVP2).", "1 - 2 lần/ngày/quản lý", "Trung bình"),
	)),
	("Sản phẩm và tồn kho", (
		("Tra cứu sản phẩm", "Tìm theo tên, loại; hiển thị giá và tồn tại chi nhánh hiện tại.", "3.000 lần/ngày; cao điểm 400 lần/giờ", "Cao"),
		("Kiểm tra tồn khi bán", "Kiểm tra sơ bộ lúc chọn hàng và kiểm tra lần cuối khi thanh toán.", "2.000 dòng sản phẩm/ngày; cao điểm 270 dòng/giờ", "Cao"),
		("Trừ tồn khi thanh toán", "Giảm số tồn theo từng dòng sản phẩm của hóa đơn.", "2.000 dòng/ngày; cao điểm 270 dòng/giờ", "Cao"),
		("Nhập hàng / cập nhật tồn", "Quản lý cộng số lượng nhập vào tồn chi nhánh.", "3 - 4 lần/ngày toàn hệ thống (60 dòng)", "Thấp"),
		("Kiểm kê và điều chỉnh tồn", "Đối chiếu số thực tế, Quản lý cập nhật lại số tồn.", "12 lần/tháng (1 lần/chi nhánh, 200 dòng/lần)", "Thấp"),
		("Báo cáo tồn kho", "Tồn hiện tại theo chi nhánh, loại sản phẩm.", "20 lần/ngày (chi nhánh); 5 lần/tuần (Ban giám đốc)", "Trung bình"),
		("Xem tồn một sản phẩm trên 12 chi nhánh", "Phục vụ cân đối hàng.", "5 lần/ngày", "Thấp"),
		("Thêm sản phẩm mới", "Tạo mã sản phẩm và đặt số tồn bằng 0 cho 12 chi nhánh.", "5 lần/tháng", "Thấp"),
		("Cập nhật thông tin / giá sản phẩm", "Sửa tên, loại, giá bán.", "10 lần/tháng", "Thấp"),
		("Ngừng kinh doanh sản phẩm", "Chuyển sang ngừng kinh doanh, không cho bán mới.", "2 lần/quý", "Thấp"),
	)),
	("Hóa đơn và thanh toán", (
		("Tra cứu hội viên khi lập hóa đơn", "Tìm theo số điện thoại, CCCD hoặc mã; hiển thị hạng và điểm (đã tính trong dòng Tra cứu hội viên).", "1.400 lần/ngày; cao điểm 190 lần/giờ", "Cao"),
		("Lập hóa đơn", "Tạo hóa đơn, thêm dòng gói / sản phẩm, tính tổng tiền, giảm giá.", "1.500 hóa đơn/ngày (3.000 dòng); cao điểm 200 hóa đơn/giờ", "Cao"),
		("Áp dụng ưu đãi hạng / dùng điểm", "Lấy tỷ lệ ưu đãi theo hạng, quy đổi điểm, tính lại thành tiền.", "1.350 lần/ngày (hóa đơn có hội viên)", "Cao"),
		("Thanh toán hóa đơn", "Đổi trạng thái, trừ tồn, tạo gói, cập nhật điểm, chi tiêu, hạng, doanh thu.", "1.500 lần/ngày; cao điểm 200 lần/giờ (3 - 4 lần/phút)", "Cao"),
		("In / xem lại hóa đơn", "Hiển thị hóa đơn và chi tiết.", "1.600 lần/ngày", "Cao"),
		("Tra cứu lịch sử mua hàng của hội viên", "Danh sách hóa đơn của hội viên, lọc theo thời gian.", "300 lần/ngày", "Trung bình"),
		("Tra cứu hóa đơn theo ngày / nhân viên / chi nhánh", "Đối soát cuối ca và kiểm tra giao dịch.", "60 lần/ngày", "Trung bình"),
		("Hủy hóa đơn chờ thanh toán", "Chuyển sang đã hủy, không ảnh hưởng tồn và điểm.", "30 hóa đơn/ngày", "Trung bình"),
		("Hủy hóa đơn đã thanh toán", "Hoàn tồn, hủy gói chưa dùng, điều chỉnh điểm, chi tiêu, doanh thu.", "15 lần/ngày (1% hóa đơn)", "Thấp"),
		("Thống kê gói / sản phẩm bán chạy", "Xếp hạng theo số lượng và doanh thu theo chi nhánh, kỳ.", "15 lần/ngày", "Thấp"),
	)),
	("Chi nhánh, dịch vụ và nhân sự", (
		("Tra cứu thông tin chi nhánh", "Danh sách chi nhánh đang hoạt động, giờ mở cửa, dịch vụ để chọn khi đặt lịch hoặc mua gói.", "5.000 lần/ngày (toàn hệ thống)", "Cao"),
		("Cập nhật thông tin chi nhánh / dịch vụ", "Sửa giờ hoạt động, số điện thoại, danh mục dịch vụ.", "1 - 2 lần/tháng/chi nhánh", "Thấp"),
		("Thêm chi nhánh / đổi trạng thái", "Khai trương, tạm ngưng, đóng cửa chi nhánh (giả định).", "1 - 2 lần/năm", "Thấp"),
		("Điều chuyển", "Cập nhật điều chuyển công tác và lưu lịch sử (KB4.2).", "5 - 10 lần/tháng", "Thấp"),
		("Cập nhật lương", "Cập nhật lương cơ bản (PT-TVP6a).", "10 - 20 lần/tháng", "Thấp"),
		("Tính hoa hồng", "Tổng hợp lịch đã hoàn thành theo PT và chi nhánh của lịch hẹn (KB4.1).", "1 lần/tháng", "Thấp"),
		("Tính lương", "Lương cơ bản cộng hoa hồng (KB4.1).", "1 lần/tháng", "Thấp"),
		("Tra cứu lịch sử công tác", "Chi nhánh trực thuộc trong quá khứ của nhân viên (PT-TVP4).", "10 - 15 lần/ngày", "Trung bình"),
		("Thống kê số buổi dạy của PT", "Tổng số buổi đã hoàn thành và điểm đánh giá trung bình (PT-TVP5).", "5 - 10 lần/ngày (hoặc cuối tháng)", "Trung bình"),
		("Tra cứu danh sách PT khả dụng theo chi nhánh", "PT đang làm tại chi nhánh để chọn khi đặt lịch (PT-TVP1).", "300 - 500 lần/ngày", "Cao"),
		("Thêm mới / cập nhật hồ sơ nhân viên", "Thêm nhân viên, cập nhật số điện thoại (PT-TVP6a); đổi chức vụ, trạng thái nghỉ việc (PT-TVP6b).", "10 - 20 lần/tháng", "Thấp"),
	)),
	("Báo cáo thống kê", (
		("Doanh thu chi nhánh", "Doanh thu ngày / tháng / quý / năm từ số liệu tổng hợp theo ngày.", "24 lượt/ngày (2 lượt/chi nhánh)", "Trung bình"),
		("Doanh thu toàn hệ thống", "Tổng hợp, so sánh giữa các chi nhánh cho Ban giám đốc.", "5 lượt/tuần", "Thấp"),
		("Đối chiếu doanh thu cuối ngày", "So số liệu tổng hợp theo ngày với hóa đơn gốc của từng chi nhánh, phát hiện chênh lệch.", "1 lần/ngày (12 chi nhánh, chạy ngoài giờ cao điểm)", "Thấp"),
		("Hội viên hiện diện theo khung giờ", "Đếm số hội viên có mặt theo giờ và chi nhánh (cùng quy trình với Báo cáo lượng hội viên theo giờ).", "1 - 2 lần/ngày/chi nhánh", "Trung bình"),
		("Gói dịch vụ doanh thu cao nhất 6 tháng", "Xếp hạng gói theo doanh thu trong 6 tháng gần nhất.", "1 lần/tháng", "Thấp"),
		("Hiệu suất HLV và hoa hồng", "Số buổi dạy hoàn thành và đánh giá trung bình (PT-TVP5); đối chiếu lịch sử công tác (KB4.3*) để tính hoa hồng (KB4.1).", "5 - 10 lần/ngày (PT-TVP5); 1 lần/tháng (KB4.1, KB4.3*)", "Trung bình"),
	)),
)

#page(margin: (x: 1.0cm, y: 1.5cm))[
  = Thiết kế mức quan niệm
  #v(0.4cm)
  #figure(
    image("ER.png", width: 100%, height: 22.8cm, fit: "contain", scaling: "smooth"),
    caption: [Mô hình ERD được đề xuất],
  )
]

== Các ràng buộc cần nhưng chưa có ở thiết kế quan niệm

ERD thể hiện các thực thể, mối liên kết và lực lượng tham gia. Các điều kiện về thời gian, trạng thái và tính nhất quán giữa nhiều thực thể được mô tả bổ sung dưới đây.

- *Chi nhánh, quản lý và cổng quét.* Người quản lý phải có chức vụ quản lý chi nhánh và đang công tác tại chi nhánh được giao. Mỗi cổng quét chỉ kiểm soát một dịch vụ mà chi nhánh có cung cấp. Dịch vụ PT 1-1 được xác thực qua lịch hẹn. Với cổng đã có lịch sử check-in, việc đổi dịch vụ phải dùng định danh cổng mới để giữ nguyên ý nghĩa của các lượt đã ghi.

- *Hóa đơn và quyền sử dụng gói.* Mỗi dòng hóa đơn ghi đúng một sản phẩm hoặc một gói dịch vụ. Hóa đơn có dòng gói phải gắn với hội viên. Mỗi dòng gói có số lượng bằng 1 và chỉ phát sinh một gói đã mua sau khi thanh toán thành công. Hội viên sở hữu và gói được cấp phải khớp với hóa đơn và dòng bán tương ứng.

- *Kích hoạt và hết hạn gói.* Thanh toán thành công cấp gói cho hội viên. Thời điểm kích hoạt được ghi khi gói được sử dụng lần đầu.
  - Với gói thường, hạn dùng tính từ thời điểm kích hoạt theo thời hạn của gói trong danh mục. Với vé Spa lẻ, hạn dùng là 3 tháng kể từ lúc thanh toán. Vé được ghi nhận lần sử dụng đầu tiên và trừ lượt khi check-in thành công.
  - Với gói PT 1-1, lần sử dụng đầu tiên là lần đặt lịch thành công đầu tiên. Hạn dùng tính từ thời điểm đặt lịch theo thời hạn của gói. Giờ tập phải trước mốc hết hạn. Nếu lịch bị hủy và được hoàn buổi, gói vẫn giữ nguyên mốc kích hoạt và hết hạn.

- *Check-in và check-out.* Hội viên và chi nhánh phải đang hoạt động. Gói dùng để vào cổng phải thuộc hội viên, đúng dịch vụ, đúng phạm vi chi nhánh và đáp ứng điều kiện về hạn dùng và số lượt còn lại. Mỗi hội viên có tối đa một lượt check-in chưa đóng trên toàn hệ thống. Thời điểm ra phải bằng hoặc sau thời điểm vào.

- *Lịch hẹn PT.* Mỗi ca kéo dài 60 phút và bắt đầu đúng đầu giờ. Một PT và một hội viên đều chỉ được có tối đa một lịch ở trạng thái đã đặt trong cùng khung giờ. PT phải công tác tại chi nhánh tổ chức vào giờ tập. Gói PT phải thuộc hội viên, còn buổi khi đặt và có hiệu lực vào giờ tập. Đặt lịch thành công trừ một buổi. Việc hoàn buổi khi hủy tuân theo thời điểm và lý do hủy trong đặc tả. Chỉ lịch đã hoàn thành mới được đánh giá.

- *Thanh toán và hủy hóa đơn.* Việc đổi trạng thái hóa đơn và các cập nhật phát sinh về tồn kho, gói, điểm, chi tiêu và doanh thu phải cùng hoàn tất. Tồn kho không được âm. Hóa đơn có gói đã phát sinh check-in hoặc lịch PT đã hoàn thành không được hủy. Nếu được hủy, các lịch PT còn ở trạng thái đã đặt dùng gói của hóa đơn phải được hủy cùng giao dịch.

- *Điểm, chi tiêu và doanh thu.* Điểm hiện có không âm và bằng tổng biến động điểm đã ghi nhận. Mỗi biến động điểm chỉ được ghi một lần. Khi hủy hóa đơn đã thanh toán, doanh thu được ghi giảm vào ngày hủy, còn chi tiêu dùng để xét hạng được điều chỉnh tại ngày thanh toán gốc.

- *Lịch sử công tác.* Các đợt công tác của cùng một nhân viên không được chồng thời gian. Chi nhánh công tác hiện tại phải khớp với đợt công tác đang mở. Khi điều chuyển PT, các lịch đã đặt tại chi nhánh cũ từ thời điểm điều chuyển trở đi phải được xử lý trước.

#page(margin: (x: 1.0cm, y: 1.2cm))[
  = Thiết kế mức luận lý
  == Lược đồ cơ sở dữ liệu quan hệ
  #v(0.15cm)
  #figure(
    image("RM.png", width: 100%, height: 23.6cm, fit: "contain", scaling: "smooth"),
    caption: [Lược đồ quan hệ được đề xuất],
  )
]

=== Khóa, tập phụ thuộc hàm, dạng chuẩn

Các phụ thuộc hàm (PTH) được xác định theo ý nghĩa nghiệp vụ của từng quan hệ. Ký hiệu $K arrow A$ biểu thị tập thuộc tính $K$ xác định duy nhất tập thuộc tính $A$. Các PTH tầm thường không được liệt kê. Cột "Dạng chuẩn" là dạng chuẩn cao nhất mà quan hệ đạt được, xét theo các PTH ở cột bên cạnh.

#table(
	columns: (auto, auto, 1fr, auto),
	inset: 5pt,
	align: left,
	table.header(
		[*Quan hệ*],
		[*Khóa chính*],
		[*Phụ thuộc hàm*],
		[*Dạng chuẩn*],
	),

	[CHI_NHANH],
	[MaCN],
	[MaCN -> TenCN, DiaChi, SDT, GioMoCua, GioDongCua, SucChua, TrangThai, MaNVQuanLy],
	[BCNF],

	[DICH_VU],
	[MaDV],
	[MaDV -> TenDV],
	[BCNF],

	[CHI_NHANH_DICH_VU],
	[(MaCN, MaDV)],
	[Không có],
	[BCNF],

	[CONG_QUET],
	[(MaCN, MaThietBi)],
	[(MaCN, MaThietBi) -> MaDV],
	[BCNF],

	[HOI_VIEN],
	[MaHV],
	[
		MaHV -> HoTen, SDT, Email, CCCD, GioiTinh, NgaySinh, NgayDangKy, TrangThai, DiemHienCo, HangHoiVien, ChiTieu12Thang.
		*(CCCD duy nhất có điều kiện khi khác NULL — không phải PTH toàn quan hệ.)*
	],
	[BCNF],

	[GOI_DICH_VU],
	[MaGoi],
	[MaGoi -> MaDV, TenGoi, ThoiHanThang, SoBuoi, GiaTien, TrangThai],
	[BCNF],

	[GOI_DA_MUA],
	[MaGoiDaMua],
	[
		MaGoiDaMua -> MaGoi, MaHD, MaDong, MaCNApDung, NgayKichHoat, NgayHetHan, SoBuoiConLai, TrangThai.

		(MaHD, MaDong) -> MaGoiDaMua.
	],
	[BCNF],

	[NHAN_VIEN],
	[MaNV],
	[MaNV -> HoTen, SDT, ChucVu, LuongCoBan, ChiNhanhHienTai, TrangThaiLamViec],
	[BCNF],

	[LICH_SU_CONG_TAC],
	[MaDot],
	[
		MaDot -> MaNV, MaCN, TuLuc, DenLuc.

		(MaNV, TuLuc) -> MaDot.
	],
	[BCNF],

	[CHECK_IN],
	[MaCheckIn],
	[
		MaCheckIn -> MaHV, MaCN, MaGoiDaMua, MaThietBi, ThoiGianVao, ThoiGianRa.

		MaGoiDaMua -> MaHV (qua GOI_DA_MUA và HOA_DON).
	],
	[2NF],

	[LICH_HEN_PT],
	[MaLichHen],
	[
		MaLichHen -> MaHV, MaPT, MaCN, MaGoiDaMua, NgayGioTap, TrangThai, ThoiDiemHuy, DanhGia.

		MaGoiDaMua -> MaHV (qua GOI_DA_MUA và HOA_DON).
	],
	[2NF],

	[SAN_PHAM],
	[MaSP],
	[MaSP -> TenSP, LoaiSP, DonViTinh, GiaBan, TrangThai],
	[BCNF],

	[TON_KHO],
	[(MaCN, MaSP)],
	[(MaCN, MaSP) -> SoLuongTon],
	[BCNF],

	[HOA_DON],
	[MaHD],
	[MaHD -> MaCN, MaNVLap, MaHV, NgayLap, TrangThai, HinhThucThanhToan, NgayThanhToan, NgayHuy, TongTien, GiamGia],
	[BCNF],

	[CHI_TIET_HOA_DON],
	[(MaHD, MaDong)],
	[
		(MaHD, MaDong) -> LoaiDong, MaSP, MaGoi, SoLuong, DonGiaChot, GiamGiaDong.

		(MaSP, MaGoi) -> LoaiDong.
	],
	[2NF],

	[LICH_SU_DIEM],
	[MaGD],
	[
		MaGD -> MaHV, MaHD, Loai, SoDiem, ThoiDiem, MaYeuCau.

		MaYeuCau -> MaGD.
	],
	[BCNF],

	[TH_CHI_TIEU_NGAY],
	[(MaHV, Ngay)],
	[(MaHV, Ngay) -> TongChiTieuHopLe],
	[BCNF],

	[TH_DOANH_THU_NGAY],
	[(Ngay, MaCN)],
	[(Ngay, MaCN) -> DoanhThuSP, DoanhThuGoi, SoHoaDon],
	[BCNF],
)

*Khóa ứng viên và ràng buộc duy nhất*

- GOI_DA_MUA: (MaHD, MaDong) là khóa ứng viên bên cạnh MaGoiDaMua, vì hai thuộc tính này bắt buộc có giá trị và mỗi dòng hóa đơn phát sinh tối đa một gói đã mua.
- LICH_SU_DIEM: MaYeuCau là khóa ứng viên bên cạnh MaGD, vì được khai báo bắt buộc và duy nhất.
- LICH_SU_CONG_TAC: (MaNV, TuLuc) là khóa ứng viên, vì các đợt công tác của một nhân viên không chồng thời gian.
- CCCD của HOI_VIEN được phép để trống, nên chỉ duy nhất trên các giá trị khác NULL. MaNVQuanLy của CHI_NHANH cũng có thể trống nên không là khóa ứng viên.
- (MaPT, NgayGioTap) và (MaHV, NgayGioTap) của LICH_HEN_PT chỉ duy nhất trong các lịch ở trạng thái đã đặt. Đây là ràng buộc có điều kiện, không phải khóa ứng viên của toàn quan hệ.
- SDT, Email và tên gọi không được xem là khóa vì nghiệp vụ không quy định tính duy nhất.

=== Dạng chuẩn CSDL

*Kết luận:* toàn bộ lược đồ đạt 1NF và 2NF. Lược đồ đạt 3NF (và BCNF) ở mọi quan hệ, ngoại trừ CHECK_IN, LICH_HEN_PT và CHI_TIET_HOA_DON, là những nơi nhóm chủ động giữ dư thừa như giải thích bên dưới.

*Dạng chuẩn 1 (1NF).* Mọi thuộc tính chứa giá trị đơn, không có danh sách hay nhóm thuộc tính lặp, và mỗi bản ghi được định danh bằng khóa chính. Vì vậy tất cả quan hệ đạt 1NF.

*Dạng chuẩn 2 (2NF).* Theo tập phụ thuộc hàm đã xác định, không có thuộc tính không khóa nào phụ thuộc vào một tập con thực sự của khóa ứng viên. Điều này cũng đúng với hai khóa ứng viên ghép (`MaHD`, `MaDong`) của `GOI_DA_MUA` và (`MaNV`, `TuLuc`) của `LICH_SU_CONG_TAC`. Vì vậy, tất cả quan hệ đạt 2NF.

*Dạng chuẩn 3 (3NF) và BCNF.* Trong các quan hệ ở bảng trên được ghi BCNF, mọi vế trái của PTH đều là khóa hoặc siêu khóa. Ba quan hệ còn lại không đạt 3NF vì các lý do sau:

- *CHECK_IN và LICH_HEN_PT:* MaHV được xác định bởi MaGoiDaMua (qua GOI_DA_MUA và HOA_DON). Do đó tồn tại phụ thuộc bắc cầu MaCheckIn → MaGoiDaMua → MaHV (tương tự với MaLichHen). Nhóm giữ MaHV trong hai quan hệ này có chủ đích: tra cứu lịch sử theo hội viên và kiểm tra quyền vào cổng không phải nối qua HOA_DON và CHI_TIET_HOA_DON, phù hợp yêu cầu phản hồi dưới 50 ms. Tính nhất quán của MaHV được bảo đảm bởi hai lớp: thủ tục tạo bản ghi luôn đối chiếu MaHV trùng với hội viên trên hóa đơn phát sinh gói, và hóa đơn đã thanh toán (`RB17`/`RB18`) bất biến không cho phép đổi `HOA_DON.MaHV`, triệt tiêu bất thường cập nhật.
- *CHI_TIET_HOA_DON:* LoaiDong là thuộc tính phân biệt loại (*type discriminator*) được suy ra từ mẫu khác `NULL` của cặp `(MaSP, MaGoi)` theo ràng buộc XOR (dòng có `MaSP` là loại `SP`, dòng có `MaGoi` là loại `GOI`; kèm ràng buộc bộ `LoaiDong = 'GOI'` $arrow.r.double$ `SoLuong = 1`). Cột này được giữ để lọc dòng theo loại mà không cần kiểm tra `NULL`; ràng buộc `CHECK` bảo đảm nhất quán tuyệt đối.

*Các quan hệ đạt chuẩn dù có dữ liệu suy diễn.* Một số thuộc tính được tính từ quan hệ khác nhưng không tạo ra phụ thuộc hàm vi phạm trong chính quan hệ chứa nó:

- *HangHoiVien* không phụ thuộc hàm vào ChiTieu12Thang. Ngưỡng hạng là hằng số, nhưng hạng chỉ được nâng ngay khi thanh toán và chỉ được hạ trong đợt xét hằng đêm, nên hạng có thể tạm thời khác với hạng suy ra từ chi tiêu. Vì vậy HOI_VIEN đạt BCNF.
- *GOI_DA_MUA.MaGoi* lặp lại MaGoi của dòng hóa đơn tương ứng (MaHD, MaDong). Vì (MaHD, MaDong) là khóa ứng viên của GOI_DA_MUA nên không vi phạm BCNF; đây chỉ là dư thừa giữa hai quan hệ, được kiểm tra khi tạo gói đã mua.
- *GOI_DA_MUA không lưu MaHV.* Hội viên sở hữu gói được xác định từ HOA_DON, tránh phụ thuộc MaHD → MaHV trên khóa ứng viên (MaHD, MaDong). Tra cứu gói theo hội viên đi qua HOA_DON(MaHV) và GOI_DA_MUA(MaHD, MaDong); các chỉ mục tương ứng sẽ được đề xuất ở giai đoạn 2.
- *Loại gói* không lưu riêng trong GOI_DICH_VU mà chính là dịch vụ của gói (MaDV → DICH_VU.TenDV), nên không có phụ thuộc MaDV → LoaiGoi.

*Dữ liệu lưu sẵn và bảng tổng hợp.* Các thuộc tính DiemHienCo, ChiTieu12Thang, HangHoiVien, TongTien, GiamGia, SoBuoiConLai, NgayHetHan, NHAN_VIEN.ChiNhanhHienTai (suy ra từ đợt công tác đang mở), các bản sao MaHV, GOI_DA_MUA.MaGoi cùng hai bảng tổng hợp theo ngày (TH_CHI_TIEU_NGAY, TH_DOANH_THU_NGAY) được lưu để phục vụ truy vấn nhanh. Việc dữ liệu được tính từ quan hệ khác không làm quan hệ vi phạm dạng chuẩn, nhưng tạo yêu cầu đồng bộ. Các thao tác thanh toán, hủy hóa đơn, sử dụng hoặc hoàn điểm phải cập nhật dữ liệu gốc và dữ liệu lưu sẵn trong cùng một giao dịch, và có bước đối chiếu định kỳ để phát hiện sai lệch.

=== Ràng buộc: Bối cảnh, nội dung, bảng tầm ảnh hưởng

Mỗi ràng buộc có một mã để đối chiếu với quy trình nghiệp vụ và lược đồ quan hệ. Các cột *Thêm*, *Xóa* và *Sửa* ghi thao tác cần kiểm tra hoặc cập nhật để duy trì ràng buộc. Dấu “—” biểu thị ràng buộc đó không phụ thuộc trực tiếp vào thao tác tương ứng. Quan hệ có thể xuất hiện ở nhiều bảng khi một giao dịch tác động đến nhiều ràng buộc.

#let fitlife-impact(..rows) = table(
  columns: (1.23fr, 1fr, 1fr, 1.5fr),
  align: (left, left, left, left),
  inset: 4pt,
  table.header([*Quan hệ*], [*Thêm*], [*Xóa*], [*Sửa*]),
  ..rows.pos().flatten(),
)

==== Hội viên và chương trình thân thiết

#block(width: 100%, breakable: false)[
  *RB01. Hồ sơ hội viên*

  *Bối cảnh.* Đăng ký và cập nhật hồ sơ dùng chung cho 12 chi nhánh.

  *Nội dung.* `CCCD` có thể trống và phải duy nhất trên các hồ sơ đã nhập `CCCD`. SĐT và email phải đúng định dạng khi được nhập. Ngày sinh và ngày đăng ký không nằm trong tương lai. Hồ sơ mới mặc định hoạt động, hạng Silver, điểm và chi tiêu bằng 0.

  #fitlife-impact(
    ([`HOI_VIEN`], [Kiểm tra thông tin và gán mặc định.], [—], [`CCCD`, `SDT`, `Email`, `NgaySinh`, `NgayDangKy`.]),
  )
]

#block(width: 100%, breakable: false)[
  *RB02. Trạng thái và lưu giữ hồ sơ*

  *Bối cảnh.* Khóa, ngừng sử dụng hoặc xóa hồ sơ.

  *Nội dung.* Hội viên bị khóa hoặc ngừng sử dụng không được mua gói mới hoặc check-in. Hồ sơ đã có hóa đơn, gói đã mua hoặc lịch sử sử dụng được giữ lại. Cập nhật thông tin cá nhân không sửa dữ liệu lịch sử.

  #fitlife-impact(
    ([`HOI_VIEN`], [—], [Kiểm tra dữ liệu phát sinh trước khi xóa.], [`TrangThai` áp dụng cho giao dịch mới.]),
    ([`HOA_DON`, `CHI_TIET_HOA_DON`], [Kiểm tra hội viên khi lập hóa đơn có dòng gói hoặc thêm dòng gói.], [—], [Kiểm tra khi đổi hội viên hoặc loại dòng ở hóa đơn chờ.]),
    ([`GOI_DA_MUA`, `CHECK_IN`], [Kiểm tra trạng thái hội viên khi cấp gói hoặc ghi lượt vào.], [—], [—]),
  )
]

#block(width: 100%, breakable: false)[
  *RB03. Điểm thưởng và chống ghi trùng*

  *Bối cảnh.* Thanh toán, hủy hóa đơn hoặc điều chỉnh điểm.

  *Nội dung.* Mỗi biến động có `MaYeuCau` bắt buộc và duy nhất. Biến động gắn hóa đơn phải thuộc hội viên của hóa đơn. Điểm hiện có bằng tổng số điểm đã ghi và không âm. Mỗi hóa đơn được tích điểm một lần, lấy phần nguyên của thành tiền sau giảm chia 100.000. Khi hủy, hoàn điểm đã dùng trước, rồi thu hồi số điểm đã tích trong giới hạn số dư hiện có. Lịch sử ghi số điểm thực tế cộng hoặc trừ.

  #fitlife-impact(
    ([`LICH_SU_DIEM`], [Kiểm tra `MaYeuCau`, `MaHV`, `MaHD`, `Loai` và `SoDiem`.], [Giữ lịch sử biến động.], [Điều chỉnh bằng biến động mới.]),
    ([`HOI_VIEN`], [—], [—], [`DiemHienCo` cập nhật cùng giao dịch ghi lịch sử.]),
    ([`HOA_DON`], [—], [—], [`TrangThai` chuyển sang đã thanh toán hoặc đã hủy.]),
  )
]

#block(width: 100%, breakable: false)[
  *RB04. Sử dụng điểm*

  *Bối cảnh.* Hội viên dùng điểm để giảm giá lúc thanh toán.

  *Nội dung.* Mỗi điểm quy đổi 1.000 đồng. Số điểm dùng không vượt số dư trước khi tích điểm cho chính hóa đơn. Tiền giảm không vượt 50% `TongTien` và không vượt số tiền còn lại sau ưu đãi hạng. Việc kiểm tra số dư và trừ điểm thực hiện cùng giao dịch thanh toán.

  #fitlife-impact(
    ([`LICH_SU_DIEM`], [Ghi biến động dùng điểm khi thanh toán thành công.], [—], [—]),
    ([`HOI_VIEN`], [—], [—], [Kiểm tra và trừ `DiemHienCo`.]),
    ([`HOA_DON`, `CHI_TIET_HOA_DON`], [—], [—], [Chốt `GiamGia` và `GiamGiaDong` lúc thanh toán.]),
  )
]

#block(width: 100%, breakable: false)[
  *RB05. Chi tiêu và xét hạng*

  *Bối cảnh.* Thanh toán, hủy hóa đơn và xét hạng cuối ngày.

  *Nội dung.* Chi tiêu hợp lệ là thành tiền sau giảm của hóa đơn hội viên đã thanh toán và chưa bị hủy. Khi hủy, ghi giảm vào ngày thanh toán gốc. Hạng Silver dưới 20 triệu, Gold từ 20 đến dưới 50 triệu và Platinum từ 50 triệu đồng. Thanh toán có thể nâng hạng ngay. Hạ hạng được xử lý trong đợt xét hằng đêm theo cửa sổ 12 tháng.

  #fitlife-impact(
    ([`TH_CHI_TIEU_NGAY`], [Tạo dòng cho cặp hội viên và ngày thanh toán khi cần.], [—], [`TongChiTieuHopLe` tăng khi trả tiền, giảm tại ngày gốc khi hủy.]),
    ([`HOI_VIEN`], [Khởi tạo chi tiêu 0 và hạng Silver.], [—], [`ChiTieu12Thang`, `HangHoiVien` khi có giao dịch hoặc xét lại.]),
    ([`HOA_DON`], [—], [—], [`TrangThai`, `NgayThanhToan`, `GiamGia` ở giao dịch nguồn.]),
  )
]

==== Gói dịch vụ và check-in

#block(width: 100%, breakable: false)[
  *RB06. Miền giá trị và phiên bản danh mục gói*

  *Bối cảnh.* Thêm, cập nhật, ngừng bán hoặc xóa gói trong danh mục.

  *Nội dung.* `GiaTien` lớn hơn 0. `ThoiHanThang` thuộc 3, 6 hoặc 12 tháng. Gói PT có số buổi nguyên dương, vé Spa lẻ có một lượt và thời hạn 3 tháng, gói không giới hạn có `SoBuoi` để trống. Sau khi bán, thay đổi dịch vụ, thời hạn hoặc số buổi phải tạo mã gói mới. Ngừng bán chỉ chặn thêm dòng bán mới. Gói đã được tham chiếu phải được giữ lại.

  #fitlife-impact(
    ([`GOI_DICH_VU`], [Kiểm tra `MaDV`, `GiaTien`, `ThoiHanThang`, `SoBuoi`, `TrangThai`.], [Kiểm tra hóa đơn và gói đã mua đang tham chiếu.], [Kiểm tra lại miền giá trị và chặn sửa điều kiện gói đã bán.]),
    ([`CHI_TIET_HOA_DON`], [Kiểm tra `TrangThai` của gói trước khi thêm dòng.], [—], [Kiểm tra gói đang bán nếu đổi `MaGoi`.]),
  )
]

#block(width: 100%, breakable: false)[
  *RB07. Nguồn gốc và phạm vi gói đã mua*

  *Bối cảnh.* Cấp gói từ dòng bán đã thanh toán.

  *Nội dung.* Mỗi dòng gói số lượng 1 tạo đúng một gói khi thanh toán thành công. Cặp (`MaHD`, `MaDong`) bắt buộc và duy nhất trong `GOI_DA_MUA`. `MaGoi` khớp với dòng bán. Hội viên sở hữu là hội viên trên hóa đơn. `MaCNApDung` trống nghĩa là dùng tại các chi nhánh đủ điều kiện. Nếu có giá trị, chỉ dùng tại chi nhánh đó.

  #fitlife-impact(
    ([`GOI_DA_MUA`], [Kiểm tra hóa đơn, dòng gói, `MaGoi` và phạm vi.], [Giữ gói đã phát sinh, thực hiện hủy theo trạng thái.], [Các giá trị nguồn và phạm vi phải nhất quán.]),
    ([`CHI_TIET_HOA_DON`], [Dòng gói có `SoLuong` bằng 1.], [Chặn xóa dòng đã thanh toán.], [Giữ `MaGoi` và `SoLuong` đã chốt.]),
    ([`HOA_DON`], [—], [Giữ hóa đơn đã phát sinh.], [Thanh toán chỉ khi có hội viên hợp lệ với hóa đơn chứa gói.]),
  )
]

#block(width: 100%, breakable: false)[
  *RB08. Kích hoạt, hạn dùng và số lượt*

  *Bối cảnh.* Cấp gói, check-in lần đầu, đặt PT lần đầu hoặc hoàn buổi.

  *Nội dung.* Gói lấy số lượt ban đầu từ danh mục. Gói thường kích hoạt khi check-in thành công lần đầu, gói PT khi đặt lịch thành công lần đầu. Hạn của hai loại này bằng mốc kích hoạt cộng thời hạn danh mục. Vé Spa lẻ hết hạn sau 3 tháng kể từ ngày thanh toán và ghi mốc kích hoạt ở lần check-in thành công. Mốc hết hạn là cận trên loại trừ. Gói giới hạn có số lượt còn lại từ 0 đến số lượt ban đầu. Gói vô hạn để trống số lượt còn lại. Hết lượt chỉ chặn lượt sử dụng mới. Hoàn buổi PT giữ nguyên các mốc thời gian đã ghi.

  #fitlife-impact(
    ([`GOI_DA_MUA`], [Khởi tạo `SoBuoiConLai` và hạn vé Spa lẻ.], [—], [`NgayKichHoat`, `NgayHetHan`, `TrangThai`, `SoBuoiConLai`.]),
    ([`CHECK_IN`, `LICH_HEN_PT`], [Ghi nhận lần dùng hoặc đặt hợp lệ cùng giao dịch cập nhật gói.], [—], [Hủy lịch đủ điều kiện mới hoàn buổi.]),
  )
]

#block(width: 100%, breakable: false)[
  *RB09. Quyền vào cổng*

  *Bối cảnh.* Thiết bị gửi yêu cầu ghi nhận lượt vào.

  *Nội dung.* Tại thời điểm vào, hội viên và chi nhánh phải hoạt động. Cổng được nhận diện bằng (`MaCN`, `MaThietBi`). Gói phải thuộc hội viên, chưa bị hủy, đúng phạm vi, đúng dịch vụ của cổng và đủ lượt nếu có giới hạn. Gói đủ điều kiện kích hoạt lần đầu được xét tại bước này. Nếu cùng cấp quyền, ưu tiên gói không giới hạn trước vé Spa lẻ. Ghi lượt, kích hoạt nếu cần và trừ lượt Spa phải cùng thành công.

  #fitlife-impact(
    ([`CHECK_IN`], [Kiểm tra `MaHV`, `MaCN`, `MaThietBi`, `MaGoiDaMua`, `ThoiGianVao`.], [Giữ lượt đã phát sinh.], [Giữ thông tin nhận diện lượt vào sau khi ghi.]),
    ([`GOI_DA_MUA`], [—], [—], [Kích hoạt và trừ lượt Spa khi dùng thành công.]),
  )
]

#block(width: 100%, breakable: false)[
  *RB10. Lượt check-in đang mở*

  *Bối cảnh.* Quét vào, quét ra hoặc đóng lượt quên check-out.

  *Nội dung.* Mỗi hội viên có tối đa một lượt chưa có `ThoiGianRa` trên toàn hệ thống. Giờ ra không trước giờ vào. Check-out cần một lượt đang mở và được phép sau khi gói hết hiệu lực hoặc hết lượt. Nhân viên có thẩm quyền được đóng lượt bị bỏ quên.

  #fitlife-impact(
    ([`CHECK_IN`], [Kiểm tra trùng lượt đang mở theo `MaHV` và để `ThoiGianRa` trống.], [Giữ lượt đã ghi.], [Ghi `ThoiGianRa` hợp lệ cho lượt đang mở.]),
  )
]

==== Lịch hẹn PT

#block(width: 100%, breakable: false)[
  *RB11. Điều kiện đặt lịch PT*

  *Bối cảnh.* Tạo lịch hoặc chuyển giao lịch đã đặt cho PT khác.

  *Nội dung.* Hội viên trùng chủ sở hữu gói PT 1-1. Khi đặt mới, gói còn buổi, dùng được tại chi nhánh hoạt động có dịch vụ PT, và có hiệu lực tại giờ tập. Giờ tập phải sau thời điểm đặt lịch và ca tập 60 phút phải nằm trọn trong giờ hoạt động của chi nhánh (`[GioMoCua, GioDongCua]`). Với lần đặt đầu, tính hạn dự kiến từ thời điểm đặt để kiểm tra giờ tập. PT có chức vụ phù hợp và thuộc chi nhánh vào giờ tập theo lịch sử công tác. Đặt thành công ghi lịch và trừ một buổi trong cùng giao dịch.

  #fitlife-impact(
    ([`LICH_HEN_PT`], [Kiểm tra `MaHV`, `MaPT`, `MaCN`, `MaGoiDaMua`, `NgayGioTap`.], [—], [Kiểm tra lại `MaPT` khi chuyển giao.]),
    ([`GOI_DA_MUA`], [—], [—], [`SoBuoiConLai` và mốc kích hoạt khi đặt mới.]),
    ([`LICH_SU_CONG_TAC`, `NHAN_VIEN`], [—], [Kiểm tra lịch đã đặt bị ảnh hưởng nếu sửa lịch sử bằng cách xóa đợt.], [Kiểm tra lịch đã đặt khi đổi đợt công tác hoặc chức vụ PT.]),
  )
]

#block(width: 100%, breakable: false)[
  *RB12. Chống trùng lịch PT và hội viên*

  *Bối cảnh.* Đặt mới hoặc chuyển giao lịch.

  *Nội dung.* Ca bắt đầu đúng đầu giờ, kéo dài 60 phút. Trong các dòng đã đặt, cặp (`MaPT`, `NgayGioTap`) và cặp (`MaHV`, `NgayGioTap`) đều duy nhất. Hai yêu cầu tranh cùng ca chỉ có một yêu cầu thành công và giao dịch thất bại không bị trừ buổi.

  #fitlife-impact(
    ([`LICH_HEN_PT`], [Kiểm tra giờ bắt đầu và hai cặp duy nhất có điều kiện.], [—], [Kiểm tra lại ca khi đổi `MaPT` của lịch đang đặt.]),
    ([`GOI_DA_MUA`], [—], [—], [Chỉ trừ lượt khi đặt mới thành công.]),
  )
]

#block(width: 100%, breakable: false)[
  *RB13. Chuyển trạng thái lịch hẹn và đánh giá*

  *Bối cảnh.* Hủy, xác nhận kết quả hoặc đánh giá buổi PT.

  *Nội dung.* Lịch mới ở trạng thái đã đặt. Sau thời điểm kết thúc ca, xác nhận đã hoàn thành nếu buổi đã diễn ra hoặc PT đã sẵn sàng nhưng hội viên vắng mặt. Hủy ghi `ThoiDiemHuy`. Hoàn một buổi nếu hội viên hủy ít nhất 2 giờ trước ca hoặc buổi tập bị hủy do PT hoặc chi nhánh. Lịch đã hoàn thành hoặc đã hủy giữ trạng thái kết thúc. `DanhGia` được để trống hoặc là số nguyên 1 đến 5 trên lịch đã hoàn thành.

  #fitlife-impact(
    ([`LICH_HEN_PT`], [Khởi tạo đã đặt, `ThoiDiemHuy` và `DanhGia` để trống.], [Giữ lịch sử.], [Kiểm tra `TrangThai`, `ThoiDiemHuy`, `DanhGia`.]),
    ([`GOI_DA_MUA`], [—], [—], [Hoàn `SoBuoiConLai` một lần với lịch đủ điều kiện.]),
  )
]

==== Sản phẩm, tồn kho và hóa đơn

#block(width: 100%, breakable: false)[
  *RB14. Danh mục sản phẩm và tồn kho*

  *Bối cảnh.* Khai trương chi nhánh, thêm sản phẩm, nhập hàng, kiểm kê hoặc bán hàng.

  *Nội dung.* `GiaBan` lớn hơn 0. Mỗi cặp chi nhánh và sản phẩm được theo dõi có một dòng tồn, `SoLuongTon` nguyên và không âm. Thêm sản phẩm khởi tạo tồn 0 cho chi nhánh hoạt động. Khai trương khởi tạo tồn 0 cho sản phẩm đang kinh doanh. Khi thanh toán, kiểm tra và trừ tồn tại chi nhánh lập trong cùng giao dịch, kể cả nhiều dòng cùng mã sản phẩm. Ngừng kinh doanh chặn dòng bán mới và giữ lịch sử.

  #fitlife-impact(
    ([`SAN_PHAM`], [Kiểm tra `GiaBan`, `TrangThai` và khởi tạo tồn.], [Giữ sản phẩm đã tham chiếu.], [Kiểm tra `GiaBan`, `TrangThai`.]),
    ([`CHI_NHANH`], [Khai trương và khởi tạo tồn.], [—], [—]),
    ([`TON_KHO`], [Kiểm tra khóa ghép và `SoLuongTon`.], [—], [Kiểm tra `SoLuongTon` khi nhập, kiểm kê, bán hoặc hoàn tồn.]),
    ([`CHI_TIET_HOA_DON`], [Kiểm tra sản phẩm kinh doanh và tồn tại chi nhánh.], [—], [Kiểm tra khi đổi `MaSP` hoặc `SoLuong` trước thanh toán.]),
  )
]

#block(width: 100%, breakable: false)[
  *RB15. Nội dung dòng bán và giá chốt*

  *Bối cảnh.* Thêm hoặc sửa dòng trong hóa đơn chờ thanh toán.

  *Nội dung.* Mỗi dòng có đúng một trong `MaSP` và `MaGoi`. `LoaiDong` tương ứng với mã có giá trị. `SoLuong` là số nguyên dương và bằng 1 với dòng gói. `DonGiaChot` lấy tại lúc lập hóa đơn. `GiamGiaDong` nằm từ 0 đến `SoLuong` nhân `DonGiaChot`. Từ khi thanh toán thành công, giữ các giá trị chốt khi giá danh mục thay đổi hoặc khi hủy.

  #fitlife-impact(
    ([`CHI_TIET_HOA_DON`], [Kiểm tra loại dòng, mã mặt hàng, số lượng, đơn giá và giảm giá.], [Chỉ chỉnh sửa danh sách dòng khi còn chờ thanh toán.], [Kiểm tra các cột dòng bán khi hóa đơn còn chờ.]),
    ([`GOI_DICH_VU`, `SAN_PHAM`], [—], [—], [Đổi giá niêm yết áp dụng cho hóa đơn lập sau đó.]),
  )
]

#block(width: 100%, breakable: false)[
  *RB16. Lập hóa đơn và tính tổng tiền*

  *Bối cảnh.* Lập hóa đơn ở chi nhánh hoặc sửa hóa đơn đang chờ.

  *Nội dung.* Nhân viên lập phải đang công tác tại chi nhánh vào thời điểm lập. Khách vãng lai chỉ mua sản phẩm. `TongTien` bằng tổng `SoLuong` nhân `DonGiaChot` của các dòng. `GiamGia` bằng tổng `GiamGiaDong`. Ưu đãi hạng chỉ áp dụng cho sản phẩm. Tiền giảm do điểm được phân bổ theo tỷ lệ thành tiền sau ưu đãi hạng, làm tròn xuống đến đồng và điều chỉnh phần dư ở dòng còn đủ giá trị giảm.

  #fitlife-impact(
    ([`HOA_DON`], [Kiểm tra `MaCN`, `MaNVLap`, `NgayLap` và trạng thái chờ.], [Giữ lịch sử hóa đơn.], [Đồng bộ `TongTien`, `GiamGia` và kiểm tra `MaHV` nếu hóa đơn có gói.]),
    ([`CHI_TIET_HOA_DON`], [Tính lại tổng và giảm giá khi thêm dòng.], [Tính lại khi bỏ dòng khỏi hóa đơn chờ.], [Tính lại khi sửa dòng hoặc phân bổ giảm giá.]),
  )
]

#block(width: 100%, breakable: false)[
  *RB17. Thanh toán hóa đơn*

  *Bối cảnh.* Xử lý thanh toán và phản hồi lặp từ cổng thanh toán.

  *Nội dung.* Hóa đơn chỉ thanh toán thành công một lần từ trạng thái chờ. Hình thức là tiền mặt, VNPay hoặc thẻ. `NgayThanhToan` không trước `NgayLap`. Đổi trạng thái, trừ tồn, cấp gói, cập nhật điểm, chi tiêu và doanh thu thuộc cùng một giao dịch CSDL. Phản hồi lặp không áp dụng các cập nhật lần nữa.

  #fitlife-impact(
    ([`HOA_DON`], [—], [—], [`TrangThai`, `HinhThucThanhToan`, `NgayThanhToan`.]),
    ([`TON_KHO`, `HOI_VIEN`], [—], [—], [Giảm tồn và cập nhật điểm, chi tiêu, hạng hợp lệ.]),
    ([`GOI_DA_MUA`, `LICH_SU_DIEM`], [Cấp gói và ghi nhận biến động điểm phát sinh.], [—], [—]),
    ([`TH_CHI_TIEU_NGAY`, `TH_DOANH_THU_NGAY`], [Tạo dòng tổng hợp nếu chưa có.], [—], [Cộng số liệu theo ngày thanh toán.]),
  )
]

#block(width: 100%, breakable: false)[
  *RB18. Hủy hóa đơn*

  *Bối cảnh.* Hủy hóa đơn chờ hoặc đảo giao dịch của hóa đơn đã thanh toán.

  *Nội dung.* Hóa đơn chờ được chuyển sang đã hủy và ghi `NgayHuy`, không có cập nhật hoàn. Hóa đơn đã thanh toán chỉ do quản lý chi nhánh hủy trong vòng 7 ngày. Chặn hủy nếu gói đã có check-in hoặc lịch PT đã hoàn thành. Khi hủy hợp lệ, giữ mốc thanh toán gốc, hoàn tồn, hủy gói và lịch PT đang đặt liên quan, điều chỉnh điểm, chi tiêu và doanh thu trong cùng giao dịch. Yêu cầu lặp không hoàn tồn hoặc đảo số liệu lần thứ hai.

  #fitlife-impact(
    ([`HOA_DON`], [—], [Giữ hóa đơn và các mốc lịch sử.], [`TrangThai`, `NgayHuy`.]),
    ([`CHECK_IN`, `LICH_HEN_PT`, `GOI_DA_MUA`], [—], [—], [Kiểm tra lịch sử dùng gói. Hủy gói và các lịch còn đã đặt.]),
    ([`TON_KHO`, `HOI_VIEN`], [—], [—], [Hoàn tồn, điều chỉnh điểm và chi tiêu.]),
    ([`LICH_SU_DIEM`], [Ghi các biến động hoàn hoặc thu hồi thực tế.], [—], [—]),
    ([`TH_CHI_TIEU_NGAY`, `TH_DOANH_THU_NGAY`], [Tạo dòng doanh thu ngày hủy nếu chưa có.], [—], [Ghi giảm chi tiêu vào ngày gốc và doanh thu vào ngày hủy.]),
  )
]

#block(width: 100%, breakable: false)[
  *RB19. Doanh thu ngày và số hóa đơn*

  *Bối cảnh.* Cập nhật và đối chiếu bảng tổng hợp doanh thu.

  *Nội dung.* Cộng doanh thu ròng của dòng sản phẩm và dòng gói vào ngày thanh toán. Khi hủy hóa đơn đã thanh toán, ghi giảm đúng số đã ghi nhận vào ngày hủy tại chi nhánh của hóa đơn gốc. `SoHoaDon` là số hóa đơn thanh toán thành công trừ số hóa đơn đã thanh toán bị hủy trong ngày, đếm một lần mỗi hóa đơn. Các chỉ tiêu ròng có thể âm.

  #fitlife-impact(
    ([`HOA_DON`, `CHI_TIET_HOA_DON`], [—], [Giữ hóa đơn và dòng đã chốt.], [Mốc thanh toán hoặc hủy phát sinh bút toán. Dùng số tiền đã chốt.]),
    ([`TH_DOANH_THU_NGAY`], [Tạo dòng theo (`Ngay`, `MaCN`) khi cần.], [—], [Đồng bộ `DoanhThuSP`, `DoanhThuGoi`, `SoHoaDon`.]),
  )
]

==== Chi nhánh, cổng quét và nhân sự

#block(width: 100%, breakable: false)[
  *RB20. Miền giá trị và quản lý chi nhánh*

  *Bối cảnh.* Khai trương, gán quản lý hoặc đổi dữ liệu chi nhánh.

  *Nội dung.* `GioMoCua` trước `GioDongCua`, `SucChua` nguyên dương. `TrangThai` thuộc đang hoạt động, tạm ngưng hoặc đóng cửa. `MaNVQuanLy` có thể trống. Nếu được gán, người đó phải có chức vụ quản lý và đang công tác tại chính chi nhánh đó. Khi trưởng chi nhánh đổi chức vụ hoặc chuyển công tác, xử lý việc gán quản lý trong cùng giao dịch.

  #fitlife-impact(
    ([`CHI_NHANH`], [Kiểm tra giờ, sức chứa, trạng thái và quản lý.], [—], [`GioMoCua`, `GioDongCua`, `SucChua`, `TrangThai`, `MaNVQuanLy`.]),
    ([`NHAN_VIEN`, `LICH_SU_CONG_TAC`], [—], [Kiểm tra gán quản lý khi xóa nhân viên hoặc đợt công tác làm căn cứ.], [`ChucVu`, `ChiNhanhHienTai`, `MaCN`, `TuLuc`, `DenLuc`.]),
  )
]

#block(width: 100%, breakable: false)[
  *RB21. Dịch vụ tại cổng quét*

  *Bối cảnh.* Gán dịch vụ cho thiết bị hoặc đổi danh mục dịch vụ ở chi nhánh.

  *Nội dung.* Mỗi cổng được định danh bằng (`MaCN`, `MaThietBi`). Cặp (`MaCN`, `MaDV`) phải có trong `CHI_NHANH_DICH_VU`. Cổng không gán cho PT 1-1. Cổng đã có lịch sử check-in giữ nguyên định danh và dịch vụ. Khi thay đổi mục đích sử dụng, tạo định danh cổng mới.

  #fitlife-impact(
    ([`CONG_QUET`], [Kiểm tra khóa ghép, dịch vụ thuộc chi nhánh và loại dịch vụ.], [Chặn xóa khi có `CHECK_IN` tham chiếu.], [Kiểm tra `MaCN`, `MaThietBi`, `MaDV` và lịch sử liên quan.]),
    ([`CHI_NHANH_DICH_VU`], [—], [Kiểm tra cổng tham chiếu cặp chi nhánh và dịch vụ.], [Kiểm tra khi đổi thành phần khóa.]),
  )
]

#block(width: 100%, breakable: false)[
  *RB22. Tạm ngưng hoặc đóng chi nhánh*

  *Bối cảnh.* Ban giám đốc thay đổi trạng thái hoạt động.

  *Nội dung.* Chi nhánh đã phát sinh dữ liệu phải được giữ lại. Trước khi tạm ngưng hoặc đóng, kiểm tra gói còn hiệu lực áp dụng riêng và xử lý các lịch đã đặt từ mốc thay đổi trở đi. Chi nhánh tạm ngưng hoặc đóng cửa không nhận hóa đơn, check-in hoặc lịch hẹn mới.

  #fitlife-impact(
    ([`CHI_NHANH`], [Ban giám đốc có quyền thêm chi nhánh.], [Chặn xóa chi nhánh có lịch sử.], [Ban giám đốc đổi `TrangThai` sau khi kiểm tra gói và lịch liên quan.]),
    ([`HOA_DON`, `CHECK_IN`, `LICH_HEN_PT`], [Kiểm tra chi nhánh hoạt động.], [—], [Xử lý lịch đã đặt bị ảnh hưởng trước mốc đổi trạng thái.]),
  )
]

#block(width: 100%, breakable: false)[
  *RB23. Lịch sử công tác và điều chuyển*

  *Bối cảnh.* Thêm nhân viên, mở hoặc đóng đợt công tác và điều chuyển.

  *Nội dung.* `LuongCoBan` lớn hơn 0. Với cùng một `MaNV`, các khoảng công tác không chồng nhau và chỉ có một đợt đang mở đối với nhân viên đang làm việc. Mốc kết thúc, nếu có, phải sau mốc bắt đầu. Khi điều chuyển, đóng đợt cũ, mở đợt mới và đồng bộ chi nhánh hiện tại. Trước khi điều chuyển PT, chuyển giao hoặc hủy các lịch còn đã đặt tại chi nhánh cũ từ thời điểm điều chuyển.

  #fitlife-impact(
    ([`LICH_SU_CONG_TAC`], [Kiểm tra (`MaNV`, `TuLuc`), các mốc và trùng khoảng.], [Giữ đợt đã làm căn cứ cho lịch sử nghiệp vụ.], [Kiểm tra `MaNV`, `MaCN`, `TuLuc`, `DenLuc` và các lịch bị ảnh hưởng.]),
    ([`NHAN_VIEN`], [Kiểm tra lương và tạo đợt công tác tương ứng.], [—], [`LuongCoBan`, `ChiNhanhHienTai`, `TrangThaiLamViec`.]),
    ([`LICH_HEN_PT`], [—], [—], [Chuyển giao PT đủ điều kiện hoặc hủy lịch bị ảnh hưởng.]),
  )
]

#block(width: 100%, breakable: false)[
  *RB24. Hoa hồng theo chi nhánh tổ chức buổi tập*

  *Bối cảnh.* Tổng hợp thu nhập cuối tháng của PT.

  *Nội dung.* Chỉ các lịch đã hoàn thành mới sinh hoa hồng, kể cả trường hợp PT sẵn sàng dạy nhưng hội viên vắng mặt. Tính theo chi nhánh và tháng của giờ tập trên lịch. Mỗi buổi nhận 30% thành tiền sau giảm của dòng gói chia cho số buổi PT của gói đã bán. Lương tháng bằng lương cơ bản cộng hoa hồng.

  #fitlife-impact(
    ([`LICH_HEN_PT`], [—], [Giữ lịch đã hoàn thành.], [`TrangThai` chuyển sang đã hoàn thành để đưa vào báo cáo. Giữ `MaPT`, `MaCN`, `NgayGioTap` của lịch đã chốt.]),
    ([`GOI_DICH_VU`, `CHI_TIET_HOA_DON`], [—], [Giữ căn cứ tính hoa hồng đã phát sinh.], [`SoBuoi` và giá trị dòng bán đã chốt tuân theo RB06, RB15.]),
  )
]

==== Toàn vẹn thực thể và tham chiếu

#block(width: 100%, breakable: false)[
  *RB25. Khóa và tham chiếu*

  *Bối cảnh.* Thêm, xóa hoặc sửa dữ liệu ở 18 quan hệ trong lược đồ.

  *Nội dung.* Mọi khóa chính bắt buộc và duy nhất, kể cả khóa ghép. Các khóa ngoại có giá trị phải tham chiếu bản ghi hiện hữu. Cột khóa ngoại chỉ được để trống trong trường hợp đã nêu ở bảng thuộc tính. Với `CHECK_IN` và `CONG_QUET`, kiểm tra cả cặp khóa ngoại. Với `GOI_DA_MUA`, cả `MaHD` và `MaDong` bắt buộc và phải cùng tham chiếu một dòng hóa đơn.

  #fitlife-impact(
    ([Quan hệ có khóa chính], [Kiểm tra giá trị bắt buộc và duy nhất.], [Kiểm tra các quan hệ đang tham chiếu trước khi xóa.], [Kiểm tra khóa thay đổi và dữ liệu đang tham chiếu.]),
    ([`CHECK_IN`, `CONG_QUET`], [Kiểm tra (`MaCN`, `MaThietBi`) của `CHECK_IN` và (`MaCN`, `MaDV`) của `CONG_QUET`.], [Giữ bản ghi cha còn được tham chiếu.], [Kiểm tra lại theo cả cặp khi sửa một thành phần.]),
    ([`GOI_DA_MUA`, `CHI_TIET_HOA_DON`], [Kiểm tra (`MaHD`, `MaDong`) của gói tham chiếu đúng dòng bán.], [Giữ dòng bán đã cấp gói.], [Kiểm tra cả cặp và tính nhất quán với mã gói.]),
    ([Các quan hệ có khóa ngoại khác], [Kiểm tra khóa ngoại khi thêm dòng.], [Kiểm tra tham chiếu trước khi xóa dòng cha.], [Kiểm tra khi sửa khóa ngoại hoặc khóa được tham chiếu.]),
  )
]

== Thông tin quan hệ và thuộc tính của quan hệ

Trong các bảng dưới đây, PK là khóa chính và FK là khóa ngoại. UK là ràng buộc duy nhất. Cột ghi chú nêu các trường hợp được phép để trống và các quy tắc cần để hiểu dữ liệu.

#let fitlife-fields(..rows) = table(
  columns: (1.45fr, 2.55fr, 2fr),
  align: left,
  inset: 4pt,
  table.header([*Thuộc tính*], [*Ý nghĩa*], [*Khóa, NULL và ghi chú*]),
  ..rows.pos().flatten(),
)

=== Chi nhánh và dịch vụ

*CHI_NHANH* lưu thông tin vận hành của từng chi nhánh.

#fitlife-fields(
  ([`MaCN`], [Mã chi nhánh.], [PK.]),
  ([`TenCN`], [Tên chi nhánh.], []),
  ([`DiaChi`], [Địa chỉ chi nhánh.], []),
  ([`SDT`], [Số điện thoại liên hệ của chi nhánh.], []),
  ([`GioMoCua`], [Giờ mở cửa.], [Sớm hơn giờ đóng cửa.]),
  ([`GioDongCua`], [Giờ đóng cửa.], []),
  ([`SucChua`], [Số hội viên tối đa có thể hiện diện cùng lúc.], [Số nguyên dương.]),
  ([`TrangThai`], [Tình trạng hoạt động của chi nhánh.], [Đang hoạt động, tạm ngưng hoặc đóng cửa.]),
  ([`MaNVQuanLy`], [Nhân viên quản lý chi nhánh.], [FK đến `NHAN_VIEN`. NULL nếu chưa gán.]),
)

*DICH_VU* là danh mục các dịch vụ của hệ thống.

#fitlife-fields(
  ([`MaDV`], [Mã dịch vụ.], [PK.]),
  ([`TenDV`], [Tên dịch vụ.], [Ví dụ Gym, Yoga, GroupX, PT 1-1 hoặc Spa/Sauna.]),
)

*CHI_NHANH_DICH_VU* xác định các dịch vụ được cung cấp tại mỗi chi nhánh.

#fitlife-fields(
  ([`MaCN`], [Mã chi nhánh cung cấp dịch vụ.], [Thành phần PK ghép. FK đến `CHI_NHANH`.]),
  ([`MaDV`], [Mã dịch vụ được cung cấp.], [Thành phần PK ghép. FK đến `DICH_VU`.]),
)

*CONG_QUET* lưu thiết bị quét tại từng chi nhánh và dịch vụ mà thiết bị kiểm soát.

#fitlife-fields(
  ([`MaCN`], [Mã chi nhánh đặt cổng.], [Thành phần PK ghép với `MaThietBi`.]),
  ([`MaThietBi`], [Mã thiết bị quét tại chi nhánh.], [Thành phần PK ghép với `MaCN`.]),
  ([`MaDV`], [Mã dịch vụ được kiểm soát qua cổng.], [Cặp `(MaCN, MaDV)` tham chiếu `CHI_NHANH_DICH_VU`. Cổng không gán dịch vụ PT 1-1.]),
)

=== Hội viên và chương trình thân thiết

*HOI_VIEN* lưu hồ sơ hội viên cùng số điểm, hạng và chi tiêu dùng khi giao dịch.

#fitlife-fields(
  ([`MaHV`], [Mã hội viên.], [PK.]),
  ([`HoTen`], [Họ và tên hội viên.], []),
  ([`SDT`], [Số điện thoại liên hệ.], []),
  ([`Email`], [Địa chỉ email liên hệ.], [Cho phép NULL.]),
  ([`CCCD`], [Số căn cước công dân.], [Cho phép NULL. Giá trị đã nhập phải duy nhất.]),
  ([`GioiTinh`], [Giới tính ghi trong hồ sơ.], [Cho phép NULL. Nam, Nữ hoặc Khác.]),
  ([`NgaySinh`], [Ngày sinh của hội viên.], []),
  ([`NgayDangKy`], [Ngày tạo hồ sơ hội viên.], []),
  ([`TrangThai`], [Tình trạng sử dụng hồ sơ.], [Đang hoạt động, bị khóa hoặc ngừng sử dụng.]),
  ([`DiemHienCo`], [Số điểm thưởng hiện có.], [Bằng tổng biến động điểm đã ghi.]),
  ([`HangHoiVien`], [Hạng hội viên hiện hành.], [Silver, Gold hoặc Platinum.]),
  ([`ChiTieu12Thang`], [Tổng chi tiêu hợp lệ trong 12 tháng gần nhất.], [Lưu sẵn để xét hạng, đối chiếu với chi tiêu theo ngày.]),
)

*LICH_SU_DIEM* ghi từng biến động điểm của hội viên.

#fitlife-fields(
  ([`MaGD`], [Mã giao dịch điểm.], [PK.]),
  ([`MaHV`], [Hội viên có biến động điểm.], [FK đến `HOI_VIEN`.]),
  ([`MaHD`], [Hóa đơn liên quan đến giao dịch điểm.], [FK đến `HOA_DON`. NULL khi điều chỉnh điểm không gắn hóa đơn.]),
  ([`Loai`], [Loại biến động điểm.], [Tích điểm, dùng điểm, hoàn do hủy, trừ do hủy hoặc điều chỉnh.]),
  ([`SoDiem`], [Số điểm thực tế được cộng hoặc trừ.], [Số dương khi cộng, số âm khi trừ.]),
  ([`ThoiDiem`], [Thời điểm ghi nhận giao dịch điểm.], []),
  ([`MaYeuCau`], [Mã yêu cầu dùng để nhận diện giao dịch được gửi lại.], [Bắt buộc và duy nhất.]),
)

*TH_CHI_TIEU_NGAY* tổng hợp chi tiêu hợp lệ theo hội viên và ngày thanh toán.

#fitlife-fields(
  ([`MaHV`], [Hội viên được tổng hợp chi tiêu.], [Thành phần PK ghép. FK đến `HOI_VIEN`.]),
  ([`Ngay`], [Ngày thanh toán gốc của các hóa đơn được tổng hợp.], [Thành phần PK ghép.]),
  ([`TongChiTieuHopLe`], [Tổng tiền sau giảm giá của các hóa đơn đã thanh toán và chưa bị hủy.], [Khi hủy hóa đơn, ghi giảm vào ngày thanh toán gốc.]),
)

=== Gói dịch vụ, check-in và lịch hẹn PT

*GOI_DICH_VU* lưu các gói trong danh mục và điều kiện sử dụng chung của mỗi gói.

#fitlife-fields(
  ([`MaGoi`], [Mã gói trong danh mục.], [PK.]),
  ([`MaDV`], [Dịch vụ mà gói cấp quyền sử dụng.], [FK đến `DICH_VU`.]),
  ([`TenGoi`], [Tên gói dịch vụ.], []),
  ([`ThoiHanThang`], [Thời hạn sử dụng của gói, tính theo tháng.], [Nhận giá trị 3, 6 hoặc 12. Gói thường và gói PT tính từ lúc kích hoạt. Vé Spa lẻ có hạn 3 tháng từ lúc thanh toán.]),
  ([`SoBuoi`], [Tổng số buổi hoặc lượt sử dụng của gói.], [NULL với gói không giới hạn lượt. Vé Spa lẻ có 1 lượt.]),
  ([`GiaTien`], [Giá niêm yết hiện hành của gói.], [Đơn giá lúc lập hóa đơn được lưu ở `DonGiaChot` trên dòng hóa đơn.]),
  ([`TrangThai`], [Trạng thái kinh doanh của gói.], [Đang bán hoặc ngừng bán.]),
)

*GOI_DA_MUA* lưu từng gói hoặc vé Spa lẻ được cấp từ một dòng hóa đơn đã thanh toán. Hội viên sở hữu được xác định từ hóa đơn.

#fitlife-fields(
  ([`MaGoiDaMua`], [Mã định danh của gói đã mua.], [PK.]),
  ([`MaGoi`], [Mã gói trong danh mục.], [FK đến `GOI_DICH_VU`. Phải khớp với mã gói trên dòng hóa đơn.]),
  ([`MaHD`], [Mã hóa đơn phát sinh gói.], [Cặp `(MaHD, MaDong)` là FK đến `CHI_TIET_HOA_DON` và là UK. Cả hai cột đều bắt buộc.]),
  ([`MaDong`], [Số thứ tự của dòng gói trong hóa đơn.], [Thành phần của FK ghép và UK với `MaHD`.]),
  ([`MaCNApDung`], [Chi nhánh áp dụng gói.], [FK đến `CHI_NHANH`. NULL nếu dùng toàn hệ thống.]),
  ([`NgayKichHoat`], [Thời điểm kích hoạt gói.], [NULL trước khi kích hoạt. Gói PT kích hoạt ở lần đặt lịch thành công đầu tiên. Gói qua cổng kích hoạt ở lần check-in thành công đầu tiên.]),
  ([`NgayHetHan`], [Thời điểm gói hết hiệu lực.], [Gói thường và gói PT: `NgayKichHoat` cộng `ThoiHanThang` tháng, NULL trước khi kích hoạt. Vé Spa lẻ: `NgayThanhToan` cộng 3 tháng, ghi ngay khi thanh toán.]),
  ([`SoBuoiConLai`], [Số buổi hoặc lượt còn lại.], [NULL nếu không giới hạn lượt. Vé Spa lẻ có 1 lượt khi cấp và còn 0 lượt sau check-in thành công.]),
  ([`TrangThai`], [Trạng thái của gói đã mua.], [Chưa kích hoạt, đang hiệu lực, hết hạn hoặc đã hủy. Vé Spa lẻ có thể hết hạn trước khi kích hoạt.]),
)

*CHECK_IN* ghi nhận từng lượt hội viên vào và ra tại chi nhánh.

#fitlife-fields(
  ([`MaCheckIn`], [Mã lượt check-in.], [PK.]),
  ([`MaHV`], [Hội viên thực hiện check-in.], [FK đến `HOI_VIEN`. Khớp với hội viên trên hóa đơn phát sinh gói.]),
  ([`MaCN`], [Chi nhánh ghi nhận lượt vào.], [Cùng `MaThietBi` tham chiếu `CONG_QUET`.]),
  ([`MaGoiDaMua`], [Gói đã mua dùng để xác thực quyền vào.], [FK đến `GOI_DA_MUA`.]),
  ([`MaThietBi`], [Thiết bị ghi nhận lượt quét vào.], [Được định danh cùng `MaCN`.]),
  ([`ThoiGianVao`], [Thời điểm hệ thống ghi nhận lượt vào hợp lệ.], []),
  ([`ThoiGianRa`], [Thời điểm đóng lượt check-in.], [NULL khi lượt check-in còn mở.]),
)

*LICH_HEN_PT* lưu lịch tập 1-1 và kết quả xử lý từng lịch hẹn.

#fitlife-fields(
  ([`MaLichHen`], [Mã lịch hẹn PT.], [PK.]),
  ([`MaHV`], [Hội viên đặt lịch tập.], [FK đến `HOI_VIEN`. Khớp với hội viên trên hóa đơn phát sinh gói.]),
  ([`MaPT`], [Huấn luyện viên phụ trách buổi tập.], [FK đến `NHAN_VIEN`. Cặp `(MaPT, NgayGioTap)` duy nhất trong các lịch đã đặt.]),
  ([`MaCN`], [Chi nhánh nơi buổi tập được bố trí.], [FK đến `CHI_NHANH`. Chi nhánh cố định sau khi đặt lịch.]),
  ([`MaGoiDaMua`], [Gói PT của hội viên dùng để trừ buổi.], [FK đến `GOI_DA_MUA`.]),
  ([`NgayGioTap`], [Thời điểm bắt đầu ca PT.], [Ca bắt đầu đúng đầu giờ và kéo dài 60 phút.]),
  ([`TrangThai`], [Trạng thái của lịch hẹn.], [Đã đặt, đã hoàn thành hoặc hủy.]),
  ([`ThoiDiemHuy`], [Thời điểm lịch được hủy.], [NULL nếu lịch chưa bị hủy.]),
  ([`DanhGia`], [Điểm hội viên đánh giá buổi tập đã hoàn thành.], [Từ 1 đến 5. NULL nếu chưa có đánh giá.]),
)

=== Sản phẩm và tồn kho

*SAN_PHAM* là danh mục sản phẩm bán lẻ dùng chung cho các chi nhánh.

#fitlife-fields(
  ([`MaSP`], [Mã sản phẩm.], [PK.]),
  ([`TenSP`], [Tên sản phẩm.], []),
  ([`LoaiSP`], [Nhóm phân loại sản phẩm.], []),
  ([`DonViTinh`], [Đơn vị dùng để bán và đếm tồn.], [Ví dụ hộp, chai hoặc cái.]),
  ([`GiaBan`], [Giá bán niêm yết hiện hành theo đơn vị tính.], [Thống nhất giữa các chi nhánh.]),
  ([`TrangThai`], [Tình trạng kinh doanh của sản phẩm.], [Đang bán hoặc ngừng kinh doanh.]),
)

*TON_KHO* lưu số lượng tồn hiện tại của từng sản phẩm tại từng chi nhánh.

#fitlife-fields(
  ([`MaCN`], [Mã chi nhánh giữ hàng.], [Thành phần PK ghép. FK đến `CHI_NHANH`.]),
  ([`MaSP`], [Mã sản phẩm được theo dõi tồn.], [Thành phần PK ghép. FK đến `SAN_PHAM`.]),
  ([`SoLuongTon`], [Số đơn vị sản phẩm hiện còn tại chi nhánh.], [Số nguyên không âm.]),
)

=== Hóa đơn và doanh thu

*HOA_DON* lưu thông tin chung và các mốc xử lý của từng hóa đơn.

#fitlife-fields(
  ([`MaHD`], [Mã hóa đơn.], [PK.]),
  ([`MaCN`], [Chi nhánh lập hóa đơn.], [FK đến `CHI_NHANH`.]),
  ([`MaNVLap`], [Nhân viên lập hóa đơn.], [FK đến `NHAN_VIEN`.]),
  ([`MaHV`], [Hội viên mua hàng hoặc mua gói.], [FK đến `HOI_VIEN`. NULL với khách vãng lai chỉ mua sản phẩm.]),
  ([`NgayLap`], [Thời điểm hóa đơn được lập.], []),
  ([`TrangThai`], [Trạng thái xử lý của hóa đơn.], [Chờ thanh toán, đã thanh toán hoặc đã hủy.]),
  ([`HinhThucThanhToan`], [Hình thức thanh toán thành công.], [Tiền mặt, VNPay hoặc thẻ. NULL nếu chưa từng thanh toán thành công.]),
  ([`NgayThanhToan`], [Thời điểm hóa đơn được thanh toán thành công.], [NULL nếu chưa từng thanh toán thành công. Giữ mốc gốc khi hủy hóa đơn đã thanh toán. Dùng làm mốc tính hạn vé Spa lẻ.]),
  ([`NgayHuy`], [Thời điểm hóa đơn được hủy.], [NULL nếu hóa đơn chưa bị hủy.]),
  ([`TongTien`], [Tổng tiền các dòng trước giảm giá.], []),
  ([`GiamGia`], [Tổng số tiền giảm trên các dòng hóa đơn.], [Số tiền phải trả bằng `TongTien` trừ `GiamGia`.]),
)

*CHI_TIET_HOA_DON* lưu từng dòng sản phẩm hoặc gói dịch vụ bán trên hóa đơn.

#fitlife-fields(
  ([`MaHD`], [Mã hóa đơn chứa dòng bán.], [Thành phần PK ghép. FK đến `HOA_DON`.]),
  ([`MaDong`], [Số thứ tự dòng trong hóa đơn.], [Thành phần PK ghép.]),
  ([`LoaiDong`], [Phân loại dòng bán.], [SP nếu có `MaSP`, GOI nếu có `MaGoi`. Chỉ một trong hai mã có giá trị.]),
  ([`MaSP`], [Mã sản phẩm được bán.], [FK đến `SAN_PHAM`. NULL với dòng GOI.]),
  ([`MaGoi`], [Mã gói dịch vụ được bán.], [FK đến `GOI_DICH_VU`. NULL với dòng SP.]),
  ([`SoLuong`], [Số đơn vị bán trên dòng.], [Dòng GOI có số lượng bằng 1.]),
  ([`DonGiaChot`], [Đơn giá tại thời điểm lập hóa đơn.], [Giữ nguyên khi giá niêm yết thay đổi.]),
  ([`GiamGiaDong`], [Số tiền giảm trên dòng, gồm ưu đãi hạng và phần giảm do dùng điểm được phân bổ nếu có.], [Áp dụng trên toàn dòng.]),
)

*TH_DOANH_THU_NGAY* lưu doanh thu và số hóa đơn ròng theo ngày và chi nhánh.

#fitlife-fields(
  ([`Ngay`], [Ngày ghi nhận doanh thu hoặc ghi giảm do hủy.], [Thành phần PK ghép.]),
  ([`MaCN`], [Chi nhánh lập hóa đơn gốc.], [Thành phần PK ghép. FK đến `CHI_NHANH`.]),
  ([`DoanhThuSP`], [Doanh thu ròng từ các dòng sản phẩm sau giảm giá.], [Ghi tăng ngày thanh toán và ghi giảm ngày hủy. Có thể âm.]),
  ([`DoanhThuGoi`], [Doanh thu ròng từ các dòng gói sau giảm giá.], [Ghi tăng ngày thanh toán và ghi giảm ngày hủy. Có thể âm.]),
  ([`SoHoaDon`], [Số hóa đơn thanh toán thành công trong ngày trừ số hóa đơn đã thanh toán bị hủy trong ngày.], [Đếm theo hóa đơn. Có thể âm.]),
)

=== Nhân sự và lịch sử công tác

*NHAN_VIEN* lưu hồ sơ nhân viên và chi nhánh công tác hiện tại.

#fitlife-fields(
  ([`MaNV`], [Mã nhân viên.], [PK.]),
  ([`HoTen`], [Họ và tên nhân viên.], []),
  ([`SDT`], [Số điện thoại liên hệ của nhân viên.], []),
  ([`ChucVu`], [Chức vụ đang ghi nhận của nhân viên.], [PT, lễ tân, quản lý chi nhánh hoặc nhân viên bán hàng.]),
  ([`LuongCoBan`], [Mức lương cơ bản hiện hành.], [Lớn hơn 0.]),
  ([`ChiNhanhHienTai`], [Chi nhánh công tác hiện tại của nhân viên.], [FK đến `CHI_NHANH`. Cho phép NULL khi `TrangThaiLamViec = 'Đã nghỉ'`; ngược lại bắt buộc khớp đợt công tác đang mở.]),
  ([`TrangThaiLamViec`], [Tình trạng làm việc của nhân viên.], []),
)

*LICH_SU_CONG_TAC* lưu từng khoảng thời gian nhân viên công tác tại một chi nhánh.

#fitlife-fields(
  ([`MaDot`], [Mã đợt công tác.], [PK.]),
  ([`MaNV`], [Nhân viên của đợt công tác.], [FK đến `NHAN_VIEN`. Cùng `TuLuc` tạo khóa ứng viên.]),
  ([`MaCN`], [Chi nhánh nơi nhân viên công tác trong đợt này.], [FK đến `CHI_NHANH`.]),
  ([`TuLuc`], [Thời điểm bắt đầu công tác tại chi nhánh.], []),
  ([`DenLuc`], [Thời điểm kết thúc đợt công tác.], [NULL nếu đợt công tác còn mở.]),
)

#pagebreak()
#include "phase2_physical.typ"

#pagebreak()
#include "phase2_app.typ"
