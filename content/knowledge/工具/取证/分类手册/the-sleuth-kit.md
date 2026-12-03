---
aliases:
  - "/knowledge/04-tools-systems/kali/%E6%8C%89%E4%BD%BF%E7%94%A8%E9%A2%86%E5%9F%9F%E6%95%B4%E7%90%86/06-%E5%8F%96%E8%AF%81%E4%B8%8E%E6%B5%81%E9%87%8F%E5%88%86%E6%9E%90/the-sleuth-kit/"
---
# The Sleuth Kit

- 原始文档：[sleuthkit.md](<../Kali/sleuthkit.md>)
- 原文使用领域：Forensics / 磁盘镜像
- 核心用途：文件系统取证命令套件，fls/icat/mmls/istat/tsk_recover 等。
- 位置/入口：`/usr/bin/fls`
- 当前状态：已在 Kali SSH 环境中确认

## 速查总结
sleuthkit 的核心价值是：文件系统取证命令套件，fls/icat/mmls/istat/tsk_recover 等。 比赛时先确认输入文件、目标地址、凭据和权限，再逐步增加参数。

## 常用示例
```bash
mmls disk.dd
```
```bash
fls -r -o 2048 disk.dd
```

## 备注
需要完整参数、更多截图或更长的实战流程时，直接回看上面的原始文档。
