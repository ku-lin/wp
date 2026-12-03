---
aliases:
  - "/knowledge/04-tools-systems/kali/%E6%8C%89%E4%BD%BF%E7%94%A8%E9%A2%86%E5%9F%9F%E6%95%B4%E7%90%86/05-%E9%80%86%E5%90%91%E4%B8%8E%E7%A7%BB%E5%8A%A8%E5%AE%89%E5%85%A8/apktool/"
---
# apktool

- 原始文档：[apktool.md](<../Kali/apktool.md>)
- 原文使用领域：Mobile / Reverse
- 核心用途：APK 资源与 smali 反编译、修改、重打包，常用于 Android 逆向和移动题。
- 位置/入口：`/usr/bin/apktool`
- 当前状态：已在 Kali SSH 环境中确认

## 速查总结
apktool 的核心价值是：APK 资源与 smali 反编译、修改、重打包，常用于 Android 逆向和移动题。 比赛时先确认输入文件、目标地址、凭据和权限，再逐步增加参数。

## 常用示例
```bash
apktool d app.apk -o app_src
```
```bash
apktool b app_src -o rebuilt.apk
```

## 备注
需要完整参数、更多截图或更长的实战流程时，直接回看上面的原始文档。
