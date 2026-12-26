#!/usr/bin/env bash
# Cài dbmate bản cố định cho runner GitHub Actions (linux amd64), có kiểm tra checksum.
set -euo pipefail
version=v2.39.0
sha256=a11ed8783821c7b43bb00b5e9a25ff01114826576077c496907830d691ed7b5c
dir="${1:?Thiếu tham số: thư mục cài}"
mkdir -p "$dir"
curl --proto '=https' --proto-redir '=https' -sSfL --retry 3 -o "$dir/dbmate" "https://github.com/amacneil/dbmate/releases/download/$version/dbmate-linux-amd64"
echo "$sha256  $dir/dbmate" | sha256sum -c -
chmod +x "$dir/dbmate"
