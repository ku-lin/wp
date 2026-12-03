---
aliases:
  - "/knowledge/00-handbook/tool/john/"
---
# John the Ripper

John the Ripper（简称 John 或 JtR）是一款用于离线密码哈希审计和恢复的工具。它读取已经获得的哈希，使用字典、规则、掩码或增量模式生成候选密码并进行比对。

> 仅在自己拥有、获得明确授权或用于 CTF/靶场的文件上使用。John 不会绕过登录页面，也不应该用于对在线服务进行高频尝试。

## 1. 安装与确认

建议使用 Openwall 官方版本或社区增强的 Jumbo 版本。Jumbo 包含更多哈希格式、GPU/OpenCL 支持和文件转换器。

~~~bash
john --version
john --list=build-info
john --list=formats
which john          # Linux/macOS
where.exe john      # Windows
~~~

Windows 压缩包通常需要在 John 的 run 目录中执行 john.exe：

~~~powershell
Set-Location 'C:\tools\john\run'
.\john.exe --version
~~~

## 2. 基本概念

### 哈希文件

John 的输入不是明文密码，而是包含哈希值的文本文件，例如：

~~~text
alice:$6$rounds=5000$...:1000:1000:Alice:/home/alice:/bin/bash
~~~

自动识别失败时，使用 --format=格式名。不同格式的哈希最好分成不同文件分别处理。

### pot 文件

破解成功的结果会保存到 john.pot。下次运行时，John 会跳过 pot 中已经存在的结果。不要直接编辑 pot 文件，查看结果使用 --show。不同项目可以隔离 pot：

~~~bash
john --pot=./project-a.pot --wordlist=rockyou.txt hashes.txt
john --pot=./project-a.pot --show hashes.txt
~~~

pot 文件可能包含敏感明文，应限制权限并按组织的数据保留策略清理。

### 会话与恢复文件

长时间运行时使用 --session=名称。状态通常保存在 .rec 文件中，用 --status 查看，用 --restore 继续。

## 3. 常用破解模式

### 自动模式

~~~bash
john hashes.txt
~~~

默认会依次尝试单字段、字典/规则和增量模式，适合快速开始。

### 字典

~~~bash
john --wordlist=rockyou.txt hashes.txt
~~~

字典可以使用绝对路径。rockyou.txt 若为压缩文件，先解压，不要直接把压缩包当字典。

### 字典加规则

规则会对每个字典词做大小写变化、追加数字、替换字符等变换：

~~~bash
john --wordlist=rockyou.txt --rules hashes.txt
john --wordlist=rockyou.txt --rules=Wordlist hashes.txt
~~~

规则可能使候选数量呈指数增长，建议先用小字典或样本验证。

### 单字段模式

适合 Unix passwd/shadow 数据，会利用用户名、全名和目录等字段：

~~~bash
john --single hashes.txt
~~~

### 增量模式

~~~bash
john --incremental hashes.txt
john --incremental=digits hashes.txt
~~~

digits 适合已知密码只包含数字的测试。字符集和长度较大时，增量模式可能运行很久。

### 掩码模式（Jumbo）

已知密码结构时，掩码通常更有效：

~~~bash
# 固定为 pass，后面接两位数字
john --mask='pass?d?d' hashes.txt

# 首字母大写，后两位小写
john --mask='?u?l?l' hashes.txt

# 只测试 8 位可打印字符
john --mask='?a' --min-length=8 --max-length=8 hashes.txt
~~~

常用占位符：

| 占位符 | 含义 |
| --- | --- |
| ?l | 小写 ASCII 字母 |
| ?u | 大写 ASCII 字母 |
| ?d | 数字 |
| ?s | 可打印特殊字符 |
| ?a | 可打印 ASCII 字符 |
| ?w | 混合掩码中来自上游模式的原词 |

PowerShell 中建议把掩码放在单引号中。字面量问号、短横线或方括号要按 John 的掩码语法转义。

## 4. 查看结果、状态和恢复

~~~bash
# 显示已破解密码
john --show hashes.txt

# 只显示未破解条目（Jumbo）
john --show=left hashes.txt

# 指定格式查看
john --format=nt --show hashes.txt
~~~

使用会话名运行和恢复：

~~~bash
john --session=lab01 --wordlist=rockyou.txt --rules hashes.txt
john --status=lab01
john --restore=lab01
~~~

按 q 或 Ctrl+C 可以安全停止并保存状态。恢复时不要重复加新的模式参数。

## 5. 识别哈希格式和测速

~~~bash
john --list=formats
john --test
john --test --format=nt
~~~

常见格式名可能包括 raw-md5、raw-sha1、raw-sha256、nt、bcrypt、sha512crypt，但应以本机 list=formats 输出为准：

~~~bash
john --format=raw-md5 hashes-md5.txt
john --format=nt hashes-ntlm.txt
~~~

c/s 或 p/s 只是当前硬件和格式下的参考速度，不能直接推算所有任务的完成时间。

## 6. 从文件提取哈希

John 通常先用 Jumbo 自带转换器把受密码保护的文件转换为输入格式。转换结果用于离线审计，不等于直接解密原文件。

### ZIP、RAR、7z

~~~bash
zip2john secret.zip > zip.hash
rar2john secret.rar > rar.hash
7z2john.pl secret.7z > 7z.hash
john --wordlist=rockyou.txt zip.hash
john --wordlist=rockyou.txt rar.hash
john --wordlist=rockyou.txt 7z.hash
~~~

Windows 中若转换器是脚本：

~~~powershell
python .\7z2john.pl 'C:\lab\secret.7z' > 7z.hash
~~~

如果输出为空或出现版本错误，确认转换器来自同一套 John Jumbo，并检查文件确实设置了密码。

### Office

~~~bash
python office2john.py protected.docx > office.hash
john --wordlist=rockyou.txt office.hash
~~~

通常适用于脚本支持的 docx、xlsx、pptx 等 Office Open XML 文件。

### PDF

~~~bash
perl pdf2john.pl protected.pdf > pdf.hash
john --wordlist=rockyou.txt pdf.hash
~~~

### SSH 私钥

~~~bash
python ssh2john.py id_rsa > ssh.hash
john --wordlist=rockyou.txt ssh.hash
~~~

恢复结果是私钥保护口令，不是服务器账号密码；只处理自己拥有或明确授权的私钥。

## 7. Unix passwd/shadow

如果已合法取得同一系统的 passwd 和 shadow 文件，可以先合并字段：

~~~bash
unshadow /etc/passwd /etc/shadow > mypasswd
john mypasswd
~~~

运行 John 不需要 root，但读取和复制 shadow 文件必须遵守系统权限和授权范围。不要把生产环境密码数据库上传到第三方网站。

## 8. 性能与并行

先用 john --test 了解硬件，再选择模式。GPU/OpenCL 支持取决于格式、驱动和构建方式，不是所有格式都能使用 GPU。

Linux/macOS 可以尝试多进程：

~~~bash
john --fork=4 --session=cpu4 --wordlist=rockyou.txt hashes.txt
~~~

多台机器可用 --node=编号/总数 分割任务。各节点应使用一致的输入、格式、规则和版本，并分别设置会话名；缺乏实时协调时，已破解哈希可能被重复处理。

建议顺序：确认格式 → 针对性字典 → 规则 → 已知结构的掩码 → 最后再考虑大范围增量。

## 9. 常见问题

### No password hashes loaded

常见原因：

- 转换器输出为空，或输入类型不受支持；
- 哈希文件有 BOM、错误换行，或被 PowerShell 改写；
- 自动识别失败，需要 --format；
- 当前构建没有该格式。

排查：

~~~bash
john --list=formats
john --format=格式名 hashes.txt
~~~

### 一直没有结果

检查字典是否包含目标语言、用户名、年份和站点相关词，确认规则是否启用，再根据密码策略缩小长度或字符集。无边界地增加字典和规则通常只会让任务更久。

### show 显示为空

查看时必须使用与破解时相同的输入文件、format 和 pot：

~~~bash
john --pot=project.pot --format=nt --show hashes.txt
~~~

### 中文或非 ASCII 密码

Jumbo 提供 encoding、input-encoding、target-encoding 等选项，具体以 doc/ENCODINGS 和本机版本为准。Windows 下尽量使用 UTF-8 文件，避免旧版 PowerShell 把字典转换成 ANSI 或 UTF-16。

### PowerShell 管道乱码

生成哈希文件时显式指定编码：

~~~powershell
.\zip2john.exe 'C:\lab\secret.zip' | Out-File -Encoding utf8 zip.hash
~~~

如果工具不接受 BOM，使用支持 UTF-8 无 BOM 的编辑器另存，或用转换器直接重定向到文件。

## 10. 安全与合规

- 只处理有明确授权的离线数据；不要对在线登录接口循环尝试密码。
- 哈希、字典、pot 和恢复文件都属于敏感数据，使用最小权限保存和传输。
- CTF 之外的审计应记录授权范围、时间、目标、命令和数据销毁时间。
- 报告弱密码时不要直接暴露真实明文，使用脱敏账号或受控凭据交付。
- 破解速度受算法、盐值数量、硬件、规则数量和密码策略影响，ETA 只能作为估算。

## 11. 快速速查表

| 目的 | 命令 |
| --- | --- |
| 自动开始 | john hashes.txt |
| 字典 | john --wordlist=rockyou.txt hashes.txt |
| 字典加规则 | john --wordlist=rockyou.txt --rules hashes.txt |
| 单字段 | john --single hashes.txt |
| 增量 | john --incremental hashes.txt |
| 掩码 | john --mask='pass?d?d' hashes.txt |
| 指定格式 | john --format=nt hashes.txt |
| 显示结果 | john --show hashes.txt |
| 查看状态 | john --status=lab01 |
| 恢复会话 | john --restore=lab01 |
| 指定 pot | john --pot=project.pot ... |
| 列出格式 | john --list=formats |
| 基准测试 | john --test |

## 12. 官方资料

- [John the Ripper 官网](https://www.openwall.com/john/)
- [官方使用示例（EXAMPLES）](https://www.openwall.com/john/doc/EXAMPLES.shtml)
- [官方命令行选项（OPTIONS）](https://www.openwall.com/john/doc/OPTIONS.shtml)
- [Openwall John Jumbo 源码与文档](https://github.com/openwall/john)
