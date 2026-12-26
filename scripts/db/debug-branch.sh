#!/usr/bin/env bash
# TẠM: tìm cách Neon Data API truyền mã user, trên một nhánh Neon tạm của dev. Xong thì xoá nhánh.
set -euo pipefail
source scripts/db/neon.sh
id=$(neon_project_id service-feedback-dev); base="https://console.neon.tech/api/v2/projects/$id"
parent=$(neon "/projects/$id/branches" | jq -r 'first(.branches[] | select(.default)) | .id')
send() { curl -sS --max-time 60 -X "$1" -H "@$tmp/neon" -H 'Content-Type: application/json' ${3:+-d "$3"} "$base$2"; }
token=$(doppler secrets get SUPABASE_ACCESS_TOKEN_DEV --plain); mask "$token"
(umask 077; printf 'Authorization: Bearer %s\n' "$token" > "$tmp/supabase")
m=https://api.supabase.com/v1/projects
ref=$(curl -sSf -H "@$tmp/supabase" $m | jq -r '.[] | select(.name=="nghia-vip-dev") | .id'); mask "$ref"
keys=$(curl -sSf -H "@$tmp/supabase" "$m/$ref/api-keys?reveal=true")
anon=$(jq -r 'first(.[]|select(.name=="anon")|.api_key)' <<< "$keys"); mask "$anon"
service=$(jq -r 'first(.[]|select(.name=="service_role")|.api_key)' <<< "$keys"); mask "$service"
br=""; user=""
cleanup() {
  [[ -z "$br" ]] || echo "xoá nhánh tạm: $(send DELETE "/branches/$br" | jq -r '.branch.name // .message')"
  [[ -z "$user" ]] || curl -sSf -o /dev/null -X DELETE -H "apikey: $service" -H "Authorization: Bearer $service" "https://$ref.supabase.co/auth/v1/admin/users/$user" && echo "xoá khách thử"
  rm -rf "$tmp"
}
trap cleanup EXIT
send POST /branches "$(jq -nc --arg p "$parent" --arg n "debug-data-api-$(date +%s)" '{branch:{name:$n,parent_id:$p},endpoints:[{type:"read_write"}]}')" > "$tmp/br"
br=$(jq -r '.branch.id // empty' "$tmp/br"); [[ -n "$br" && "$br" != "$parent" ]] || { jq -r .message "$tmp/br"; br=""; exit 1; }
echo "đã tạo nhánh tạm"
for _ in $(seq 20); do [[ $(neon "/projects/$id/branches/$br" | jq -r .branch.current_state) = ready ]] && break; sleep 2; done
for _ in $(seq 10); do
  send POST "/branches/$br/data-api/neondb" "$(jq -nc --arg j "https://$ref.supabase.co/auth/v1/.well-known/jwks.json" '{auth_provider:"external",provider_name:"Supabase",jwks_url:$j,jwt_audience:"authenticated",add_default_grants:false}')" > "$tmp/da"
  api=$(jq -r '.url // empty' "$tmp/da"); [[ -n "$api" ]] && break; jq -r .message "$tmp/da"; sleep 3
done
[[ -n "$api" ]] || api=$(neon "/projects/$id/branches/$br/data-api/neondb" | jq -r .url); mask "$api"
db=$(neon "/projects/$id/connection_uri?branch_id=$br&database_name=neondb&role_name=neondb_owner&pooled=false" | jq -r .uri); mask "$db"
PGPASSWORD=$(sed -nE 's#^[^:]+://[^:]+:([^@]+)@.*#\1#p' <<< "$db"); export PGPASSWORD; mask "$PGPASSWORD"
u=$(sed -E 's#^([^:]+://[^:]+):[^@]+@#\1@#' <<< "$db")
psql -X -q -v ON_ERROR_STOP=1 -d "$u" <<'EOF'
SELECT extname, extversion FROM pg_extension;
CREATE FUNCTION try_expr(e text) RETURNS text LANGUAGE plpgsql SET search_path = pg_catalog AS $$ DECLARE r text; BEGIN EXECUTE 'select (' || e || ')::text' INTO r; RETURN coalesce(left(r, 60), 'NULL'); EXCEPTION WHEN OTHERS THEN RETURN 'LỖI ' || SQLERRM; END $$;
CREATE FUNCTION probe() RETURNS jsonb LANGUAGE sql SET search_path = pg_catalog AS $$ SELECT jsonb_object_agg(e, public.try_expr(e)) FROM unnest(ARRAY[
 'current_user','session_user','auth.user_id()','auth.uid()','auth.jwt()','auth.session()',
 'length(current_setting(''request.jwt.claims'',true))','current_setting(''request.jwt.claims'',true)::json->>''sub''','current_setting(''request.jwt.claim.sub'',true)',
 'length(current_setting(''request.jwt'',true))','length(current_setting(''pg_session_jwt.jwt'',true))','length(current_setting(''pg_session_jwt.jwk'',true))','length(current_setting(''request.headers'',true))','current_setting(''role'',true)']) e $$;
CREATE FUNCTION probe_def() RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog AS $$ SELECT public.probe() $$;
EOF
send PATCH "/branches/$br/data-api/neondb" '{}' >/dev/null
curl -sSf -H "apikey: $anon" -H 'Content-Type: application/json' -d '{}' "https://$ref.supabase.co/auth/v1/signup" > "$tmp/s"
user=$(jq -r .user.id "$tmp/s"); jwt=$(jq -r .access_token "$tmp/s"); mask "$jwt"; mask "$user"
req() { curl -sS --max-time 30 -w ' [%{http_code}]\n' -H "Authorization: Bearer $jwt" -H 'Content-Type: application/json' -H 'Prefer: return=minimal' -d "$2" "$api$1"; }
for _ in $(seq 8); do req /rpc/probe '{}' > "$tmp/p"; grep -q '\[200\]' "$tmp/p" && break; sleep 3; done
echo "== quyền người gọi"; cat "$tmp/p"; echo "== quyền chủ database"; req /rpc/probe_def '{}'
echo "== gửi góp ý, bản hiện tại"; req /feedback '{"content":"debug"}'
echo "== gửi góp ý, đọc request.jwt.claims"
psql -X -q -v ON_ERROR_STOP=1 -d "$u" <<'EOF'
CREATE OR REPLACE FUNCTION current_user_id() RETURNS text LANGUAGE sql STABLE SECURITY INVOKER SET search_path = pg_catalog, pg_temp AS $$ SELECT nullif(current_setting('request.jwt.claims', true), '')::json ->> 'sub' $$;
EOF
req /feedback '{"content":"debug"}'
echo "khớp mã khách: $(psql -X -At -v u="$user" -d "$u" <<< "select count(*) from feedback where user_id = :'u'")"
