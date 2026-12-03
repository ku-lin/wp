---
aliases:
  - "/knowledge/04-tools-systems/kali/%E6%8C%89%E4%BD%BF%E7%94%A8%E9%A2%86%E5%9F%9F%E6%95%B4%E7%90%86/05-%E9%80%86%E5%90%91%E4%B8%8E%E7%A7%BB%E5%8A%A8%E5%AE%89%E5%85%A8/xxd/"
---
# xxd

- 原始文档：[xxd.md](<../Kali/xxd.md>)
- 原文使用领域：Misc / Reverse
- 核心用途：十六进制查看/转换工具，可生成 hexdump 或从 hexdump 还原二进制。
- 位置/入口：`未确认到可执行入口`
- 当前状态：未在 Kali PATH/常见目录中找到；文档保留用途和替代建议

## 速查总结
xxd 的核心价值是：十六进制查看/转换工具，可生成 hexdump 或从 hexdump 还原二进制。 比赛时先确认输入文件、目标地址、凭据和权限，再逐步增加参数。

## 常用示例
```bash
xxd sample.bin | less
```
```bash
xxd -r dump.hex restored.bin
```

## 备注
需要完整参数、更多截图或更长的实战流程时，直接回看上面的原始文档。
