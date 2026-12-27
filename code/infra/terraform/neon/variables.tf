# Biến bí mật: không đặt default, lưu trong Doppler cùng tên (NEON_API_KEY)
# scripts/infra/terraform/doppler-tf-env.sh chỉ lấy những biến khai báo ở đây
variable "NEON_API_KEY" {
  type        = string
  description = "API Key để xác thực với Neon"
  sensitive   = true
}

# Biến không quan trọng: điền luôn default
variable "NEON_ORGANIZATION_ID" {
  type        = string
  description = "ID của Organization trên Neon"
  default     = "org-still-feather-82034197"
}

variable "projects" {
  type        = list(string)
  description = "Danh sách tên các project Neon cần tạo"
  default = [
    "service-feedback-localhost",
    "service-feedback-dev",
    "service-feedback-stg",
    "service-feedback-prod",

    "service-user-setting-localhost",
    "service-user-setting-dev",
    "service-user-setting-stg",
    "service-user-setting-prod",

    "service-motorbike-localhost",
    "service-motorbike-dev",
    "service-motorbike-stg",
    "service-motorbike-prod",
  ]
}
