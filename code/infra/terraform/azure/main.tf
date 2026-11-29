# resource "azurerm_resource_group" "this" {
#   name     = "${var.name}-rg"
#   location = var.location
# }

# resource "azurerm_virtual_network" "this" {
#   name                = "${var.name}-vnet"
#   address_space       = ["10.0.0.0/16"]
#   location            = azurerm_resource_group.this.location
#   resource_group_name = azurerm_resource_group.this.name
# }

# resource "azurerm_subnet" "this" {
#   name                 = "${var.name}-subnet"
#   resource_group_name  = azurerm_resource_group.this.name
#   virtual_network_name = azurerm_virtual_network.this.name
#   address_prefixes     = ["10.0.1.0/24"]
# }

# resource "azurerm_public_ip" "this" {
#   name                = "${var.name}-ip"
#   location            = azurerm_resource_group.this.location
#   resource_group_name = azurerm_resource_group.this.name
#   allocation_method   = "Static"
#   sku                 = "Standard"
# }

# resource "azurerm_network_security_group" "this" {
#   name                = "${var.name}-nsg"
#   location            = azurerm_resource_group.this.location
#   resource_group_name = azurerm_resource_group.this.name

#   security_rule {
#     name                       = "SSH"
#     priority                   = 100
#     direction                  = "Inbound"
#     access                     = "Allow"
#     protocol                   = "Tcp"
#     source_port_range          = "*"
#     destination_port_range     = "22"
#     source_address_prefix      = var.ssh_allowed_cidr
#     destination_address_prefix = "*"
#   }

#   security_rule {
#     name                       = "HTTP-HTTPS"
#     priority                   = 110
#     direction                  = "Inbound"
#     access                     = "Allow"
#     protocol                   = "Tcp"
#     source_port_range          = "*"
#     destination_port_ranges    = ["80", "443"]
#     source_address_prefix      = "*"
#     destination_address_prefix = "*"
#   }
# }

# resource "azurerm_network_interface" "this" {
#   name                = "${var.name}-nic"
#   location            = azurerm_resource_group.this.location
#   resource_group_name = azurerm_resource_group.this.name

#   ip_configuration {
#     name                          = "internal"
#     subnet_id                     = azurerm_subnet.this.id
#     private_ip_address_allocation = "Dynamic"
#     public_ip_address_id          = azurerm_public_ip.this.id
#   }
# }

# resource "azurerm_network_interface_security_group_association" "this" {
#   network_interface_id      = azurerm_network_interface.this.id
#   network_security_group_id = azurerm_network_security_group.this.id
# }

# resource "azurerm_linux_virtual_machine" "this" {
#   name                  = "${var.name}-vm"
#   location              = azurerm_resource_group.this.location
#   resource_group_name   = azurerm_resource_group.this.name
#   size                  = var.vm_size
#   admin_username        = var.admin_username
#   network_interface_ids = [azurerm_network_interface.this.id]

#   admin_ssh_key {
#     username   = var.admin_username
#     public_key = file(pathexpand(var.ssh_public_key_path))
#   }

#   # Free tier gồm 2 ổ Premium SSD P6 (64GB)
#   os_disk {
#     caching              = "ReadWrite"
#     storage_account_type = "Premium_LRS"
#     disk_size_gb         = 64
#   }

#   source_image_reference {
#     publisher = "Canonical"
#     offer     = "ubuntu-24_04-lts"
#     sku       = "server"
#     version   = "latest"
#   }
# }
