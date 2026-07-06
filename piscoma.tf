# ISUCOMA(イスコマ)練習環境を traP の Proxmox 基盤(roomServer-terraform)にデプロイ
# するための VM テンプレート定義。
#
# 配置方法: このファイルを traP-jp/roomServer-terraform 直下に isucoma.tf として置く
# (isucon14.tf と同じ「1問題 = 1 tfファイル」の流儀)。provider.tf / variables.tf /
# os-images.tf は roomServer-terraform 側の既存ファイルをそのまま使う。
# ubuntu_noble_cloud_image は os-images.tf が定義済みの
# proxmox_virtual_environment_download_file リソースを再利用する(本ファイルでは
# 再定義しない)。
#
# 参加者に配布するリポジトリ: https://github.com/kaitoyama/piscoma (公開)
#   - provisioning/ に docker-compose 一式(isucoma.service が起動する対象)
#   - Releases に bench-linux-amd64 / portal-linux-amd64 を添付(ベンチVM が取得する)
#
# 詳しい適用手順・利用手順は同ディレクトリの README.md を参照。

# =============================================================================
# app サーバー用テンプレート
# =============================================================================

resource "proxmox_virtual_environment_file" "isucoma_app_cloud_init" {
  content_type = "snippets"
  datastore_id = "local"
  node_name    = "pve"

  source_raw {
    data = <<-EOF
    #cloud-config

    timezone: Asia/Tokyo

    # SSHパスワード認証を有効化 (isucon14.cfg / ubuntu.cfg と同じ流儀)
    ssh_pwauth: true

    packages:
      - qemu-guest-agent
      - ca-certificates
      - curl
      - git

    runcmd:
      - |
        set -ex

        systemctl enable --now qemu-guest-agent

        # isucon ユーザーの作成 (piscoma の配布物・docker-compose は /home/isucon 前提)。
        # noble の useradd はホームを 750 で作るため、そのままだと ubuntu ユーザーから
        # /home/isucon/piscoma を読めず参加者がコードを編集できない。755 に開き、
        # isucon ユーザー自身でも SSH ログインできるようパスワードを設定する
        # (閉域網・性善説運用。ssh_pwauth は上で有効化済み)。
        id -u isucon >/dev/null 2>&1 || useradd -m -s /bin/bash isucon
        usermod -aG sudo isucon
        echo 'isucon:isucon' | chpasswd
        chmod 755 /home/isucon

        # Docker CE + compose plugin のインストール (Docker公式手順に準拠)
        install -m 0755 -d /etc/apt/keyrings
        curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
        chmod a+r /etc/apt/keyrings/docker.asc
        CODENAME=$(. /etc/os-release && echo "$VERSION_CODENAME")
        ARCH=$(dpkg --print-architecture)
        echo "deb [arch=$ARCH signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $CODENAME stable" > /etc/apt/sources.list.d/docker.list
        apt-get update
        apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
        usermod -aG docker isucon

        # 参加者配布リポジトリ(公開)の取得とビルド。テンプレート自体は一度も
        # 起動しない(started=false)ため、この runcmd は clone した各VMの
        # 「初回ブート時」に実行される。つまり各VMはブート時点の最新 piscoma を
        # 取得し、初回ブートには Docker インストール + compose build の数分を要する。
        sudo -u isucon git clone https://github.com/kaitoyama/piscoma /home/isucon/piscoma
        # build はローカルビルドのイメージのみを作る。mysql/nginx などの pull 系
        # イメージもここで取得しておき、compose up 時のネットワーク依存を減らす。
        (cd /home/isucon/piscoma/provisioning && docker compose build && docker compose pull mysql nginx)

        # 2回目以降のブートで docker compose up -d するユニットを配置
        cat <<'UNIT' > /etc/systemd/system/isucoma.service
        [Unit]
        Description=ISUCOMA webapp (docker compose up -d at boot)
        After=docker.service network-online.target
        Requires=docker.service
        Wants=network-online.target

        [Service]
        Type=oneshot
        RemainAfterExit=yes
        WorkingDirectory=/home/isucon/piscoma/provisioning
        ExecStart=/usr/bin/docker compose up -d
        ExecStop=/usr/bin/docker compose down
        TimeoutStartSec=0

        [Install]
        WantedBy=multi-user.target
        UNIT

        # enable だけだと multi-user ターゲット通過後のため次回ブートまで起動しない。
        # --now で初回ブート中(この時点)に compose up まで済ませる。
        systemctl daemon-reload
        systemctl enable --now isucoma.service

        echo ok
    EOF

    file_name = "isucoma-app.cfg"
  }
}

resource "proxmox_virtual_environment_vm" "isucoma_app_template" {
  name     = "isucoma-app-template"
  tags     = ["isucoma"]
  started  = false
  template = true

  node_name = "pve"
  # TODO: roomServer-terraform 側で空いている VM ID を確認して採番すること(暫定値)。
  # 9114(isucon14) と衝突しない 92xx 帯を仮に使用している。
  vm_id = 9201

  agent {
    enabled = true
  }

  # リソース: 4コア / 8192MB / 40GB
  # ベンチは prepare -> load -> validation の閉ループで負荷を生成するため、
  # app 側のCPUコア数がそのままチューニング前後のスコア差(伸びしろ)になりやすい。
  # isucon14(2コア)より手厚い4コアを本問題の基準スペックとする。
  #
  # type = "host" は必須: プロバイダ既定の qemu64 は x86-64-v2 命令を持たず、
  # mysql:8.0(8.0.34以降)が起動時に
  # "Fatal glibc error: CPU does not support x86-64-v2" で即死する(exit 127)。
  # ホストCPUをそのまま見せることで性能・スコアの一貫性も確保する。
  cpu {
    cores = 4
    type  = "host"
  }
  memory {
    dedicated = 8192
  }
  disk {
    datastore_id = "local-lvm"
    size         = 40
    import_from  = proxmox_virtual_environment_download_file.ubuntu_noble_cloud_image.id
    interface    = "scsi0"
  }
  network_device {
    bridge = "vmbr0"
  }


  # 初期化時設定 (isucon14_vm_template と同じ流儀)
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
    vendor_data_file_id = proxmox_virtual_environment_file.isucoma_app_cloud_init.id
  }

  # その他設定
  keyboard_layout = "ja"
}

# =============================================================================
# ベンチ(+ポータル)用テンプレート
# =============================================================================

resource "proxmox_virtual_environment_file" "isucoma_bench_cloud_init" {
  content_type = "snippets"
  datastore_id = "local"
  node_name    = "pve"

  source_raw {
    data = <<-EOF
    #cloud-config

    timezone: Asia/Tokyo
    ssh_pwauth: true

    packages:
      - qemu-guest-agent
      - curl

    runcmd:
      - |
        set -ex

        systemctl enable --now qemu-guest-agent

        id -u isucon >/dev/null 2>&1 || useradd -m -s /bin/bash isucon

        # piscoma の Releases(公開)からベンチ本体とポータルの最新バイナリを取得。
        # app 側と同様、この runcmd は clone した VM の初回ブート時に実行されるため、
        # 取得されるのはその時点の latest リリースになる。
        curl -fsSL -o /home/isucon/bench https://github.com/kaitoyama/piscoma/releases/latest/download/bench-linux-amd64
        curl -fsSL -o /home/isucon/portal https://github.com/kaitoyama/piscoma/releases/latest/download/portal-linux-amd64
        chmod +x /home/isucon/bench /home/isucon/portal
        mkdir -p /home/isucon/portal-data
        chown -R isucon:isucon /home/isucon

        # ポータル(リーダーボード兼ジョブキュー)を常駐させるユニット。
        # POST /api/jobs {"team","target"} を受けてベンチを直列実行し、
        # GET / でリーダーボードを表示する(tools/portal の契約)。
        cat <<'UNIT' > /etc/systemd/system/isucoma-portal.service
        [Unit]
        Description=ISUCOMA portal (leaderboard / bench job queue)
        After=network-online.target
        Wants=network-online.target

        [Service]
        User=isucon
        WorkingDirectory=/home/isucon
        ExecStart=/home/isucon/portal -listen :8888 -bench-path /home/isucon/bench -data-dir /home/isucon/portal-data -duration 180s
        Restart=always
        RestartSec=1

        [Install]
        WantedBy=multi-user.target
        UNIT

        # --now で初回ブート中にポータルを起動する(enable のみだと次回ブートまで待ちになる)
        systemctl daemon-reload
        systemctl enable --now isucoma-portal.service

        echo ok
    EOF

    file_name = "isucoma-bench.cfg"
  }
}

resource "proxmox_virtual_environment_vm" "isucoma_bench_template" {
  name     = "isucoma-bench-template"
  tags     = ["isucoma"]
  started  = false
  template = true

  node_name = "pve"
  # TODO: roomServer-terraform 側で空いている VM ID を確認して採番すること(暫定値)。
  vm_id = 9202

  agent {
    enabled = true
  }

  # リソース: 4コア / 8192MB / 20GB
  # ベンチ本体とポータル(リーダーボード兼ジョブキュー)を同居させる。ベンチは
  # CPUバウンドな負荷生成を行うため、このVMのCPUコア数が「何チームを同時に
  # さばけるか」「1ジョブに要する時間」を左右し、実質的にスコア計測全体の
  # スループット上限を規定する。app と揃えて4コアとする。
  # type = "host" は app テンプレートと同じ理由(qemu64 では負荷生成性能が
  # 大きく落ち、スコアの一貫性が崩れる)で必須。
  cpu {
    cores = 4
    type  = "host"
  }
  memory {
    dedicated = 8192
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


  # 初期化時設定 (isucon14_vm_template と同じ流儀)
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
    vendor_data_file_id = proxmox_virtual_environment_file.isucoma_bench_cloud_init.id
  }

  # その他設定
  keyboard_layout = "ja"
}
