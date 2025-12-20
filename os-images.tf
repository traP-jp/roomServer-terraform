resource "proxmox_virtual_environment_download_file" "ubuntu_noble_cloud_image" {
  content_type       = "import"
  datastore_id       = "local"
  node_name          = "pve"
  url                = "https://cloud-images.ubuntu.com/noble/20251213/noble-server-cloudimg-amd64.img"
  file_name          = "ubuntu_server_noble_cloudimg_amd64.qcow2"
  checksum           = "2b5f90ffe8180def601c021c874e55d8303e8bcbfc66fee2b94414f43ac5eb1f"
  checksum_algorithm = "sha256"
}

resource "proxmox_virtual_environment_download_file" "ubuntu_desktop_noble_iso" {
  content_type       = "iso"
  datastore_id       = "local"
  node_name          = "pve"
  url                = "https://releases.ubuntu.com/24.04.3/ubuntu-24.04.3-desktop-amd64.iso"
  file_name          = "ubuntu_desktop_noble_amd64.iso"
  checksum           = "faabcf33ae53976d2b8207a001ff32f4e5daae013505ac7188c9ea63988f8328"
  checksum_algorithm = "sha256"
  upload_timeout     = "3600" # ダウンロードに時間がかかるため1時間にする
}
