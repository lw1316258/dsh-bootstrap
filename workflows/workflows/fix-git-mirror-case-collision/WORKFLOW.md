# 修复 Windows 上 git 镜像的大小写冲突

## 适用场景

在大小写不敏感的卷（NTFS 默认）上克隆了包含"仅大小写不同"路径的仓库（典型：Linux 内核的
`xt_MARK.h` / `xt_mark.h`），导致 `git status` 永远显示一批 `M` 文件，无法干净检出或同步。

## 症状

```
$ git status --porcelain
 M include/uapi/linux/netfilter/xt_connmark.h
 M include/uapi/linux/netfilter/xt_dscp.h
 ...
```

- 这些文件"被修改"其实没有内容差异，只是同一物理文件被两个路径争用
- `git checkout -- .` / `git reset --hard` 都无法消除
- 同步脚本报"工作区不干净"拒绝更新

## 判断是否真的是大小写冲突

```powershell
$repo = '<仓库路径>'
git -C $repo status --porcelain                       # 看是否是成对出现
git -C $repo rev-parse "HEAD:path/A.h"                # 两个大小写版本对象不同
git -C $repo rev-parse "HEAD:path/a.h"
fsutil file queryCaseSensitiveInfo "$repo\<冲突目录>"  # 应为 disabled
```

## 步骤

1. **备份当前差异**（防止误删别人的改动）

   ```powershell
   git -C $repo diff > 备份路径\local-changes.patch
   ```

2. **逐个冲突目录：清空 → 启用大小写敏感 → 内容移回**
   （`fsutil` 要求目录为空才能设置，所以必须先把内容移出去）

   ```powershell
   $dirs = @('<冲突目录1>', '<冲突目录2>')
   foreach ($d in $dirs) {
       $tmp = "$d.__cs_tmp"
       New-Item -ItemType Directory -Path $tmp -Force | Out-Null
       Get-ChildItem -LiteralPath $d -Force | Move-Item -Destination $tmp -Force
       fsutil file setCaseSensitiveInfo $d enable      # 需要管理员
       Get-ChildItem -LiteralPath $tmp -Force | Move-Item -Destination $d -Force
       Remove-Item -LiteralPath $tmp -Recurse -Force
   }
   ```

3. **关闭 git 的大小写忽略**

   ```powershell
   git -C $repo config core.ignorecase false
   ```

4. **重建工作区（必须用 ignorecase=false）**

   ```powershell
   git -C $repo -c core.ignorecase=false checkout -f HEAD -- .
   ```

5. **校验**

   ```powershell
   git -C $repo status --porcelain      # 必须为空
   ```

## 注意事项

- 只对**确有冲突的目录**启用大小写敏感，不要对整个卷开启
- 启用后该目录里新建的文件名区分大小写，个别 Windows 工具可能不习惯，可用同样命令 `disable` 撤回
- 若同步依赖网络，Windows 上可能还需 `git config --global http.sslBackend openssl`（schannel 报 `SEC_E_NO_CREDENTIALS` 时）

## 验证证据

- 修复后 `git status --porcelain` 输出为空（13 → 0）
- 同步脚本 `Sync-LocalReference.ps1 -StatusOnly` 返回 `"status": "ready"`、`dirtyCount: 0`
- 同目录下两套文件共存，`Test-Path` 对大小写两个名字均返回 True
