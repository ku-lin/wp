---
aliases:
  - "/knowledge/04-tools-systems/kali/%E6%8C%89%E4%BD%BF%E7%94%A8%E9%A2%86%E5%9F%9F%E6%95%B4%E7%90%86/07-%E5%AF%86%E7%A0%81%E5%AD%A6%E4%B8%8E%E5%8F%A3%E4%BB%A4%E6%94%BB%E5%87%BB/openssl/"
---
# OpenSSL

- 原始文档：[openssl.md](<../Kali/openssl.md>)
- 原文使用领域：Crypto / TLS / 编码
- 核心用途：加解密、证书、TLS 调试、哈希、base64、随机数等密码学工具箱。
- 位置/入口：`/usr/bin/openssl`
- 当前状态：已在 Kali SSH 环境中确认

## 速查总结
openssl 的核心价值是：加解密、证书、TLS 调试、哈希、base64、随机数等密码学工具箱。 比赛时先确认输入文件、目标地址、凭据和权限，再逐步增加参数。

## 常用示例
```bash
openssl x509 -in cert.pem -text -noout
```
```bash
openssl s_client -connect target:443 -servername target
```

## 备注
需要完整参数、更多截图或更长的实战流程时，直接回看上面的原始文档。
