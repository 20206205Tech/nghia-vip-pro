#!/usr/bin/env bash
# Ghép gateway/src/*.yaml thành một file cấu hình Kong, in ra stdout. Không cần Docker.
# Dùng: bash gateway/build.sh [thư mục nguồn]. Thường chạy qua: bash gateway/gateway.sh build
#
# File nguồn viết như YAML của Kong, thêm hai quy ước:
#   # envs: dev stg test   Mỗi mục trong file được nhân ra từng môi trường
#   <env>, <ENV>           Thay bằng dev, DEV...
# Dòng trống và dòng bắt đầu bằng # ở sát lề trái bị bỏ. Các mục được xếp theo tên như Kong xuất ra.
set -euo pipefail
export LC_ALL=C
src=${1:-"$(dirname "${BASH_SOURCE[0]}")/src"}
sections="plugins routes services upstreams"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for section in $sections; do mkdir "$tmp/$section"; done

files=("$src"/*.yaml)
[[ -e "${files[0]}" ]] || { echo "Không có file nào trong $src" >&2; exit 1; }

for file in "${files[@]}"; do
  envs=$(sed -n 's/^# envs: *//p' "$file")
  if [[ -z "$envs" ]] && grep -v '^#' "$file" | grep -qE '<(env|ENV)>'; then
    echo "$file dùng <env> nhưng thiếu dòng '# envs:'" >&2; exit 1
  fi
  for env in ${envs:--}; do
    [[ "$env" = - || "$env" =~ ^(dev|test|stg|prod)$ ]] || { echo "$file: môi trường lạ '$env'" >&2; exit 1; }
    # Tách từng mục ra một file: <tmp>/<phần>/<tên>
    sed -e '/^#/d' -e '/^[[:space:]]*$/d' -e "s/<env>/$env/g" -e "s/<ENV>/${env^^}/g" "$file" |
      awk -v tmp="$tmp" -v allowed=" $sections " -v file="$file" '
        function fail(text) { print file ": " text > "/dev/stderr"; failed = 1; exit 1 }
        function flush(  path) {
          if (item == "") return
          if (name == "") fail("có mục trong " section " thiếu name")
          if (name !~ /^[A-Za-z0-9._-]+$/) fail("tên không hợp lệ: " name)
          path = tmp "/" section "/" name
          if ((getline line < path) >= 0) fail("trùng tên trong " section ": " name)
          printf "%s", item > path
          close(path); item = ""; name = ""
        }
        /^[^ -]/ {
          flush()
          section = $0
          if (sub(/:$/, "", section) != 1 || index(allowed, " " section " ") == 0) fail("không hiểu dòng: " $0)
          next
        }
        section == "" { fail("dòng nằm ngoài các phần " allowed) }
        /^- / { flush() }
        /^(- |  )name: / { name = $0; sub(/^(- |  )name: /, "", name) }
        { item = item $0 "\n" }
        END { if (!failed) flush() }
      '
  done
done

echo '_format_version: "3.0"'
for section in $sections; do
  [[ -z "$(ls "$tmp/$section")" ]] || { echo "$section:"; cat "$tmp/$section"/*; }
done
