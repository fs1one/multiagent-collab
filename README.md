# 项目协作框架（GPT + WorkBuddy + DSH）

一句话：**给我一个项目目标，GPT 出方案、WorkBuddy 出文档、我落地实现并验收。**

## 一条命令启动

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
& D:\lenovo\Documents\collab\orchestrate.ps1 `
    -Name "项目名" `
    -Goal "一句话说清要做什么" `
    -Dir  "项目所在目录"
```

跑完会生成 `collab/runs/<项目名>-<时间戳>/`：

```
brief.md            分工单（谁做什么、验收口径）
gpt-plan.md         GPT 的技术方案（任务拆解/关键设计/风险/验收标准）
gpt-transcript.md   GPT worker 的对话记录
workbuddy-doc.md    WorkBuddy 的对外文档（功能说明/使用引导/更新公告）
workbuddy-reply.txt WorkBuddy 的回复原文
report.md           汇总索引 + 给 DSH 的落地清单
```

## 三方怎么分工

| 角色 | 擅长 | 拿到什么 | 交出什么 |
|---|---|---|---|
| **GPT** | 长链推理、方案取舍、代码审计、风险枚举 | 目标 + 目录 + 输出路径 | 结论先行的方案、3–7 步拆解、≥5 条风险、可执行验收标准 |
| **WorkBuddy** | 中文表达、用户视角、交付文档 | 目标 + 已实现功能清单 + 产物路径 | 功能说明 / 使用引导 / 更新公告 |
| **DSH（我）** | 本机执行、写代码、跑验证、裁决 | GPT 的步骤清单 | 代码改动 + 测试输出 + 采纳/不采纳理由 |

## 通道实现

- **GPT**：Orca 原生 worker。`orca agent installed` 认到 `codex`（靠 `%APPDATA%\npm\codex.cmd` 垫片）→ `orchestration worker-start --agent codex`。
- **WorkBuddy**：桌面 app 走 Node inspector。WMI 启动 `WorkBuddy.exe --inspect=9229` → `webContents.insertText` 输入、`sendInputEvent(Enter)` 发送、`executeJavaScript` 读回复；结束 `inspector.close()` 收回调试端口。
- **DSH**：就是当前会话，负责编排和兜底。

## 参数

| 参数 | 说明 |
|---|---|
| `-Name` | 项目名，用作 run 目录前缀 |
| `-Goal` | 目标，会原样写进两边的提示词 |
| `-Dir` | 项目目录（默认 `D:\lenovo\Documents`） |
| `-SkipGPT` / `-SkipWB` | 跳过某条通道（比如纯文案任务） |
| `-GptTimeoutSec` | GPT 等待上限（默认 900s） |
| `-WbTimeoutSec` | WorkBuddy 等待上限（默认 300s） |

## 失败怎么办

| 现象 | 处理 |
|---|---|
| GPT worker 失败 | 看 `gpt-transcript.md`；`gpt.ps1 -Phase start` 重派一次 |
| WorkBuddy 不回复 | 重跑 `wb.ps1`；它会自动重启带 `--inspect=9229` 的实例 |
| WorkBuddy 没写文件 | 检查它是否开了「允许完全访问」；或改为让它把内容贴在回复里，由 `workbuddy-reply.txt` 兜底 |
| 两边都不可用 | 我在报告里标「单人模式」，继续把活干完 |

## 实跑样例

`runs/snake-v3-20261202-112520/`：目标「给贪吃蛇加关卡系统、进度存档和音效开关」。
- GPT 产出 10.7 KB 方案（关卡公式、存档 schema、8 条风险、可执行断言）；
- WorkBuddy 产出对外文档，并主动标注了「计划项尚未落盘，落地后补写」；
- DSH 落地 [贪吃蛇小游戏-v3.html](../../贪吃蛇小游戏-v3.html)，`collab/tests/test-v3.js` 23 项断言全过；
- 实现完成后回头让 WorkBuddy 按真实行为重写文档，闭环。

## 什么时候别用这套
- 15 分钟能做完的小事：我直接做。
- 需要登录态/隐私数据的：不外发。
- 纯粹是我擅长的执行活（装依赖、改配置）：不派 GPT。
