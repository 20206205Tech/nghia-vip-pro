#!/usr/bin/env bash
# Thử hết quy trình soạn trên Kong tạm: edit, curl, gọi qua Kong, save, check.
# Kết thúc thì trả kong.yaml về như cũ.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
headers=$(mktemp)
backup=$(mktemp)
cp gateway/kong.yaml "$backup"
trap 'bash gateway/gateway.sh stop; cat "$backup" > gateway/kong.yaml; rm -f "$headers" "$backup"' EXIT

# Bước chặn bí mật: các dòng này phải bị bắt
while IFS= read -r line; do
  printf 'plugins:\n%s\n' "$line" > "$headers"
  if bash gateway/gateway.sh scan "$headers" 2>/dev/null; then echo "Không bắt được: $line"; exit 1; fi
done <<'EOF'
      - Request-Kong-Secret:abc123
      - 'Authorization: Bearer abc'
      - X-Api-Key:abc
      Authorization: Bearer abc
      client_secret: abc
      password: "123"
  - key: abc
  key: |-
  url: https://user:pass@example.com
EOF
# Các dòng này không phải bí mật, không được bắt nhầm
cat > "$headers" <<'EOF'
plugins:
      - Request-Kong-Secret:${{ env "DECK_REQUEST_KONG_SECRET" }}
      - Request-Kong-Secret
      password: null
      secret_is_base64: false
      key_claim_name: kid
      key_names:
      hide_credentials: true
      header_name: request-id
      url: http://localhost:8001/status
EOF
bash gateway/gateway.sh scan "$headers"
echo "bước chặn bí mật: đạt"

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
# Gõ nhầm giá trị thật: save phải dừng, không ghi file và không in giá trị ra
plugin=$(curl -sSf "$api/services/test/plugins" -d name=http-log \
  -d config.http_endpoint=http://localhost:9 -d 'config.headers.X-Secret=gia-tri-that' | sed -E 's/.*"id":"([^"]+)".*/\1/')
if output=$(bash gateway/gateway.sh save 2>&1); then echo "save không chặn"; exit 1; fi
if [[ "$output" == *gia-tri-that* ]] || grep -q gia-tri-that gateway/kong.yaml; then echo "lộ giá trị"; exit 1; fi
cmp gateway/kong.yaml "$backup"
echo "save chặn giá trị thật: đạt"
curl -sSf -X DELETE "$api/plugins/$plugin"
bash gateway/gateway.sh save
grep -F 'X-Test:${{ env "DECK_TEST" }}' gateway/kong.yaml
grep -F 'name: test' gateway/kong.yaml
if grep local-secret gateway/kong.yaml; then exit 1; fi
bash gateway/gateway.sh check
echo "Đạt"
