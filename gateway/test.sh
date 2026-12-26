#!/usr/bin/env bash
# Thử hết quy trình soạn trên Kong tạm: edit, curl, gọi qua Kong, save, check.
# Kết thúc thì trả kong.yaml về như cũ.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
headers=$(mktemp)
backup=$(mktemp)
cp gateway/kong.yaml "$backup"
trap 'bash gateway/gateway.sh stop; cat "$backup" > gateway/kong.yaml; rm -f "$headers" "$backup"' EXIT

bash gateway/gateway.sh edit
api=http://localhost:8001
curl -sSf -o /dev/null "$api/services" -d name=test -d url=http://localhost:8001/status
curl -sSf -o /dev/null "$api/services/test/routes" -d name=test -d 'paths[]=/test'
curl -sSf -o /dev/null "$api/services/test/plugins" -d name=request-transformer \
  -d 'config.add.headers=X-Test:local-secret-DECK_TEST'
for _ in $(seq 20); do
  code=$(curl -s -o /dev/null -D "$headers" -w '%{http_code}' http://localhost:8000/test)
  [[ "$code" = 200 ]] && break
  sleep 1
done
echo "gọi thường: $code"
bot=$(curl -s -o /dev/null -w '%{http_code}' -A BadBot/1.0 http://localhost:8000/test)
echo "bot: $bot"
[[ "$code" = 200 && "$bot" = 403 ]]
grep -i '^request-id:' "$headers"
bash gateway/gateway.sh save
grep -F 'X-Test:${{ env "DECK_TEST" }}' gateway/kong.yaml
grep -F 'name: test' gateway/kong.yaml
if grep local-secret gateway/kong.yaml; then exit 1; fi
bash gateway/gateway.sh check
echo "Đạt"
