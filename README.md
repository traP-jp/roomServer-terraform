# roomServer-terraform

## メモ

### cloud-init スニペットのインポート方法

```hcl
import {
  id = "pve/local:snippets/isucon14.cfg"
  to = proxmox_virtual_environment_file.isucon14_cloud_init
}
```

### matsuu/cloud-init-isuconとの差分

- `qemu-guest-agent`をインストール
- SSHパスワード認証を有効化
- xbuildを`traP-jp/xbuild`に置き換え

## 謝辞

ISUCONのcloud-configは[matsuu](https://github.com/matsuu)様の[matsuu/cloud-init-isucon](https://github.com/matsuu/cloud-init-isucon)を使用させて頂きました。
