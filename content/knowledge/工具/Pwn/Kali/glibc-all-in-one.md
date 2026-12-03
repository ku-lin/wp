---
aliases:
  - "/knowledge/04-tools-systems/kali/glibc-all-in-one/"
---
# glibc-all-in-one

- 平台：Kali Linux（SSH: 192.168.70.145）
- 使用领域：Pwn
- 主要用途：glibc/libc 收集与切换辅助项目，用于匹配远端 libc、下载调试符号。
- 工具位置：`未确认到可执行入口`
- 当前状态：未在 Kali PATH/常见目录中找到；文档保留用途和替代建议
- 来源线索：`比赛环境手册/tool/glibc-all-in-one.md`

## 比赛中怎么用

glibc-all-in-one 的核心价值是：glibc/libc 收集与切换辅助项目，用于匹配远端 libc、下载调试符号。 比赛时先确认输入文件、目标地址、凭据和权限，再逐步增加参数。

## 参数说明

完整命令行参数以本节下方“完整参数帮助输出”为准；参数名保留工具原始写法，中文说明用于快速判断比赛场景。GUI 工具如果没有命令行帮助，会在这里标注入口和使用方式。

## 补充说明

- 未在 `/home/kali`、`/opt`、`/usr/local` 常见位置找到 glibc-all-in-one 目录。

## 完整参数帮助输出

此工具未发现可直接抓取的命令行帮助。请按“工具位置”打开 GUI/资料目录，或在安装可执行文件后执行 `工具名 --help` / `工具名 -h` 查看参数。
