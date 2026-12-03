---
aliases:
  - "/knowledge/04-tools-systems/kali/%E6%8C%89%E4%BD%BF%E7%94%A8%E9%A2%86%E5%9F%9F%E6%95%B4%E7%90%86/04-pwn%E4%B8%8E%E4%BA%8C%E8%BF%9B%E5%88%B6%E5%88%A9%E7%94%A8/glibc-all-in-one/"
---
# glibc-all-in-one

- 原始文档：[glibc-all-in-one.md](<../Kali/glibc-all-in-one.md>)
- 原文使用领域：Pwn
- 核心用途：glibc/libc 收集与切换辅助项目，用于匹配远端 libc、下载调试符号。
- 位置/入口：`未确认到可执行入口`
- 当前状态：未在 Kali PATH/常见目录中找到；文档保留用途和替代建议

## 速查总结
glibc-all-in-one 的核心价值是：glibc/libc 收集与切换辅助项目，用于匹配远端 libc、下载调试符号。 比赛时先确认输入文件、目标地址、凭据和权限，再逐步增加参数。

## 备注
需要完整参数、更多截图或更长的实战流程时，直接回看上面的原始文档。
