#!/usr/bin/env bash
# Thử hết quy trình: ghép file, chặn lỗi, rồi edit, curl, gọi qua Kong, diff trên Kong tạm.
# Kết thúc thì trả kong.yaml và gateway/src về như cũ.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
headers=$(mktemp)
backup=$(mktemp)
cp gateway/kong.yaml "$backup"
extra=gateway/src/zz-test.yaml
trap 'rm -f "$extra"; bash gateway/gateway.sh stop; cat "$backup" > gateway/kong.yaml; rm -f "$headers" "$backup"' EXIT

# Ghép file: đủ môi trường, không còn <env>, file nguồn sai thì dừng và không đụng kong.yaml
printf '%s\n' '# envs: dev stg' 'services:' '- host: ${{ env "DECK_TEST_<ENV>" }}' '  name: test-<env>' > "$extra"
bash gateway/gateway.sh build
grep -F 'env "DECK_TEST_STG"' gateway/kong.yaml
if grep -E 'test-(test|prod)$|<(env|ENV)>' gateway/kong.yaml; then echo "Ghép sai môi trường"; exit 1; fi
cat "$backup" > gateway/kong.yaml
if bash gateway/gateway.sh check >/dev/null 2>&1; then echo "check không bắt kong.yaml chưa build"; exit 1; fi
while IFS= read -r content; do
  printf '%b' "$content" > "$extra"
  if bash gateway/gateway.sh build >/dev/null 2>&1; then echo "Không bắt được: $content"; exit 1; fi
  cmp gateway/kong.yaml "$backup"
done <<'EOF'
services:\n- host: a\n  name: x-<env>\n
# envs: dve\nservices:\n- host: a\n  name: x-<env>\n
# envs: dev stg\nservices:\n- host: a\n  name: x\n
services:\n- host: a\n  name: httpbin\n
services:\n- host: a\n
service:\n- name: x\n
services:\n- name: x\n  password: abc\n
EOF
rm "$extra"
bash gateway/gateway.sh build
cmp gateway/kong.yaml "$backup"
echo "ghép file: đạt"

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

# Xem trước thay đổi: đổi một chỗ thì báo sửa đúng một mục, không đổi thì báo 0
sed 's/minute: 300/minute: 301/' "$backup" > "$headers"
bash gateway/gateway.sh plan "$headers" > "$headers.plan"
cat "$headers.plan"
grep -q '^updating plugin rate-limiting' "$headers.plan"
grep -qE 'Updated: 1$' "$headers.plan"
rm "$headers.plan"
echo "xem trước thay đổi: đạt"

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
# Gõ nhầm giá trị thật: diff phải dừng và không in giá trị ra
plugin=$(curl -sSf "$api/services/test/plugins" -d name=http-log \
  -d config.http_endpoint=http://localhost:9 -d 'config.headers.X-Secret=gia-tri-that' | jq -r .id)
if output=$(bash gateway/gateway.sh diff 2>&1); then echo "diff không chặn"; exit 1; fi
if [[ "$output" == *gia-tri-that* ]]; then echo "lộ giá trị"; exit 1; fi
echo "diff chặn giá trị thật: đạt"
curl -sSf -X DELETE "$api/plugins/$plugin"
bash gateway/gateway.sh diff > "$headers"
grep -F 'X-Test:${{ env "DECK_TEST" }}' "$headers"
grep -E '^\+ +name: test$' "$headers"
if grep local-secret "$headers"; then exit 1; fi
cmp gateway/kong.yaml "$backup"
echo "Đạt"
