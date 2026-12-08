# 给 DSH 做一个 computer-use 插件（本地 bundle）

## 适用场景

需要让 DSH 直接操作 Windows 桌面（截屏、鼠标、键盘、窗口），而不依赖外部 MCP 服务。

## 步骤

1. **在 workspace 建包**（不要写进 `$DSH_HOME`）

   ```
   plugins/dsh-computer-use/
     package.json            # dsh.bundle.patch 指向 cordis.patch.yml
     cordis.patch.yml        # insert: id computer-use, name '@local/dsh-computer-use'
     index.js                # apply(ctx) 里 ctx.tools.register(...)
     lib/tool.js             # 本地版 defineTool（避免依赖 @deepseek-ai/dsh-tools）
     lib/win.ps1             # 实际动作，PowerShell + P/Invoke
     locale/en.json, zh.json # meta.title / description / detail
     docs/DETAIL.md, icon.svg, README.md
   ```

2. **关键坑：不要 import `@deepseek-ai/dsh-tools`**
   本地链接的 bundle 解析不到安装包里的依赖，会报 `ERR_MODULE_NOT_FOUND`。
   自己实现最小 `defineTool`：把参数规格转成 JSON Schema + 必填/类型校验即可。

3. **不要声明 `Config`**，除非能用上 schemastery；错误的 Config 导出会导致
   `Cannot read properties of undefined (reading 'validate')`。

4. **PowerShell 脚本必须 UTF-8 带 BOM**
   否则 PS 5.1 按 ANSI 读取中文注释，`param()` 块被解析坏，报
   `Unexpected token ')'` 和一堆 `assignment expression is not valid`。

5. **安装**

   ```powershell
   # 通过 plugin_manager 工具：action=install_bundle, target=<包绝对路径>
   # 装完若 activation failed，修好代码后 set_bundle enabled=true 重新激活
   ```

6. **验证**

   - `computer_screen_size` 返回 `{"width":1440,"height":900}`
   - `computer_screenshot` 写 PNG，再用图片读取工具确认画面内容
   - `computer_windows` 返回可见窗口标题列表

## 设计要点

- 工具返回 JSON 字符串（路径/尺寸/结果），图片走"先落盘再读"的路线，不依赖图片内容块
- 坐标一律绝对屏幕像素；`click` 省略 x/y 时原地点击
- 参数校验放在本地 `defineTool` 里，非法参数在执行前就报错

## 验证证据

- `computer_screenshot` 截出 1440×900 PNG（46 KB），画面为当前 DSH 窗口
- `computer_windows` 列出 5 个可见窗口（含 DSH、浏览器、抖音）
- 直接调用 `win.ps1 -Action screen_size` 返回 1440×900，与工具一致

## 注意

- 这是真实输入操作，会动用户鼠标键盘；坐标错就会点错地方
- 只覆盖主屏，不拼接多屏；UIPI 保护的提权窗口点不到
- `computer_type` 用 SendKeys 语法，特殊字符要转义
