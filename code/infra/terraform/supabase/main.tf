# =============================================================================
# Supabase: 4 môi trường, mỗi môi trường một bộ biến riêng trong Doppler
#   SUPABASE_ACCESS_TOKEN_<ENV>, SUPABASE_ORGANIZATION_ID_<ENV>, SUPABASE_DB_PASSWORD_<ENV>,
#   GOOGLE_CLIENT_ID_<ENV>, GOOGLE_CLIENT_SECRET_<ENV>, SMTP_USERNAME_<ENV>, SMTP_PASSWORD_<ENV>
#
# Phân bổ tài khoản (Free: mỗi tài khoản tối đa 2 project đang chạy):
#   Tài khoản B: dev, stg
#   Tài khoản A: prod, localhost
# Hai môi trường cùng tài khoản thì đặt token/org giống nhau trong Doppler.
# Tên project trùng GCP project: nghia-vip-<env> (riêng localhost dùng GCP project nghia-vip-test).
# =============================================================================

locals {
  default_callback = "https://20206205tech.github.io/auth-callback"
  local_callback   = "http://localhost:3000/auth/callback"
  motorbike_url    = "https://motorbike-ten.vercel.app/" # Trang ôn thi A1 (repo nghiavv58/motorbike), đăng nhập Google

  smtp_common = {
    host        = var.SMTP_HOST
    port        = var.SMTP_PORT
    admin_email = var.SMTP_ADMIN_EMAIL
    sender_name = var.SMTP_SENDER_NAME
  }
}

# ===== LOCALHOST (tài khoản A) =====
# Chức năng mới làm ở đây trước, rồi mới tới dev, stg, prod. CI cũng dùng (app chạy localhost trên runner)
module "localhost" {
  source    = "./modules/project"
  providers = { supabase = supabase.localhost }

  name              = "nghia-vip-localhost"
  organization_id   = var.SUPABASE_ORGANIZATION_ID_LOCALHOST
  database_password = var.SUPABASE_DB_PASSWORD_LOCALHOST

  site_url     = local.local_callback
  allowed_uris = [local.default_callback]

  google_client_id     = var.GOOGLE_CLIENT_ID_LOCALHOST
  google_client_secret = var.GOOGLE_CLIENT_SECRET_LOCALHOST

  anonymous_sign_ins = true

  smtp = merge(local.smtp_common, {
    username = var.SMTP_USERNAME_LOCALHOST
    password = var.SMTP_PASSWORD_LOCALHOST
  })
}

# ===== DEV (tài khoản B) =====
# Dùng localhost
module "dev" {
  source    = "./modules/project"
  providers = { supabase = supabase.dev }

  name              = "nghia-vip-dev"
  organization_id   = var.SUPABASE_ORGANIZATION_ID_DEV
  database_password = var.SUPABASE_DB_PASSWORD_DEV

  site_url     = local.local_callback
  allowed_uris = [local.default_callback, local.motorbike_url]

  google_client_id     = var.GOOGLE_CLIENT_ID_DEV
  google_client_secret = var.GOOGLE_CLIENT_SECRET_DEV

  anonymous_sign_ins = true

  smtp = merge(local.smtp_common, {
    username = var.SMTP_USERNAME_DEV
    password = var.SMTP_PASSWORD_DEV
  })
}

# ===== STG (tài khoản B) =====
# Chưa có domain nên tạm dùng localhost
module "stg" {
  source    = "./modules/project"
  providers = { supabase = supabase.stg }

  name              = "nghia-vip-stg"
  organization_id   = var.SUPABASE_ORGANIZATION_ID_STG
  database_password = var.SUPABASE_DB_PASSWORD_STG

  site_url     = local.local_callback
  allowed_uris = [local.default_callback]

  google_client_id     = var.GOOGLE_CLIENT_ID_STG
  google_client_secret = var.GOOGLE_CLIENT_SECRET_STG

  anonymous_sign_ins = true

  smtp = merge(local.smtp_common, {
    username = var.SMTP_USERNAME_STG
    password = var.SMTP_PASSWORD_STG
  })
}

# ===== PROD (tài khoản A) =====
# Khách chưa đăng nhập được gửi góp ý, không dùng captcha (chủ repo chọn).
# Bị spam thì đặt anonymous_sign_ins = false: chỉ user đã đăng nhập gửi được
module "prod" {
  source    = "./modules/project"
  providers = { supabase = supabase.prod }

  name              = "nghia-vip-prod"
  organization_id   = var.SUPABASE_ORGANIZATION_ID_PROD
  database_password = var.SUPABASE_DB_PASSWORD_PROD

  site_url     = "https://20206205.tech/auth/callback"
  allowed_uris = [local.default_callback]

  anonymous_sign_ins = true

  google_client_id     = var.GOOGLE_CLIENT_ID_PROD
  google_client_secret = var.GOOGLE_CLIENT_SECRET_PROD

  smtp = merge(local.smtp_common, {
    username = var.SMTP_USERNAME_PROD
    password = var.SMTP_PASSWORD_PROD
  })
}
