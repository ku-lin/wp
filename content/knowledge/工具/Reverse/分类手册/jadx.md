---
aliases:
  - "/knowledge/04-tools-systems/kali/%E6%8C%89%E4%BD%BF%E7%94%A8%E9%A2%86%E5%9F%9F%E6%95%B4%E7%90%86/05-%E9%80%86%E5%90%91%E4%B8%8E%E7%A7%BB%E5%8A%A8%E5%AE%89%E5%85%A8/jadx/"
---
# jadx

- 原始文档：[jadx.md](<../Kali/jadx.md>)
- 原文使用领域：Mobile / Reverse
- 核心用途：Dex/APK 到 Java 伪源码的反编译工具，适合 Android 静态分析。
- 位置/入口：`/usr/bin/jadx`
- 当前状态：已在 Kali SSH 环境中确认

## 速查总结
jadx 的核心价值是：Dex/APK 到 Java 伪源码的反编译工具，适合 Android 静态分析。 比赛时先确认输入文件、目标地址、凭据和权限，再逐步增加参数。

## 常用示例
```bash
jadx -d out app.apk
```
```bash
jadx-gui app.apk
```

## 备注
需要完整参数、更多截图或更长的实战流程时，直接回看上面的原始文档。
