---
aliases:
  - "/knowledge/04-tools-systems/kali/%E6%8C%89%E4%BD%BF%E7%94%A8%E9%A2%86%E5%9F%9F%E6%95%B4%E7%90%86/03-%E7%BD%91%E7%BB%9C%E6%89%AB%E6%8F%8F%E4%B8%8E%E9%9A%A7%E9%81%93vpn/nmap/"
---
# nmap

- 原始文档：[nmap.md](<../Kali/nmap.md>)
- 原文使用领域：网络扫描 / 信息收集
- 核心用途：端口扫描、服务识别、版本识别、NSE 脚本扫描。
- 位置/入口：`/usr/bin/nmap`
- 当前状态：已在 Kali SSH 环境中确认

## 速查总结
nmap 的核心价值是：端口扫描、服务识别、版本识别、NSE 脚本扫描。 比赛时先确认输入文件、目标地址、凭据和权限，再逐步增加参数。

## 常用示例
```bash
nmap -sV -sC -Pn 192.168.1.10
```
```bash
nmap -p- --min-rate 5000 192.168.1.10
```

## 备注
需要完整参数、更多截图或更长的实战流程时，直接回看上面的原始文档。
