output "public_ip" {
  value = azurerm_public_ip.ip.ip_address
}

output "app_url" {
  value = "http://${azurerm_public_ip.ip.ip_address}:${var.public_port}"
}

output "admin_password" {
  value     = random_password.vm.result
  sensitive = true
}
