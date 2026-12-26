# Kong chạy thật (Render hoặc nơi khác chạy được Docker). Không cần database: cấu hình lấy từ gateway/kong.yaml.
# Build từ thư mục gốc của repo: docker build -f docker/gateway/Dockerfile .
FROM kong:3.9.5

ENV KONG_DATABASE=off \
    KONG_DECLARATIVE_CONFIG=/tmp/kong.yaml \
    KONG_ADMIN_LISTEN=off \
    KONG_ADMIN_GUI_LISTEN=off \
    KONG_NGINX_WORKER_PROCESSES=1 \
    KONG_MEM_CACHE_SIZE=64m \
    KONG_PROXY_ACCESS_LOG=/dev/stdout \
    KONG_PROXY_ERROR_LOG=/dev/stderr

COPY gateway/kong.yaml /gateway/kong.yaml
COPY docker/gateway/start.sh /gateway/start.sh

USER kong
ENTRYPOINT ["bash", "/gateway/start.sh"]
