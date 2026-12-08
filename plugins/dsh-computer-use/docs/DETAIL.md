# 电脑操作（computer-use）

让 DSH 直接操作 Windows 桌面：截屏、移动/点击鼠标、拖拽、滚轮、输入文本、发送按键、枚举并聚焦窗口。

## 工具

| 工具 | 作用 |
|---|---|
| `computer_screenshot` | 截主屏或指定矩形到 PNG，返回路径与尺寸 |
| `computer_screen_size` | 主屏分辨率 |
| `computer_mouse_move` | 移动指针到绝对坐标 |
| `computer_click` | 点击（可指定按键与双击） |
| `computer_drag` | 按住左键从一点拖到另一点 |
| `computer_scroll` | 滚轮滚动（正数向上） |
| `computer_type` | 向当前焦点窗口输入文本（SendKeys 语法） |
| `computer_key` | 发送组合键，如 `^s`、`{ENTER}` |
| `computer_windows` | 列出可见顶层窗口（标题/句柄/进程） |
| `computer_focus` | 按标题子串把窗口切到前台 |

## 使用流程

1. `computer_screenshot` 拿到 PNG 路径，用图片读取工具看一眼当前屏幕
2. 根据画面计算坐标，`computer_mouse_move` + `computer_click`
3. 需要输入时先 `computer_focus` 聚焦目标窗口，再 `computer_type` / `computer_key`
4. 每步操作后再截屏确认结果

## 重要限制

- 这是**真实输入**：会移动用户的鼠标、按下真实按键。坐标算错就会点到别的地方。
- 只能用于 Windows；依赖 `powershell.exe` 与 .NET 的 `System.Windows.Forms` / `System.Drawing`。
- `computer_type` 使用 SendKeys 语法，`+ ^ % ~ ( ) { }` 需要转义成 `{+} {^} {%} {~} {(} {)} {{} {}}`。
- 无法操作以管理员权限运行且前台被 UIPI 拦截的窗口。
- 截屏只覆盖主屏，不做多屏拼接。
- 操作期间不要抢占鼠标键盘，否则会干扰结果。

## 安全建议

- 执行前先截屏确认目标位置，不要凭记忆点坐标
- 涉及删除、发送、支付等不可逆操作，先向用户确认
- 完成后可再截屏留证
