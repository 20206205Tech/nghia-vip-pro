# # Lấy bằng: az account show --query id -o tsv
# variable "AZURE_SUBSCRIPTION_ID" {
#   type        = string
#   description = "ID subscription Azure for Students"
# }

# variable "name" {
#   type        = string
#   description = "Tiền tố đặt tên tài nguyên"
#   default     = "nghia-vps"
# }

# # Azure for Students giới hạn region; nếu lỗi RequestDisallowedByAzure thì đổi sang region khác
# variable "location" {
#   type        = string
#   description = "Region Azure"
#   default     = "southeastasia"
# }

# # B1s: miễn phí 750 giờ/tháng trong 12 tháng với Azure for Students
# variable "vm_size" {
#   type        = string
#   description = "Cỡ máy ảo"
#   default     = "Standard_B1s"
# }

# variable "admin_username" {
#   type        = string
#   description = "User SSH"
#   default     = "azureuser"
# }

# variable "ssh_public_key_path" {
#   type        = string
#   description = "Đường dẫn public key SSH"
#   default     = "~/.ssh/ooo.pub"
# }

# variable "ssh_allowed_cidr" {
#   type        = string
#   description = "IP được phép SSH (nên đặt IP của bạn, vd 1.2.3.4/32)"
#   default     = "*"
# }
