#!/usr/bin/env bash
# Build image chạy thật rồi thử với giới hạn 512 MB RAM, 0.1 CPU như gói free của Render.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
image=gateway-test
secret=gia-tri-thu
log=$(mktemp)
config=$(mktemp)
trap 'docker rm -f "$image" >/dev/null 2>&1 || true; rm -f "$log" "$config"' EXIT
# Địa chỉ Neon và Supabase giả, ở đây không gọi tới
hosts=()
while read -r name; do hosts+=(-e "$name=neon.invalid"); done < <(grep -oE 'DECK_(NEON|SUPABASE)_[A-Z_]+' gateway/kong.yaml | sort -u)
docker build -q -f docker/gateway/Dockerfile -t "$image" .

if docker run --rm "${hosts[@]}" "$image" > "$log" 2>&1; then echo "Thiếu bí mật mà vẫn chạy"; exit 1; fi
grep 'Thiếu biến môi trường DECK_REQUEST_KONG_SECRET' "$log" || { cat "$log"; exit 1; }

# Thêm một route thử: plugin chỉ chạy khi request khớp route
yq '.services += [{"name": "image-test", "url": "http://127.0.0.1:9", "routes": [{"name": "image-test", "paths": ["/image-test"]}]}]' \
  gateway/kong.yaml > "$config"
chmod 644 "$config"
docker run -d --name "$image" -m 512m --cpus 0.1 -e PORT=12345 -e DECK_REQUEST_KONG_SECRET="$secret" "${hosts[@]}" \
  -v "$config:/gateway/kong.yaml:ro" -p 127.0.0.1:12345:12345 "$image" >/dev/null
start=$SECONDS
code=000
while [[ "$code" = 000 ]] && ((SECONDS - start < 150)); do
  code=$(curl -s -o /dev/null -m 5 -w '%{http_code}' http://localhost:12345/) || true
  [[ "$code" != 000 ]] || sleep 2
done
echo "khởi động sau $((SECONDS - start)) giây, đường dẫn không có route: $code"
bot=$(curl -s -o /dev/null -m 20 -w '%{http_code}' -A BadBot/1.0 http://localhost:12345/image-test)
echo "bot: $bot"
curl -s -o /dev/null -m 20 -D - http://localhost:12345/image-test | grep -i '^request-id:'
# Giới hạn 300 lần/phút tính riêng cho từng IP
remaining() { curl -s -o /dev/null -m 20 -D - -H "CF-Connecting-IP: $1" http://localhost:12345/image-test | tr -d '\r' | sed -nE 's/^ratelimit-remaining: //Ip'; }
limits="$(remaining 203.0.113.1) $(remaining 203.0.113.1) $(remaining 203.0.113.2)"
echo "lượt còn lại, IP 1 hai lần rồi IP 2: $limits"
[[ "$limits" = "299 298 299" ]]
big=$(head -c 11000000 /dev/zero | curl -s -o /dev/null -m 40 -w '%{http_code}' --data-binary @- http://localhost:12345/image-test) || true
favicon=$(curl -s -o /dev/null -m 20 -w '%{http_code}' http://localhost:12345/favicon.ico)
echo "gửi 11 MB: $big, favicon: $favicon"
[[ "$big" = 413 && "$favicon" = 200 ]]
# httpbin là dịch vụ bên ngoài, trả lại nguyên header nhận được: không được thấy bí mật của gateway.
# httpbin lỗi thì chỉ cảnh báo, không làm hỏng PR.
httpbin=$(curl -s -m 40 -o "$log" -w '%{http_code}' http://localhost:12345/api/httpbin/headers) || true
echo "httpbin: $httpbin"
if grep -qi -e "$secret" -e 'Request-Kong-Secret' "$log"; then echo "Lộ bí mật ra httpbin"; exit 1; fi
if [[ "$httpbin" = 200 ]]; then grep '"Host"' "$log"; else echo "::warning::httpbin.org trả $httpbin, chưa kiểm tra được"; fi
docker stats --no-stream --format 'RAM: {{.MemUsage}}' "$image"
docker exec "$image" grep -q "Request-Kong-Secret:$secret" /tmp/kong.yaml
if docker exec "$image" grep -qF '${{' /tmp/kong.yaml; then echo "Còn biến chưa điền"; exit 1; fi
docker logs "$image" > "$log" 2>&1
if [[ "$code" != 404 || "$bot" != 403 ]] || grep -q "$secret" "$log"; then tail -30 "$log" | sed "s/$secret/***/g"; exit 1; fi
# Admin API không được mở
if docker exec "$image" bash -c '</dev/tcp/127.0.0.1/8001' 2>/dev/null; then echo "Admin API đang mở"; exit 1; fi
echo "Đạt"
