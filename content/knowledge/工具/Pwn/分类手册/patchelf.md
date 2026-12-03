---
aliases:
  - "/knowledge/04-tools-systems/kali/%E6%8C%89%E4%BD%BF%E7%94%A8%E9%A2%86%E5%9F%9F%E6%95%B4%E7%90%86/04-pwn%E4%B8%8E%E4%BA%8C%E8%BF%9B%E5%88%B6%E5%88%A9%E7%94%A8/patchelf/"
---
# patchelf

- 原始文档：[patchelf.md](<../Kali/patchelf.md>)
- 原文使用领域：Pwn
- 核心用途：修改 ELF interpreter、RPATH/RUNPATH、依赖库等，常用于指定题目 libc。
- 位置/入口：`/usr/bin/patchelf`
- 当前状态：已在 Kali SSH 环境中确认

## 速查总结
patchelf 的核心价值是：修改 ELF interpreter、RPATH/RUNPATH、依赖库等，常用于指定题目 libc。 比赛时先确认输入文件、目标地址、凭据和权限，再逐步增加参数。

## 常用示例
```bash
patchelf --print-interpreter ./chall
```
```bash
patchelf --set-interpreter ./ld-linux-x86-64.so.2 ./chall
```

## 备注
需要完整参数、更多截图或更长的实战流程时，直接回看上面的原始文档。
