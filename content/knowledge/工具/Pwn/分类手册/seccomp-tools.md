---
aliases:
  - "/knowledge/04-tools-systems/kali/%E6%8C%89%E4%BD%BF%E7%94%A8%E9%A2%86%E5%9F%9F%E6%95%B4%E7%90%86/04-pwn%E4%B8%8E%E4%BA%8C%E8%BF%9B%E5%88%B6%E5%88%A9%E7%94%A8/seccomp-tools/"
---
# seccomp-tools

- 原始文档：[seccomp-tools.md](<../Kali/seccomp-tools.md>)
- 原文使用领域：Pwn / 沙箱
- 核心用途：分析、反汇编、模拟 seccomp-bpf 规则，判断系统调用限制。
- 位置/入口：`/usr/local/bin/seccomp-tools`
- 当前状态：已在 Kali SSH 环境中确认

## 速查总结
seccomp-tools 的核心价值是：分析、反汇编、模拟 seccomp-bpf 规则，判断系统调用限制。 比赛时先确认输入文件、目标地址、凭据和权限，再逐步增加参数。

## 常用示例
```bash
seccomp-tools dump ./chall
```
```bash
seccomp-tools disasm filter.bpf
```

## 备注
需要完整参数、更多截图或更长的实战流程时，直接回看上面的原始文档。
