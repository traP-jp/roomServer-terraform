resource "proxmox_virtual_environment_file" "isucon14_cloud_init" {
  content_type = "snippets"
  datastore_id = "local"
  node_name    = "pve"

  source_raw {
    data = <<-EOF
    #cloud-config
    
    timezone: Asia/Tokyo

    # SSHパスワード認証を有効化
    ssh_pwauth: true
    
    packages:
      - ansible
      - curl
      - git
      - make
      - snapd
      - sudo
      - qemu-guest-agent
    
    runcmd:
      - |
        set -ex
    
        export HOME="/root"
        GITDIR="/tmp/isucon14"
    
        # OrbStack環境では1回目は失敗するので最大2回実施する
        snap install go --classic || snap install go --classic
        snap install node --classic || snap install node --classic
        . /etc/profile.d/apps-bin-path.sh
        npm install -g pnpm
    
        rm -rf $${GITDIR}
        git clone --depth=1 https://github.com/isucon/isucon14.git $${GITDIR}
    
        # xbuildが動作しないため、手動でGoをインストール
        mkdir -p /home/isucon/local/golang
        curl -sL https://go.dev/dl/go1.23.2.linux-amd64.tar.gz | tar -C /home/isucon/local/golang -xzf -
        cp -a /home/isucon/local/golang/go/* /home/isucon/local/golang/
        rm -rf /home/isucon/local/golang/go

        # 必要ファイル作成
        curl -s https://raw.githubusercontent.com/isucon/isucon14/refs/heads/main/provisioning/ansible/roles/xbuild/files/.local.env -o /home/isucon/.local.env
        sudo -u isucon chmod 644 /home/isucon/.local.env
        curl -s https://raw.githubusercontent.com/isucon/isucon14/refs/heads/main/provisioning/ansible/roles/xbuild/files/.x -o /home/isucon/.x
        sudo -u isucon chmod 755 /home/isucon/.x
        sudo -u isucon bash -c "grep -qxF 'source \$HOME/.local.env' /home/isucon/.profile || echo 'source \$HOME/.local.env' >> /home/isucon/.profile"

        # amd64以外でも動作するように
        # sed -i -e "/go-install/s/$/ `uname -s | tr 'A-Z' 'a-z'` `dpkg --print-architecture`/" $${GITDIR}/provisioning/ansible/roles/xbuild/tasks/main.yml
        sed -i -e "s/_linux_amd64//" $${GITDIR}/provisioning/ansible/roles/bench/tasks/main.yaml
        sed -i -e "/isuadmin-user/d" -e "/envcheck/d" $${GITDIR}/provisioning/ansible/application.yml
        mkdir -p /etc/ssh/sshd_config.d
        (
          cd $${GITDIR}/frontend
          make
          cp -r ./build/client ../webapp/public/
        )
        (
          cd $${GITDIR}/bench
          go build -buildvcs=false -ldflags "-s -w" -o ../provisioning/ansible/roles/bench/files/bench
        )
        (
          cd $${GITDIR}
          tar zcf provisioning/ansible/roles/webapp/files/webapp.tar.gz webapp
        )
    
        npm uninstall -g pnpm
        snap remove node
        snap remove go
    
        (
          cd $${GITDIR}/provisioning/ansible
          ansible-playbook -i inventory/localhost application-base.yml
          ansible-playbook -i inventory/localhost application.yml
          ansible-playbook -i inventory/localhost benchmark.yml
        )
        rm -rf $${GITDIR}
        apt-get purge -y ansible
        apt-get autoremove -y
    
        echo ok
    EOF

    file_name = "isucon14.cfg"
  }
}

resource "proxmox_virtual_environment_vm" "isucon14_vm_template" {
  name     = "isucon14-vm-template"
  tags     = ["isucon14"]
  started  = false
  template = true

  node_name = "pve"
  vm_id     = 9114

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
    vendor_data_file_id = proxmox_virtual_environment_file.isucon14_cloud_init.id
  }

  # その他設定
  keyboard_layout = "ja"
}
