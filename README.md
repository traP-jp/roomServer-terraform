# roomServer-terraform

## メモ

### cloud-init スニペットのインポート方法

```hcl
import {
  id = "pve/local:snippets/isucon14.cfg"
  to = proxmox_virtual_environment_file.isucon14_cloud_init
}
```
