#!/usr/bin/env bash
# Liệt kê lỗi SonarCloud của một PR, hoặc của main nếu không ghi số PR. Còn lỗi thì thoát mã 1.
#   bash scripts/sonar/issues.sh 99
# Phải dùng lệnh này: check "SonarCloud" trên PR vẫn xanh khi còn lỗi nhỏ.
# Cần: curl, jq. Không cần khoá vì project công khai.
set -euo pipefail
pr="${1:-}"
api=https://sonarcloud.io/api
project=20206205Tech_nghia-vip-pro
scope="branch=main"
if [[ -n "$pr" ]]; then
  [[ "$pr" =~ ^[0-9]+$ ]] || { echo "Số PR không hợp lệ: $pr" >&2; exit 2; }
  scope="pullRequest=$pr"
  # Sonar phân tích xong commit mới nhất chưa? Chưa xong thì kết quả là của commit cũ
  head=$(git ls-remote origin "refs/pull/$pr/head" | cut -f1)
  analyzed=$(curl -sSf --max-time 20 "$api/project_pull_requests/list?project=$project" |
    jq -r --arg pr "$pr" '.pullRequests[] | select(.key == $pr) | .commit.sha // empty')
  [[ -n "$head" && "$head" = "$analyzed" ]] || { echo "Sonar chưa phân tích xong commit mới nhất của PR $pr, chờ rồi chạy lại" >&2; exit 2; }
fi
issues=$(curl -sSf --max-time 20 "$api/issues/search?componentKeys=$project&$scope&resolved=false&ps=500")
hotspots=$(curl -sSf --max-time 20 "$api/hotspots/search?projectKey=$project&$scope&status=TO_REVIEW&ps=500")
jq -r '.issues[] | "\(.severity) \(.rule) \(.component | split(":")[1]):\(.line // "-") \(.message)"' <<< "$issues"
jq -r '.hotspots[] | "HOTSPOT \(.component | split(":")[1]):\(.line // "-") \(.message)"' <<< "$hotspots"
total=$(($(jq .total <<< "$issues") + $(jq .paging.total <<< "$hotspots")))
echo "Sonar ${pr:+PR }${pr:-main}: $total lỗi"
[[ "$total" = 0 ]]
