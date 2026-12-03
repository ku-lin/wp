---
aliases:
  - "/knowledge/04-tools-systems/kali/%E6%8C%89%E4%BD%BF%E7%94%A8%E9%A2%86%E5%9F%9F%E6%95%B4%E7%90%86/05-%E9%80%86%E5%90%91%E4%B8%8E%E7%A7%BB%E5%8A%A8%E5%AE%89%E5%85%A8/radare2/"
---
# radare2

- 原始文档：[radare2.md](<../Kali/radare2.md>)
- 原文使用领域：Reverse / Pwn
- 核心用途：命令行逆向框架，可做反汇编、调试、patch、脚本分析。
- 位置/入口：`/usr/bin/radare2`
- 当前状态：已在 Kali SSH 环境中确认

## 速查总结
radare2 的核心价值是：命令行逆向框架，可做反汇编、调试、patch、脚本分析。 比赛时先确认输入文件、目标地址、凭据和权限，再逐步增加参数。

## 常用示例
```bash
r2 -A ./chall
```
```bash
r2 -d ./chall
```

## 备注
需要完整参数、更多截图或更长的实战流程时，直接回看上面的原始文档。
