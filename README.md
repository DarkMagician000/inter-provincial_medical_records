# Hồ sơ khám bệnh liên tỉnh — CSDL phân tán 4 trạm

CS5104 Cơ sở dữ liệu nâng cao — project cuối kỳ, **Đề 1** (seed 731905, k = 4 trạm).
Hệ dựng trên PostgreSQL 18 (Docker), 3 máy LAN. Trạm trung tâm `tayninh` dùng `postgres_fdw` để trả lời Q1–Q5.

Thiết kế chi tiết và lập luận: [`docs/design.html`](docs/design.html). Nhật ký quyết định: [`NOTES.md`](NOTES.md).

## 1. Thiết kế tóm tắt

| Bảng | Cách chia | Ghi chú |
|---|---|---|
| `patient` | ngang chính theo `home_province` | `CHECK (home_province = '<trạm>')` |
| `visit` | ngang dẫn xuất theo `patient` | hồ sơ lưu ở tỉnh cư trú → Q1 chạy trọn 1 trạm |
| `prescription`, `visit_cardio`, `visit_eye`, `visit_blood` | dẫn xuất theo `visit` | |
| `visit_eye_diagnosis`, `visit_blood_test` | dẫn xuất theo `visit_eye` / `visit_blood` | |
| `hospital`, `drug` | sao chép ra cả 4 trạm | nhỏ, gần như chỉ đọc |

- **Khoá chính toàn hệ:** mỗi trạm một dải `site_no·10⁶+1 … site_no·10⁶+999999` (tayninh 1, hcm 2, cantho 3, dongnai 4). Mỗi trạm có sequence cục bộ `patient_id_seq`, `visit_id_seq`, `prescription_id_seq`, và CHECK chặn id ngoài dải.
- **Khoá ngoại:** cả 9 FK đều nằm trong cùng một trạm (FK thật).
- **CHECK jsonb:** `visit_result_ck` kiểm đủ key theo `specialty`.
- **Trạm trung tâm:** 3 foreign server, có `fetch_size 10000` và `async_capable`. Có 8 view `all_<bảng>` (UNION ALL 4 trạm).
- **Gộp hai giai đoạn:** mỗi trạm có 2 view gộp sẵn là `drug_cost_by_year` (Q2) và `cardio_patient_bp` (Q5). Trung tâm chỉ nhận về kết quả đã gộp, 1 dòng mỗi trạm cho Q2. Mặc định `postgres_fdw` không đẩy join + `GROUP BY` xuống trạm. Bật `use_remote_estimate` thì có đẩy, nhưng riêng bước lập kế hoạch đã mất 1–2,8 s khi trễ 30 ms. Dùng view thì Q2 giảm từ 930 ms xuống 78 ms.

## 2. Triển khai

| Máy | IP | Trạm (cổng) |
|---|---|---|
| A | 192.168.80.201 | `tayninh` trung tâm (5433), `dongnai` (5436), `ref` CSDL đối chứng (5437), giao diện :8080, dashboard :8090 |
| B | 192.168.80.202 | `hcm` (5434) |
| C | 192.168.80.203 | `cantho` (5435) |

Ánh xạ trạm → máy/cổng nằm trong [`deploy.toml`](deploy.toml). Cổng 5432 để trống, vì nhiều máy đã cài sẵn PostgreSQL ở cổng này.

Cách chạy nhiều máy theo **Phụ lục B Tập 2 / `cs5104_labs/lan`**:
- Mỗi máy tự chạy `make up MACHINE=X`.
- Máy A nối tới các trạm bằng IP qua cổng PostgreSQL.
- **Không dùng SSH.**

**Đổi máy / đổi IP:**
- Chạy `make ip` trên từng máy để xem IP.
- Sửa **3 dòng** `ip` trong `[machines.A/B/C]` của `deploy.toml`. Nội dung file phải giống nhau trên cả 3 máy.
- Mọi script đều tra IP qua `machine`.
- Đổi IP xong thì chạy lại `make all` trên máy A.
- Nếu đổi **cổng** thì sửa `port` trong `deploy.toml` và `ports` trong `docker-compose.yml`.

Cấu trúc thư mục:

```
deploy.toml              trạm → máy, IP, cổng
docker-compose.yml       5 dịch vụ PostgreSQL 18 (+iproute2 cho tc netem), profile A/B/C
docker/Dockerfile        postgres:18 + iproute2
Makefile, mk/*.mk        các lệnh make
sql/schema_central.sql   lược đồ tập trung (đúng sơ đồ đề, dùng cho cả ref và 4 trạm)
sql/site_constraints.sql CHECK mảnh, CHECK dải khoá, CHECK jsonb, sequence
sql/site_views.sql       view gộp sẵn ở mỗi trạm (Q2, Q5)
scripts/link.sh          postgres_fdw + view all_* ở trạm trung tâm
scripts/deployment.py    đọc deploy.toml → IP/cổng từng trạm; make wait
scripts/psql.sh          chạy psql trong container final_tayninh (máy không cần cài psql)
sql/queries/             Q1–Q5 bản phân tán (chạy ở tayninh)
sql/queries_ref/         Q1–Q5 bản tập trung (chạy ở ref)
scripts/load.sh          nạp ref từ CSV, rồi chia mảnh nạp vào 4 trạm
scripts/check.py         make check
scripts/bench.py         make bench → results/
scripts/delay.sh         bật/tắt trễ 30 ms (tc netem trong container tayninh)
scripts/entry.py         giao diện nhập liệu (:8080)
scripts/dashboard.py     dashboard (:8090)
results/                 results.csv, EXPLAIN Q1–Q5, số liệu N1/N4/N5
```

## 3. Yêu cầu

Môi trường giống phần *Mở đầu* của Tập 2.

**Mỗi máy:**
- Docker + Compose v2, `make`, `git`:
  - macOS: Docker Desktop hoặc OrbStack.
  - Windows: WSL2 Ubuntu + Docker Desktop (bật *WSL integration*). Mọi lệnh chạy trong cửa sổ Ubuntu.
  - Linux: user thuộc nhóm `docker`.
- Máy B, C **chỉ cần những thứ trên**, không cần Python.

**Máy A cần thêm Python ≥ 3.11.** Chạy `make setup` một lần để tạo `.venv` có `psycopg`. Không cần cài `psql`, vì script chạy `psql` bên trong container.

**Mạng** (Phụ lục B, B.1):
- Cả 3 máy vào cùng một mạng.
- Wi-Fi trường thường chặn các máy nói chuyện với nhau. Dùng **điểm phát Wi-Fi của điện thoại** hoặc router riêng. Đây cũng là phương án dự phòng mạng mà đề yêu cầu.
- Tắt VPN.
- Kiểm tra bằng `ping <IP>`.

**Tường lửa:**
- macOS: chọn *Allow* khi Docker/OrbStack xin nhận kết nối.
- Windows: Windows Defender Firewall → Allow an app → cho phép *Docker Desktop Backend* ở mạng **Private**. Đặt mạng Wi-Fi đang dùng là Private.
- Cổng cần mở:

  | Máy | Cổng |
  |---|---|
  | B | 5434 |
  | C | 5435 |
  | A | 5433, 5436, 5437, 8080, 8090 |

> **Bảo mật:** các container dùng `POSTGRES_HOST_AUTH_METHOD=trust` (khuôn của `cs5104_labs/lan`). Chỉ chạy trong mạng riêng của nhóm, không chạy trên Wi-Fi công cộng.

## 4. Dựng lại hệ

### Cách 1 — dùng `make all`

Trên **cả 3 máy**: clone repo và sửa 3 dòng `ip` trong `deploy.toml`.

```bash
git clone <repo> cs5104_final && cd cs5104_final
```

Trên máy B chạy `make up MACHINE=B`, trên máy C chạy `make up MACHINE=C`.

Trên máy A:

```bash
make setup   # lần đầu
make all
```

`make all` làm lần lượt:
1. Bật các trạm của máy A.
2. `make wait`: chờ tối đa 120 s cho tới khi mọi trạm trả lời qua IP. Trạm nào chưa trả lời thì in ra kèm gợi ý.
3. Chạy `data → load → link → check → bench`.

Đo thực tế:

| Môi trường | Thời gian | `make check` |
|---|---|---|
| 3 máy lab | ~52 s | 124 PASS |
| 1 Mac giả lập 3 máy | 37 s | 124 PASS |

**Lệnh này nạp lại dữ liệu gốc, nên các dòng nhập tay sẽ mất.**

**Lần đầu build image cần Internet** để tải `postgres:18` và `iproute2`. Nên chạy `make up` ở nhà trước buổi bảo vệ. Image và dữ liệu nằm trong máy, chỉ mất khi chạy `make down`.

### Cách 2 — từng bước

```bash
# trên máy B:  make up MACHINE=B
# trên máy C:  make up MACHINE=C
# trên máy A:
make up MACHINE=A   # tayninh, dongnai, ref
make wait           # chờ B, C trả lời qua IP
make data           # chạy bộ sinh: data/lab/*.csv (bỏ qua nếu đã có)
make load           # nạp ref + chia mảnh vào 4 trạm + CHECK/sequence (~15 s)
make link           # postgres_fdw + view all_* ở tayninh
make check          # 3 quy tắc, PK/FK, jsonb ↔ quan hệ, Q1–Q5 = ref
make bench          # đo Q1–Q5 không trễ / trễ 30 ms → results/
make entry          # giao diện nhập liệu  http://192.168.80.201:8080
make dash           # dashboard            http://192.168.80.201:8090
```

### Các lệnh make

| Lệnh | Chạy ở | Việc |
|---|---|---|
| `up MACHINE=A\|B\|C` | máy tương ứng | build image, bật các trạm của máy |
| `ip` | mọi máy | in IP LAN của máy để điền `deploy.toml` |
| `setup` | A | tạo `.venv` (Python ≥ 3.11) + `psycopg` |
| `wait` | A | chờ mọi trạm sẵn sàng qua IP (tối đa 120 s) |
| `data` | A | sinh CSV bằng bộ sinh của giảng viên (không sửa) |
| `load` | A | nạp CSDL đối chứng, chia mảnh, nạp 4 trạm, thêm CHECK + sequence |
| `link` | A | tạo foreign server, schema `hcm/cantho/dongnai`, view `all_*` |
| `check` | A | in PASS/FAIL từng mục; exit ≠ 0 nếu có FAIL |
| `bench` | A | 5 lần/truy vấn, bỏ lần đầu, lấy trung vị → `results/results.csv` + `results/explain/` |
| `delay-on` / `delay-off` | A | thêm/bỏ 30 ms cho gói từ trung tâm tới trạm xa (`tc netem`) |
| `entry` | A | giao diện nhập liệu, cổng 8080 |
| `dash` | A | dashboard, cổng 8090 |
| `site-down SITE=hcm` / `site-up SITE=hcm` | máy chứa trạm (hcm: máy B) | tắt/bật container của trạm, dùng cho D8 |
| `all` | A | dựng toàn bộ sau khi B, C đã chạy `make up` |
| `down MACHINE=A\|B\|C` | máy tương ứng | xoá container **và volume dữ liệu** |

## 5. Kịch bản demo D1–D8

| Mã | Làm | Thấy |
|---|---|---|
| D1 | `make all`, mở dashboard | 4 ô xanh; số dòng mỗi mảnh đúng `results/n1_fragments.csv` |
| D2 | `make check` | toàn PASS: đầy đủ, tái tạo, rời nhau, PK, FK, jsonb ↔ quan hệ |
| D3 | `docker exec -i final_tayninh psql -U postgres hospital < sql/queries/q1.sql` (tương tự q2) | khớp ref; `EXPLAIN` Q1 không có Foreign Scan |
| D4 | Q3 | 1436 lượt; chạm cả 4 trạm vì bệnh nhân tỉnh khác khám ở bệnh viện Tây Ninh nằm ở trạm của tỉnh họ |
| D5 | Q4 (jsonb) và Q5 (`visit_cardio`) | cùng 7516 bệnh nhân |
| D6 | `make delay-on`, chạy lại Q1–Q3, `make delay-off` | Q1 gần như không đổi; Q2, Q3 tăng |
| D7 | Giao diện: 1 dòng vào trạm hcm (máy B), 1 dòng liên vùng, nút "thêm ngẫu nhiên 100 dòng" | dashboard đổi ≤ 2 s; Q3 thấy dòng mới; `make check` vẫn PASS |
| D8 | Trên máy B: `make site-down SITE=hcm` … `make site-up SITE=hcm` | ô hcm đỏ rồi xanh; nhập vào hcm báo lỗi, không ghi trạm khác; Q1 vẫn chạy, Q2 lỗi rồi chạy lại |

Đưa dữ liệu về trạng thái gốc sau demo: `make load && make link`.

## 6. Kết quả

Kết quả đo nằm trong [`results/`](results/):

- `results.csv`: Q1–Q5 × trễ 0/30 ms. Gồm trung vị, 5 lần đo, số trạm chạm, số dòng qua mạng.
- `explain/`: EXPLAIN (ANALYZE, VERBOSE) của Q1–Q5.
- `n1_fragments.csv`: số dòng mỗi mảnh.
- `n4_crossregion.csv`: tỉ lệ dòng liên vùng.
- `n5_storage.csv`: dung lượng jsonb so với bản quan hệ, có và không có GIN.

Đáp án đối chứng (CSDL tập trung):
- Q1 = 1464 lượt.
- Q2 tayninh 148.205.540.000 · hcm 155.980.326.500 · cantho 83.289.105.000 · dongnai 51.923.362.500.
- Q3 = 1436 lượt.
- Q4 = Q5 = 7516 bệnh nhân.

## 7. Sử dụng công cụ AI

Theo Mục 8 của đề, nhóm ghi rõ việc dùng AI:

- **Claude (Anthropic, qua Claude Code):** phân tích đề và giáo trình, đề xuất và phản biện thiết kế phân tán, viết `docs/design.html`, `NOTES.md`, README. Claude cũng chia task, review mã và chạy kiểm chứng trên máy thật.
- **Codex (OpenAI):** viết mã theo task trong `NOTES.md`: SQL, Makefile, các script Python/Bash, giao diện, dashboard.

Mọi quyết định thiết kế đều do nhóm thảo luận và chốt; lý do ghi trong `NOTES.md` mục *Decisions*. Mọi số liệu được kiểm lại bằng `make check` trên hệ thật.
