#!/usr/bin/env bash
# Kiểm tra tên file migration, không cần database. Tên đúng: YYYYMMDDHHMMSS_<mo_ta>.sql
#   - version (14 số đầu) là thời gian có thật và không trùng: dbmate chỉ nhìn version,
#     hai file trùng version thì một file bị bỏ qua hoặc lỗi
#   - file nằm ngay trong <database>/: dbmate không đọc thư mục con, file ở đó bị bỏ qua mà không báo lỗi
#   - phần mô tả không trùng nhau, kể cả chỉ khác dấu gạch dưới (create_feedback / createfeedback)
set -euo pipefail
root="${1:-database/migrations}"
failed=0
fail() {
  local file=$1 message=$2
  echo "::error file=$file::$message"
  failed=1
}

for dir in "$root"/*/; do
  dir="${dir%/}"
  declare -A versions=() names=()
  while IFS= read -r file; do
    base=$(basename "$file")
    [[ "$(dirname "$file")" = "$dir" ]] || fail "$file" "$base phải nằm ngay trong $dir, dbmate không đọc thư mục con"
    if [[ ! "$base" =~ ^([0-9]{14})_([a-z0-9]+(_[a-z0-9]+)*)\.sql$ ]]; then
      fail "$file" "$base sai mẫu YYYYMMDDHHMMSS_mo_ta.sql (chữ thường không dấu, số, gạch dưới)"
      continue
    fi
    version="${BASH_REMATCH[1]}" name="${BASH_REMATCH[2]//_/}"
    time="${version:0:4}-${version:4:2}-${version:6:2} ${version:8:2}:${version:10:2}:${version:12:2}"
    date -u -d "$time" >/dev/null 2>&1 || fail "$file" "$base: $version không phải thời gian hợp lệ"
    [[ -z "${versions[$version]:-}" ]] || fail "$file" "$base trùng version với ${versions[$version]}"
    [[ -z "${names[$name]:-}" ]] || fail "$file" "$base trùng tên với ${names[$name]}, hãy đặt tên nói rõ thay đổi"
    versions[$version]=$base
    names[$name]=$base
  done < <(find "$dir" -mindepth 1 -type f | sort)
  unset versions names
done
[[ "$failed" = 0 ]] && echo "Tên file migration đạt"
exit "$failed"
