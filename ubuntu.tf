resource "proxmox_virtual_environment_file" "ubuntu_cloud_init" {
  content_type = "snippets"
  datastore_id = "local"
  node_name    = "pve"

  source_raw {
    data = <<-EOF
    #cloud-config
    
    timezone: Asia/Tokyo

    # SSHパスワード認証を有効化
    ssh_pwauth: true

    # qemu-guest-agent インストールと有効化    
    packages:
      - qemu-guest-agent
    runcmd:
      - systemctl enable --now qemu-guest-agent

    EOF

    file_name = "ubuntu.cfg"
  }
}

resource "proxmox_virtual_environment_vm" "ubuntu_vm_template" {
  name     = "ubuntu-vm-template"
  tags     = ["ubuntu"]
  started  = false
  template = true

  node_name = "pve"
  vm_id     = 9000

  agent {
    enabled = true
  }

  # リソース
  cpu {
    cores = 2
  }
  memory {
    dedicated = "4096"
  }
  disk {
    datastore_id = "local-lvm"
    size         = 20
    import_from  = proxmox_virtual_environment_download_file.ubuntu_noble_cloud_image.id
    interface    = "scsi0"
  }
  network_device {
    bridge = "vmbr0"
  }


  # 初期化時設定
  initialization {
    user_account {
      username = "ubuntu"
      password = "passw0rd"
    }

    ip_config {
      ipv4 {
        address = "dhcp"
      }
      ipv6 {
        address = "dhcp"
      }
    }

    dns {
      servers = ["8.8.8.8", "8.8.4.4"]
    }

    # cloud-init
    vendor_data_file_id = proxmox_virtual_environment_file.ubuntu_cloud_init.id
  }

  # その他設定
  keyboard_layout = "ja"
}
