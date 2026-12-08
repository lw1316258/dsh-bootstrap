# 共享工作流库

给本机多个智能体（DSH / Codex / Claude Code / WorkBuddy）共用的一套"验证过才准用"的工作流。

## 规则

1. 只收录**实际跑通并有验证证据**的流程
2. 步骤文件改动后校验和失效，必须重新验证再 `wf save`
3. 任何智能体调用前必须 `wf verify <id>`，未通过禁止使用

## 命令

```
wf list                 列出全部工作流
wf show <id>            查看元数据
wf verify <id>          校验（返回 PASS / FAIL）
wf use <id>             校验通过后输出步骤并记录调用
wf save <目录>          保存已验证的工作流（自动计算 sha256、更新索引、提交 git）
wf status               库状态
```

## 目录结构

```
shared-workflows/
  bin/wf.js              命令行实现
  workflows/<id>/
    WORKFLOW.md          步骤（人读）
    workflow.json        元数据（机读，含 sha256 与验证证据）
  INDEX.json             索引
  .usage.log             调用记录
```

## 新增工作流的流程

1. 在任意目录写好 `WORKFLOW.md` 和 `workflow.json`
2. `workflow.json` 至少包含：id、version、title、status（verified）、summary、steps_file、
   sha256（留空，save 时自动填）、verified_by、verified_at（UTC）、verification.commands/results
3. `wf save <目录>`

## 与环境变量的关系

- `WF_LIB`：覆盖库路径（测试用），默认 `C:\Users\ttkll\WorkBuddy\shared-workflows`
- `WF_CALLER`：调用方标识，写入 `.usage.log`