# AGENTS.md

Hướng dẫn cho agent (Claude Code, Codex, ...) làm việc trong repo `nghia-vip-pro`.
Viết commit, PR, tài liệu và comment bằng tiếng Việt.

## Cấu trúc repo

| Thư mục | Nội dung |
|---|---|
| `code/infra/terraform/<module>` | Mỗi module Terraform một thư mục: `hookdeck`, `neon`, `supabase`, `azure` (đang comment, chưa dùng; workflow tắt bằng tên `terraform-azure.yml.disabled`), `xxxx` (mẫu để copy, không chạy) |
| `.github/workflows/terraform.yml` | Workflow dùng chung: plan khi có PR vào `dev`/`stg`/`main`, apply khi push `main` |
| `.github/workflows/terraform-<module>.yml` | Workflow của từng module, chỉ gọi `terraform.yml` |
| `.github/workflows/supabase-ids.yml` | Chạy 2 lần mỗi ngày: ping auth và `select 1` để Supabase Free không bị tạm dừng. Tra project theo tên `nghia-vip-<env>`, không ghi Project ID trong mã |
| `database/migrations/<database>` | Migration dbmate. PR chạy thử trên Postgres tạm; merge `main` chạy localhost → dev → stg; prod chạy tay ở workflow `db-migrate`. Workflow này cũng bật Neon Data API, nhận token đăng nhập của Supabase cùng môi trường. Không sửa bảng bằng tay trên Neon, không sửa file đã chạy |
| `database/migrations/service-user-setting` | Cài đặt của user (`settings`: khoá, giá trị). Chỉ user đã đăng nhập, mỗi người chỉ thấy của mình; khách ẩn danh bị chặn bằng claim `is_anonymous` |
| `database/migrations/service-motorbike` | Tiến độ ôn thi A1 (`answers`, `exam_results`) của trang `nghiavv58/motorbike`. Quyền như `service-user-setting`, thêm quyền xoá tiến độ của mình |
| `.github/workflows/api-test.yml` | Sau mỗi lần migrate: thử thật API góp ý, cài đặt của user, tiến độ motorbike và đăng nhập trên localhost, dev, stg (khách ẩn danh, hai user, gọi thẳng Neon và qua Kong), rồi dọn sạch. Riêng dev còn thử đăng ký bằng email: gửi thư tới `<Gmail gửi thư>+test…`, đọc lại qua IMAP bằng `SMTP_USERNAME_DEV`, `SMTP_PASSWORD_DEV` rồi bấm link. Test nằm ở `tests/api/*.spec.ts` (Playwright, không mở trình duyệt), thêm API mới thì thêm file spec |
| `.github/workflows/playwright-e2e.yml` | Chạy tay test E2E Playwright cho `localhost`/`dev`/`stg` |
| `.github/workflows/gitleaks.yml` | Quét bí mật bị commit nhầm: PR quét commit của PR, `main` quét toàn bộ lịch sử. Báo đỏ thì phải đổi giá trị mới, xoá khỏi code là chưa đủ |
| `.github/workflows/trivy.yml` | Tìm lỗ hổng thư viện và cấu hình không an toàn: PR báo đỏ khi có lỗi HIGH / CRITICAL đã có bản vá; hằng tuần quét thêm image Kong |
| `.github/workflows/render-deploy.yml` | Cấu hình Kong đổi trên `main`: tự điền tên máy Neon vào Render, deploy, chờ xong rồi gọi thử. Cần `RENDER_API_KEY` trong Doppler |
| `gateway/kong.yaml` | Cấu hình Kong, nguồn duy nhất, do Kong sinh ra. Không sửa tay: `bash gateway/gateway.sh edit`, dùng curl hoặc Kong Manager, rồi `save`. `docker/gateway/docker-compose.yml` là Kong tạm để soạn; `docker/gateway/Dockerfile` là Kong chạy thật (Render), không cần database, bí mật lấy từ biến `DECK_*`. `/localhost/feedback`, `/dev/feedback`, `/stg/feedback`, `/prod/feedback` (chỉ POST) đi tới Neon Data API, tên máy Neon ở `DECK_NEON_FEEDBACK_HOST_<ENV>`. `/localhost/user-settings`, `/dev/user-settings`, `/stg/user-settings` (GET đọc, POST lưu hoặc ghi đè) đi tới cài đặt của user, tên máy ở `DECK_NEON_USER_SETTING_HOST_<ENV>`. `/<env>/motorbike/answers`, `/<env>/motorbike/exams` (GET, POST, DELETE; localhost, dev, stg) đi tới tiến độ ôn thi. `/<env>/auth` (localhost, dev, stg) đi tới Supabase Auth, Kong tự thêm khoá anon. Web nào được gọi: danh sách `origins` của plugin `cors` |
| `scripts/infra/terraform` | `doppler-tf-env.sh`: lấy secret từ Doppler thành `TF_VAR_*` |
| `scripts/infra/telegram` | Script tạo topic Telegram |
| `tests/` | Playwright: codegen (`npm run codegen`, bản ghi trong `tests/temp`) và E2E (`npm run test:e2e`, 5 user trong `tests/fixtures/users.ts`), test API (`E2E_ENV=dev doppler run -- npm run test:api`) |
| `docs/` | Tài liệu, xem bên dưới |

## Môi trường

Thứ tự: `localhost` → `dev` → `stg` → `prod`. Chức năng mới làm và thử trên `localhost` trước.

- `localhost` là project Neon, Supabase riêng trên cloud, dành cho code đang chạy ở máy. Không phải database cài trên máy.
- Chạy migration từ nhánh đang làm: `bash scripts/db/migrate.sh <database> localhost migrate`, xong thì `bash scripts/db/data-api.sh <database> localhost refresh`.
- Cần sửa file migration đã chạy trên `localhost` mà chưa merge: `rollback` trước, sửa, rồi `migrate` lại.

## Secret

- Mọi secret nằm trong **Doppler** (project `nghia-vip-pro-infra`). GitHub chỉ có `DOPPLER_TOKEN`.
- Không commit secret, `.env`, `tests/playwright/.auth/`.
- Secret theo môi trường dùng hậu tố: `_LOCALHOST`, `_DEV`, `_STG`, `_PROD`.
- Không tạo secret E2E cho prod (`E2E_*_PROD`).

## Test E2E: không bao giờ chạy trên prod

- Chỉ chạy trên `localhost`, `dev`, `stg`. Chặn ở 2 chỗ, không được bỏ:
  - workflow `playwright-e2e.yml`: bước `Block prod` và danh sách `options`;
  - `tests/fixtures/allowed-env.ts`: `ALLOWED_E2E_ENVS`, bắt buộc có `E2E_ENV` (dùng chung cho test E2E và test API).
- Không thêm `prod` vào hai danh sách trên, không trỏ `SUPABASE_URL` của test vào project prod.
- Chạy local: đặt `E2E_ENV=localhost` (hoặc `dev`, `stg`) trong `tests/.env`.

## SonarCloud

- Dùng Automatic Analysis, cấu hình trong `.sonarcloud.properties`.
- **Mỗi lần push lên PR, trước khi báo xong hoặc nhờ approve: chạy `bash scripts/sonar/issues.sh <số PR>`, phải ra `0 lỗi`.** Check SonarCloud màu xanh chưa đủ, nó vẫn xanh khi còn lỗi nhỏ. Còn lỗi thì sửa trong cùng PR; không sửa được thì ghi lý do trong PR và báo chủ repo.
- Quality Gate phải pass trước khi merge. Sửa lỗi thật trước; chỉ thêm `sonar.exclusions` cho code chỉ chạy local (như `tests/scripts`, `tests/temp`) và ghi lý do.

## Thư mục `docs/`

| Đường dẫn | Dùng để |
|---|---|
| `docs/time.md` | Nhật ký thay đổi, mỗi chức năng một dòng |
| `docs/note/` | Ghi chú/quy ước của chủ repo, tên file `YYYY_MM_DD_HH_MM_SS_<micro>.md`. Đọc trước khi làm việc |
| `docs/tasks/` | Danh sách việc cần làm |

### Cập nhật `docs/time.md`

Mỗi nhánh `feature/*` phải thêm **một dòng vào cuối** `docs/time.md`, commit trong cùng nhánh:

```
YYYY_MM_DD_HH_MM_SS: <chức năng đã làm>
```

- Giờ Việt Nam (+07:00), ví dụ lấy bằng `date '+%Y_%m_%d_%H_%M_%S'`.
- Mô tả ngắn, tiếng Việt, nói chức năng chứ không nói tên file.
- Không sửa hay xoá các dòng cũ.

### Thêm ghi chú vào `docs/note/`

Chỉ khi chủ repo yêu cầu. Tạo file mới, không sửa file cũ trừ khi được yêu cầu.

## Quy trình merge request

Chi tiết trong `docs/note/2026_11_13_22_43_55_441769.md`:

1. Tạo nhánh `feature/<tên>` từ `origin/main`, commit (kèm dòng mới trong `docs/time.md`), push.
2. Mở **một** merge request `feature/<tên>` → `main`.
   - Không cần qua `dev`, `stg`: hai nhánh này chưa deploy gì, Terraform chỉ apply ở `main`.
   - Khi có app deploy riêng cho dev/stg thì xem lại quy trình này.
3. Mỗi merge request: **chờ chủ repo approve**. Không tự merge. Push commit mới sẽ làm mất approve, phải chờ approve lại.
4. Trước khi merge, xem GitHub Actions:
   - Các check (vd. `neon`, `SonarCloud`) phải `SUCCESS`.
   - Log `terraform plan`: chỉ có `to add` như mong đợi, `0 to destroy`.
5. Merge bằng `gh pr merge <số> --merge`.
6. Sau khi merge vào `main`, xem workflow `terraform-*` apply: `Apply complete!`.

## Dependabot

- PR của Dependabot không đọc được secret của Actions, nên check `terraform plan` fail với `Doppler Error: Invalid Auth token`. Đây không phải kết quả plan.
- Muốn có plan: thêm `DOPPLER_TOKEN` vào *Settings → Secrets and variables → Dependabot*, hoặc chạy `terraform plan` ở máy local trên nhánh của Dependabot.
- Nâng major version provider: đọc migration guide, chỉ merge khi plan `0 to change, 0 to destroy`.

## Terraform

- State lưu trên Terraform Cloud (org `nghia-vip-pro`), workspace chạy chế độ Local.
- Module mới: copy `code/infra/terraform/xxxx`, thêm `terraform-<module>.yml` gọi `terraform.yml`.
- Tắt workflow của module chưa dùng: đổi đuôi thành `.yml.disabled`. Không comment toàn bộ file `.yml` (GitHub báo workflow không hợp lệ và fail ở mỗi lần push).
- Log Actions công khai: `mask-ids.sh` che ID tài nguyên trong plan / apply. Output chứa ID hoặc địa chỉ project phải có `sensitive = true`.
- Biến khai báo trong `variables.tf` sẽ được `doppler-tf-env.sh` lấy từ Doppler cùng tên.
