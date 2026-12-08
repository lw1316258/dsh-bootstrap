# 安卓设备桥接（device-bridge）

通过 ADB 控制安卓手机，配合 scrcpy 做实时投屏与完整键鼠输入。

## 工具

| 工具 | 作用 |
|---|---|
| `device_list` | 列出 ADB 可见设备（serial / 状态 / 型号） |
| `device_screenshot` | 截屏到 PNG，返回路径 |
| `device_tap` | 按设备像素点击 |
| `device_swipe` | 滑动（可指定时长） |
| `device_text` | 输入 ASCII 文本 |
| `device_key` | 发送按键，如 `KEYCODE_BACK` |
| `device_shell` | 在设备上执行 shell 命令 |
| `device_mirror` | 启动 scrcpy 投屏窗口（支持中文输入） |

## 前置条件

1. 手机开启开发者选项：设置 → 关于手机 → 连点"版本号"7 次
2. 打开"USB 调试"，数据线连接电脑
3. 手机弹窗点"允许 USB 调试"
4. `device_list` 里状态为 `device` 才算就绪（`unauthorized` 表示还没允许）

## 路径

```
adb    C:\Users\ttkll\.dsh\devices\platform-tools\adb.exe
scrcpy C:\Users\ttkll\.dsh\devices\scrcpy\scrcpy.exe
```

## 重要限制

- **`device_text` 只能输 ASCII**：Android 的 `input text` 不支持非 ASCII，中文请用 `device_mirror` 的 scrcpy 窗口直接打
- 坐标是**设备像素**，不是投屏窗口像素；不同分辨率要按 `wm size` 换算
- 华为 HarmonyOS 5/6/7（NEXT 系）**没有 adb**，这个插件对它无效；荣耀/其他安卓手机正常
- 需要手机已解锁并保持屏幕常亮（`scrcpy --stay-awake` 已加）
- 部分华为/荣耀机型需要额外打开"USB 调试（安全设置）"

## 典型流程

```text
device_list                     → 确认设备就绪
device_screenshot               → 看当前画面（配合图片读取）
device_tap x=540 y=1200         → 点按
device_mirror                   → 需要连续操作或中文输入时开投屏
```

## 验证证据

- `adb version` → 1.0.41 / 37.0.3
- `scrcpy --version` → 5.0.1
- 插件安装 `application=applied`
- `device_list` 在无设备时返回 `count: 0`（预期）
