---
aliases:
  - "/knowledge/04-tools-systems/windows/ida-pro/"
---
# IDA-Pro

- 平台：Windows（D:\tool）
- 使用领域：Reverse / Pwn
- 主要用途：交互式反汇编与反编译工具，适合逆向和 Pwn 静态分析。
- 工具位置：`D:\tool\CTF\Pwn\bgspa-ida92-win\ida-pro_92_x64win.exe；D:\tool\CTF\Pwn\IDA_Pro_7.7.7z；D:\tool\CTF\Pwn\IDAProfessional9.2.zip`
- 当前状态：已在 D:\tool 中确认位置
- 来源线索：`D:\tool`

## 比赛中怎么用

IDA-Pro 的核心价值是：交互式反汇编与反编译工具，适合逆向和 Pwn 静态分析。 比赛时先确认输入文件、目标地址、凭据和权限，再逐步增加参数。

## 参数说明

完整命令行参数以本节下方“完整参数帮助输出”为准；参数名保留工具原始写法，中文说明用于快速判断比赛场景。GUI 工具如果没有命令行帮助，会在这里标注入口和使用方式。

## 补充说明

- GUI 工具，命令行参数不是比赛主要入口；打开二进制后关注函数、字符串、交叉引用、反编译视图。

## 完整参数帮助输出

此工具未发现可直接抓取的命令行帮助。请按“工具位置”打开 GUI/资料目录，或在安装可执行文件后执行 `工具名 --help` / `工具名 -h` 查看参数。
