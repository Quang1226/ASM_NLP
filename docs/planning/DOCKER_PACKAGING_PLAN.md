# Kế hoạch đóng gói Docker và chạy trên mọi máy — còn lại sau lần build thất bại

**Lập ngày:** 03/11/2026. **Trạng thái (cập nhật cùng ngày): hoàn tất trên máy Mac arm64; chưa commit.**

Kết quả khi thực hiện lại: build lần 4 thành công, nhưng image 3,69 GB vì `snapshot_download` kéo cả bản ONNX/OpenVINO/TF của encoder (889 MB). Đã sửa bằng cách chỉ tải 10 file cần dùng vào `/opt/encoder` và cho `load_encoder()` đọc biến `INTENT_ENCODER_DIR` (thay đổi nhỏ trong `src/intent_support/experiments/g3_embedding.py`, không đổi model). Image cuối: **2,09 GB**.

Đã kiểm tra: health `ready: true`; 7 câu kiểm tra đúng hành động và KB; `/`, `/admin` trả 200, `/api/nope` 404, admin không token 401; 27 mục KB; dữ liệu giữ nguyên sau `compose down` rồi `up`; chạy `--network none` vẫn `ready: true`. So với bản native (torch 2.11.0) trên 29 câu: 0 khác biệt về hành động, intent và KB, sai khác xác suất và cosine tối đa 1e-6. Cổng 8000 bị container `vnj_backend` chiếm nên compose có biến `DEMO_PORT`. Chưa thử trên Windows. Phần dưới giữ nguyên làm hồ sơ kế hoạch ban đầu.

## 1. Hiện trạng

### Đã xong và đã kiểm chứng (trên máy Mac, không dùng Docker)

| Hạng mục | Kết quả |
| --- | --- |
| FastAPI phục vụ frontend đã build (`/`, `/admin`, `/assets/*`, `/favicon.svg`) | Chạy được với model thật; `/api/health` trả `ready: true` |
| Đọc `.env` ở thư mục gốc, không ghi đè biến môi trường có sẵn | Có test; đăng nhập admin bằng `.env` thành công |
| Đường dẫn `/api/...` sai vẫn trả 404 JSON; không đọc được file ngoài thư mục `dist` | Có test |
| Bộ test | 23 test pass |
| `.gitattributes` giữ nguyên LF (các CSV giữ nguyên byte) để hash không đổi trên Windows | `git ls-files --eol` không đổi file nào |
| `docs/RUN_GUIDE.md` (Docker, native macOS, native Windows, kiểm tra, xử lý lỗi) | Đã viết, chưa có ai chạy theo trên Windows |

### Đã viết nhưng chưa kiểm chứng

- `Dockerfile`, `docker-compose.yml`, `.dockerignore`: **chưa có lần build nào thành công**, nên chưa chạy container.
- Phần "Run the demo" mới thêm vào `README.md`.

### File chưa commit

`.env.example`, `.gitattributes`, `README.md`, `backend/main.py`, `tests/test_g4_api.py`, `reports/g5/report_en_full.md` (đổi link commit), `Dockerfile`, `docker-compose.yml`, `.dockerignore`, `docs/RUN_GUIDE.md`.

## 2. Quyết định đã chốt

1. **Không đưa lên cloud.** Dùng Docker để người khác chạy local; nếu cần link công khai thì làm sau, như phần thêm.
2. **FastAPI phục vụ luôn frontend:** một tiến trình, một cổng 8000.
3. **Không có API key.** Dự án không gọi Groq hay LLM nào. `.env` chỉ chứa tên và mật khẩu admin. Không đưa khóa hay mật khẩu vào báo cáo.
4. **Model và bank embedding là file gốc đã commit** (`artifacts/g3/E5_classifier.joblib`, `train-8f31….npy`, `.json`), nên hash luôn khớp.
5. **Trong image dùng torch CPU 2.14.1.** Lý do ở mục 3.

## 3. Vì sao build thất bại và vì sao đổi torch

| Lần | Thời gian | Nguyên nhân |
| --- | --- | --- |
| 1 | 15 phút | `pip install -r requirements.txt` kéo `torch==2.11.0` từ PyPI cùng **thư viện CUDA của NVIDIA** (cudnn 434 MB, cuda toolkit...), kể cả trên arm64. Mạng chỉ 1–3 MB/s, rồi bạn đổi mạng nên tiến trình bị hủy. |
| 2 | 6 phút 44 giây | Đã bỏ CUDA. Lỗi `ReadTimeoutError` khi tải torch CPU (159 MB) từ `download-r2.pytorch.org`. Lỗi mạng, không phải lỗi code. |
| 3 | bị dừng theo yêu cầu | Đã thêm `PIP_DEFAULT_TIMEOUT=120`, `PIP_RETRIES=10` và bộ nhớ đệm pip (`--mount=type=cache`). |

- Demo luôn chạy bằng CPU (`device="cpu"`), nên CUDA không cần thiết.
- Kênh CPU của PyTorch không còn `torch 2.11.0` (hiện có 2.14.1, 2.15.0 cho cp312 trên cả `aarch64` và `x86_64`). Vì vậy image dùng **2.14.1+cpu**; các gói khác giữ đúng pin trong `requirements.txt`.
- Chỉ **vector truy vấn** đi qua bản torch mới. Bank train là file gốc. Sai khác dự kiến cỡ 1e-6; cần kiểm tra thực tế (mục 4, bước 6).

## 4. Các bước thực hiện khi mạng ổn định

Chạy từ thư mục gốc dự án. Docker Desktop cần đang chạy (tôi đã bật nó trong phiên này; có thể thoát khi không dùng).

1. **Kiểm tra mạng và dung lượng**

   ```bash
   curl -I https://download.pytorch.org/whl/cpu/torch/ | head -1   # phải trả 200
   docker system df                                                  # còn trống ít nhất ~6 GB
   ```

   Nên dọn cache cũ (chiếm khoảng 12,8 GB, trong đó có phần CUDA không dùng đến): `docker builder prune` sau khi chắc chắn không cần các build khác.

2. **Build**

   ```bash
   docker build -t demo-tech-store .
   ```

   Kỳ vọng: thành công trong khoảng 5–15 phút trên mạng tốt, image **khoảng 1,5–2,5 GB** (ghi lại số thật). Nếu lỗi timeout, chạy lại đúng lệnh: bộ nhớ đệm pip giữ các gói đã tải.

3. **Chạy bằng Compose**

   ```bash
   cp .env.example .env   # điền tên và mật khẩu admin giả để thử
   docker compose up
   ```

   Mở <http://localhost:8000>. `docker compose ps` phải báo `healthy` sau tối đa một phút.

4. **Kiểm tra chức năng** (bảng trong `docs/RUN_GUIDE.md`)

   | Câu hỏi | Hành động | KB |
   | --- | --- | --- |
   | What shipping options do you offer for a graphics card? | guide | KB-DELIVERY-OPTIONS |
   | My laptop order says pending. What does that mean? | clarify | KB-CLARIFY |
   | Explain the causes of the French Revolution. | scope_boundary | KB-SCOPE |
   | I want to talk to a real support person about my damaged graphics card. | handoff | KB-HUMAN-AGENT |
   | where is my order | guide | KB-TRACK-ORDER |
   | where is my refund | guide | KB-TRACK-REFUND |
   | I don't want to cancel my order | clarify | KB-CLARIFY |

   Đăng nhập `/admin`; kho tri thức có 27 mục.

5. **Chạy offline và lưu dữ liệu**

   ```bash
   docker run --rm --network none -p 8000:8000 demo-tech-store   # không mạng vẫn ready: true
   docker compose down && docker compose up                       # dữ liệu trong volume còn nguyên
   docker compose down -v                                         # xóa volume
   ```

6. **So sánh số với bản trên máy** (chấp nhận sai khác xác suất ≤ 1e-4 và hành động giống nhau)

   - Lấy xác suất, `nearest_train_cosine` và hành động của khoảng 20 câu (các câu ở bước 4, thêm vài câu trong `reports/g3/challenge_final_predictions.csv` chỉ để so sánh, không để chọn lại ngưỡng).
   - Chạy qua container và qua bản native (`.venv`, torch 2.11.0), so từng giá trị.
   - Nếu hành động đổi ở câu nào, ghi lại câu đó, tìm nguyên nhân và quyết định: ghim torch khác (2.15.0) hoặc dùng bản PyPI kèm CUDA, chấp nhận image lớn hơn.

7. **Cập nhật tài liệu cho khớp thực tế:** số đo image, ghi chú torch 2.14.1+cpu trong README và `docs/RUN_GUIDE.md`, rồi chạy lại `pytest -q`.

8. **Commit và push** các file ở mục 1 (nhớ `git add -A`). Sau đó thay link commit trong `reports/g5/report_en_full.md` bằng commit cuối.

## 5. Phương án dự phòng nếu mạng vẫn chậm hoặc đứt

| Tình huống | Cách xử lý |
| --- | --- |
| Tải torch từ PyTorch bị timeout lặp lại | Tải sẵn wheel trên máy Mac rồi `COPY` vào image: `pip download torch==2.14.1 --index-url https://download.pytorch.org/whl/cpu --only-binary=:all: --platform manylinux_2_28_aarch64 --python-version 3.12 --no-deps -d wheels/`, rồi `pip install wheels/*.whl` trong Dockerfile. Cần thêm bản `x86_64` cho máy Windows Intel/AMD. |
| Docker Hub hoặc PyPI chậm | Thử mạng khác (điện thoại phát wifi), hoặc đổi sang gương PyPI gần hơn bằng `PIP_INDEX_URL` làm build arg. |
| Build treo ở bước tải encoder | Chạy `docker build` với mạng ổn định lần đầu; encoder (91 MB) nằm trong lớp image nên chỉ tải một lần. |
| Xác suất lệch đáng kể ở bước 6 | Ghim torch khác, hoặc dùng bản PyPI (có CUDA, image lớn) cho đúng bản đã đóng băng. |
| Docker quá nặng với người chấm | Giữ cách chạy native trong `docs/RUN_GUIDE.md` làm phương án chính; Docker chỉ là phương án nhanh. Đây vẫn đủ cho yêu cầu tái lập của đề. |

## 6. Giới hạn cần nói rõ trong tài liệu hoặc với giáo viên

- Image build trên Mac Apple Silicon là `arm64`. Không gửi file image cho máy Windows Intel/AMD (`amd64`); người dùng sẽ tự build từ mã nguồn bằng `docker compose up --build`, hoặc cần đẩy image đa kiến trúc lên một registry (cần tài khoản của bạn, chưa làm).
- Chưa thử trên Windows. Cần một người (hoặc bạn trên máy Windows) chạy `docs/RUN_GUIDE.md`, đặc biệt Option A với Docker Desktop (WSL 2) và Option B với PowerShell. Điểm đáng chú ý: hash file khi clone (đã có `.gitattributes`), `py -3.12`, quyền chạy script.
- Lần chạy đầu tiên cần Internet để tải image, pip và encoder.

## 7. Việc G5 còn lại, độc lập với Docker

- [ ] Quay và đăng video demo (có thể quay bằng bản native đang chạy được).
- [ ] Tên và mã sinh viên; build PDF cuối; kiểm tra số liệu và link.
- [ ] Xác nhận với giảng viên cách nộp (Google Form một tệp ≤ 100 MB hay thư mục Drive) và quy cách có cho đặt link GitHub/video trong PDF không.
- [ ] Push và đặt link commit cuối trong báo cáo.

## 8. Mốc thời gian

Hạn chính thức 30/11/2026. Đề xuất: hoàn tất Docker và kiểm tra trước 10/11; quay video trước 15/11; chốt báo cáo và gói nộp trước 28/11; 29/11 dành sửa lỗi. Nếu Docker chưa chạy ổn đến 10/11 thì cắt phần Docker và dùng hướng dẫn native (mục 5, dòng cuối).
