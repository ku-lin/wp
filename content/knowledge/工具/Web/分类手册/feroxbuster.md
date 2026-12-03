---
aliases:
  - "/knowledge/04-tools-systems/kali/%E6%8C%89%E4%BD%BF%E7%94%A8%E9%A2%86%E5%9F%9F%E6%95%B4%E7%90%86/01-web%E6%B8%97%E9%80%8F%E4%B8%8E%E6%8E%A5%E5%8F%A3%E6%B5%8B%E8%AF%95/feroxbuster/"
---
# feroxbuster

- 原始文档：[feroxbuster.md](<../Kali/feroxbuster.md>)
- 原文使用领域：CTF Web
- 核心用途：高速递归目录扫描器，适合目录爆破、状态码过滤、扩展名探测。
- 位置/入口：`/usr/bin/feroxbuster`
- 当前状态：已在 Kali SSH 环境中确认

## 速查总结
feroxbuster 的核心价值是：高速递归目录扫描器，适合目录爆破、状态码过滤、扩展名探测。 比赛时先确认输入文件、目标地址、凭据和权限，再逐步增加参数。

## 常用示例
```bash
feroxbuster -u http://target/ -w wordlist.txt
```
```bash
feroxbuster -u http://target/ -x php,txt,zip -k
```

## 备注
需要完整参数、更多截图或更长的实战流程时，直接回看上面的原始文档。
