---
aliases:
  - "/knowledge/04-tools-systems/kali/%E6%8C%89%E4%BD%BF%E7%94%A8%E9%A2%86%E5%9F%9F%E6%95%B4%E7%90%86/04-pwn%E4%B8%8E%E4%BA%8C%E8%BF%9B%E5%88%B6%E5%88%A9%E7%94%A8/gdb/"
---
# gdb

- 原始文档：[gdb.md](<../Kali/gdb.md>)
- 原文使用领域：Pwn / Reverse
- 核心用途：GNU 调试器，用于断点、单步、查看寄存器/内存、调试漏洞利用。
- 位置/入口：`/usr/bin/gdb`
- 当前状态：已在 Kali SSH 环境中确认

## 速查总结
gdb 的核心价值是：GNU 调试器，用于断点、单步、查看寄存器/内存、调试漏洞利用。 比赛时先确认输入文件、目标地址、凭据和权限，再逐步增加参数。

## 常用示例
```bash
gdb ./chall
```
```bash
gdb -q --args ./chall arg1 arg2
```

## 备注
需要完整参数、更多截图或更长的实战流程时，直接回看上面的原始文档。
