---
aliases:
  - "/knowledge/04-tools-systems/kali/%E6%8C%89%E4%BD%BF%E7%94%A8%E9%A2%86%E5%9F%9F%E6%95%B4%E7%90%86/06-%E5%8F%96%E8%AF%81%E4%B8%8E%E6%B5%81%E9%87%8F%E5%88%86%E6%9E%90/journalctl/"
---
# journalctl

- 原始文档：[journalctl.md](<../Kali/journalctl.md>)
- 原文使用领域：Linux 取证 / 应急响应
- 核心用途：systemd 日志查询工具，适合查服务启动、登录、异常报错时间线。
- 位置/入口：`/usr/bin/journalctl`
- 当前状态：已在 Kali SSH 环境中确认

## 速查总结
journalctl 的核心价值是：systemd 日志查询工具，适合查服务启动、登录、异常报错时间线。 比赛时先确认输入文件、目标地址、凭据和权限，再逐步增加参数。

## 常用示例
```bash
journalctl -u ssh --since "2026-04-01"
```
```bash
journalctl -xe
```

## 备注
需要完整参数、更多截图或更长的实战流程时，直接回看上面的原始文档。
