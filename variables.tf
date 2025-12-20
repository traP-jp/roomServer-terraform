# 必須: Proxmox VEの認証情報
variable "proxmox_endpoint" {
  description = "Proxmox VE API endpoint. e.g. https://192.168.10.10:8006"
  type        = string
}
variable "proxmox_api_token" {
  description = "Proxmox VE API token"
  type        = string
}
variable "proxmox_ssh_username" {
  description = "Proxmox VE SSH username"
  type        = string
}
variable "proxmox_ssh_password" {
  description = "Proxmox VE SSH password"
  type        = string
}
variable "proxmox_node_address" {
  description = "pve node address"
  type        = string
}
