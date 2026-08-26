---
description: 智能 Git 提交（Conventional Commits + 中文）
---

请帮我执行 Git 提交操作：

1. 查看提交规范（优先项目级，回退到全局 ~/.config/opencode/AGENTS.md）

2. 先运行以下命令查看当前变更状态：
!`git status`

3. 查看具体变更内容：
!`git diff --stat`

4. 分析变更内容，按照 Conventional Commits 规范（https://www.conventionalcommits.org/en/v1.0.0/）编写中文提交消息：
   - 类型：feat/fix/docs/style/refactor/perf/test/chore/ci/build
   - 范围：可选，描述变更影响的模块
   - 主题：简洁描述变更
   - 正文：可选，详细说明

5. 执行 `git add -A && git commit -m "提交消息"`

请确保提交消息使用中文，格式如：
```
类型(范围): 主题描述

- 变更点1
- 变更点2
```