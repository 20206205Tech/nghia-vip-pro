# AGENTS.md

Hướng dẫn cho agent (Claude Code, Codex, ...) làm việc trong repo `nghia-vip-pro`.
Viết commit, PR, tài liệu và comment bằng tiếng Việt.

## Cấu trúc repo

| Thư mục | Nội dung |
|---|---|
| `code/infra/terraform/<module>` | Mỗi module Terraform một thư mục: `hookdeck`, `neon`, `supabase`, `azure` (đang comment, chưa dùng), `xxxx` (mẫu để copy, không chạy) |
| `.github/workflows/terraform.yml` | Workflow dùng chung: plan khi có PR vào `dev`/`stg`/`main`, apply khi push `main` |
| `.github/workflows/terraform-<module>.yml` | Workflow của từng module, chỉ gọi `terraform.yml` |
| `.github/workflows/supabase-ids.yml` | Chạy mỗi ngày: xem Project ID và ping `/auth/v1/authorize` để Supabase Free không bị tạm dừng |
| `.github/workflows/playwright-e2e.yml` | Chạy tay test E2E Playwright cho `dev`/`stg`/`test` |
| `scripts/infra/terraform` | `doppler-tf-env.sh`: lấy secret từ Doppler thành `TF_VAR_*` |
| `scripts/infra/telegram` | Script tạo topic Telegram |
| `tests/` | Playwright: codegen (`npm run codegen`, bản ghi trong `tests/temp`) và E2E (`npm run test:e2e`, 5 user trong `tests/fixtures/users.ts`) |
| `docs/` | Tài liệu, xem bên dưới |

## Secret

- Mọi secret nằm trong **Doppler** (project `nghia-vip-pro-infra`). GitHub chỉ có `DOPPLER_TOKEN`.
- Không commit secret, `.env`, `tests/playwright/.auth/`.
- Secret theo môi trường dùng hậu tố: `_DEV`, `_STG`, `_TEST`, `_PROD`.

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

1. Tạo nhánh `feature/<tên>` từ `origin/dev`, commit (kèm dòng mới trong `docs/time.md`), push.
2. Tạo merge request **lần lượt**: `feature/<tên>` → `dev`, sau khi merge thì `dev` → `stg`, rồi `stg` → `main`.
3. Mỗi merge request: **chờ chủ repo approve**. Không tự merge.
4. Trước khi merge, xem GitHub Actions:
   - Các check (vd. `neon`, `SonarCloud`) phải `SUCCESS`.
   - Log `terraform plan`: chỉ có `to add` như mong đợi, `0 to destroy`.
5. Merge bằng `gh pr merge <số> --merge`.
6. Sau khi merge vào `main`, xem workflow `terraform-*` apply: `Apply complete!`.

## Terraform

- State lưu trên Terraform Cloud (org `nghia-vip-pro`), workspace chạy chế độ Local.
- Module mới: copy `code/infra/terraform/xxxx`, thêm `terraform-<module>.yml` gọi `terraform.yml`.
- Biến khai báo trong `variables.tf` sẽ được `doppler-tf-env.sh` lấy từ Doppler cùng tên.
