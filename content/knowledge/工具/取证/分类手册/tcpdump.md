---
aliases:
  - "/knowledge/04-tools-systems/kali/%E6%8C%89%E4%BD%BF%E7%94%A8%E9%A2%86%E5%9F%9F%E6%95%B4%E7%90%86/06-%E5%8F%96%E8%AF%81%E4%B8%8E%E6%B5%81%E9%87%8F%E5%88%86%E6%9E%90/tcpdump/"
---
# tcpdump

- 原始文档：[tcpdump.md](<../Kali/tcpdump.md>)
- 原文使用领域：流量分析 / Forensics
- 核心用途：命令行抓包工具，适合服务器端快速抓取 pcap。
- 位置/入口：`/usr/bin/tcpdump`
- 当前状态：已在 Kali SSH 环境中确认

## 速查总结
tcpdump 的核心价值是：命令行抓包工具，适合服务器端快速抓取 pcap。 比赛时先确认输入文件、目标地址、凭据和权限，再逐步增加参数。

## 常用示例
```bash
sudo tcpdump -i eth0 -w out.pcap
```
```bash
sudo tcpdump -nn -r out.pcap host 10.0.0.5
```

## 备注
需要完整参数、更多截图或更长的实战流程时，直接回看上面的原始文档。
