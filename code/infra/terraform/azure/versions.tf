# terraform {
#   cloud {
#     organization = "nghia-vip-pro"
#     workspaces {
#       name = "infra-azure" # Workspace riêng, chạy Local (Terraform Cloud chỉ lưu state)
#     }
#   }

#   required_providers {
#     azurerm = {
#       source  = "hashicorp/azurerm"
#       version = "~> 4.0"
#     }
#   }
# }

# # Xác thực: chạy `az login` trước (provider tự dùng Azure CLI)
# provider "azurerm" {
#   features {}
#   subscription_id = var.AZURE_SUBSCRIPTION_ID
# }
