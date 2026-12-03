---
aliases:
  - "/knowledge/04-tools-systems/kali/%E6%8C%89%E4%BD%BF%E7%94%A8%E9%A2%86%E5%9F%9F%E6%95%B4%E7%90%86/02-%E5%86%85%E7%BD%91%E4%B8%8Ead/smbclient/"
---
# smbclient

- 原始文档：[smbclient.md](<../Kali/smbclient.md>)
- 原文使用领域：AD / 内网 / SMB
- 核心用途：SMB/CIFS 命令行客户端，用于列共享、传文件、验证凭据。
- 位置/入口：`未确认到可执行入口`
- 当前状态：未在 Kali PATH/常见目录中找到；文档保留用途和替代建议

## 速查总结
smbclient 的核心价值是：SMB/CIFS 命令行客户端，用于列共享、传文件、验证凭据。 比赛时先确认输入文件、目标地址、凭据和权限，再逐步增加参数。

## 常用示例
```bash
smbclient -L //10.0.0.5 -U user
```
```bash
smbclient //10.0.0.5/share -U user
```

## 备注
需要完整参数、更多截图或更长的实战流程时，直接回看上面的原始文档。
