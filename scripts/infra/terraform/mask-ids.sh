#!/usr/bin/env bash
# Che ID tài nguyên trong log Terraform, vì log GitHub Actions của repo công khai ai cũng đọc được.
# Terraform luôn in [id=...] và không có tuỳ chọn tắt; sensitive chỉ che được output và biến.
#   terraform plan 2>&1 | bash scripts/infra/terraform/mask-ids.sh
# Lần lượt: [id=...], thuộc tính id / *_id / project_ref, ID Supabase (20 chữ thường), ID Neon (tu-tu-12345678)
set -euo pipefail
sed -uE \
  -e 's/\[id=[^]]*\]/[id=***]/g' \
  -e '/region_id/! s/\b(([a-z_]+_)?id|project_ref)("?[[:space:]]*=[[:space:]]*)"[^"]*"/\1\3"***"/g' \
  -e 's/("|\/\/)[a-z]{20}("|\.supabase\.)/\1***\2/g' \
  -e 's/\b(org-)?[a-z]+-[a-z]+-[0-9]{8}\b/***/g'
