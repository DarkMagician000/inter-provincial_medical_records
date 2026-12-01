# Phân công nhóm (3 người)

Mã và hệ thống đã xong. Trên máy thật: `make all` chạy hết, ra 124 PASS, Q1–Q5 khớp CSDL đối chứng. Repo đã có tag `final`.
Phần còn lại:
- Báo cáo PDF, tối đa 10 trang.
- Slide.
- Tập demo D1–D8.
- Chuẩn bị vấn đáp.

Thang điểm: M1 thiết kế 1,5 · M2 demo 3,5 · M3 số liệu, báo cáo, slide 2,5 · M4 vấn đáp 2,5.

Chia theo **mảng**. Mỗi người tự lo trọn mảng của mình: đọc hiểu mã, viết phần báo cáo, làm slide, demo phần đó và trả lời vấn đáp phần đó.

| | **TV1 — Thiết kế phân tán** | **TV2 — Truy vấn & hiệu năng** | **TV3 — Ứng dụng & vận hành** |
|---|---|---|---|
| Đọc mã | `sql/schema_central.sql`, `sql/site_constraints.sql`, `scripts/load.sh`, `scripts/check.py` | `scripts/link.sh`, `sql/site_views.sql`, `sql/queries/`, `sql/queries_ref/`, `scripts/bench.py`, `scripts/delay.sh` | `scripts/entry.py`, `scripts/dashboard.py`, `docker-compose.yml`, `docker/`, `Makefile`, `mk/`, `scripts/deployment.py`, `scripts/psql.sh`, `deploy.toml` |
| Đọc tài liệu | `docs/design.html` phần phân mảnh, cấp phát, khoá; NOTES › Decisions | `docs/design.html` phần truy vấn, pushdown; NOTES đoạn T3, T6 (bảng đo pushdown) | README mục 2–5; NOTES đoạn T4, T5 |
| Báo cáo (~3 trang) | Lược đồ; phân mảnh ngang chính và dẫn xuất; sao chép hospital/drug; cấp phát 3 máy; dải PK + sequence; CHECK, FK; 3 quy tắc đầy đủ, tái tạo, rời nhau. **N1** | Q1–Q5: kế hoạch thực thi, EXPLAIN, Q1 không có Foreign Scan; gộp 2 giai đoạn (Q2 930→78 ms); bảng trễ 0/30 ms. **N2, N3** | Giao diện nhập liệu (một giao dịch, ghi đúng trạm, không ghi sang trạm khác); dashboard; Docker + tc netem; `make all`. **N4** (liên vùng ~7 %), **N5** (jsonb với quan hệ, GIN) |
| Số liệu dùng | `results/n1_fragments.csv` | `results/results.csv`, `results/explain/` | `results/n4_crossregion.csv`, `results/n5_*.csv` |
| Demo | D1, D2 | D3, D4, D5, D6 | D7, D8 |
| Ghép chung | **Ghép báo cáo PDF**: mở đầu, kết luận, mục dùng AI lấy từ README §7 | Soát lại mọi con số trong báo cáo và slide so với `results/` | **Ghép slide**; chạy thử toàn bộ demo trước buổi chấm |

## Việc chung (cả 3)

1. Mỗi người tự chạy `make all` trên máy A ít nhất một lần, rồi demo phần của mình. Cần bật VPN lab. Cách chạy xem README §4.
2. Vấn đáp có thể hỏi chéo sang mảng khác. Mỗi người đọc hết `docs/design.html` và mục *Decisions* trong NOTES. Phải tự trả lời được ít nhất các câu:
   - Vì sao `visit` chia dẫn xuất theo `patient` mà không chia theo tỉnh bệnh viện? Đánh đổi là gì? (Q1 chạy cục bộ nhưng Q3 phải chạm cả 4 trạm.)
   - Vì sao không dùng sequence chung ở trạm trung tâm, UUID hay `max+1`?
   - Vì sao không bật `use_remote_estimate`?
   - Một trạm chết thì truy vấn nào còn chạy, truy vấn nào lỗi? Vì sao giao diện không ghi sang trạm khác?
   - jsonb và bản quan hệ được giữ khớp nhau bằng cách nào? CHECK không làm được điều gì ở đây?
3. Tập demo chung một buổi, bấm giờ.

## Thứ tự

1. Mỗi người đọc mã, chạy thử, viết nháp phần của mình.
2. TV1 ghép báo cáo, TV3 ghép slide.
3. TV2 soát số liệu.
4. Tập demo và vấn đáp chung.
5. Nộp.
