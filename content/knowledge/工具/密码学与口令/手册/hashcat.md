---
aliases:
  - "/knowledge/00-handbook/tool/hashcat/"
---
# hashcat

本文档按 Kali 上 **hashcat v7.1.2** 的实际输出整理，所有模式号、示例格式、前缀对照都从 `hashcat --example-hashes` 导出后核对过，文中每条命令的返回结果也都在本机实测过。

**最有用的一条**：拿到一个不认识哈希，别猜，先跑 `hashcat --identify`。看到 `$6$` 就是 sha512crypt，模式 1800；看到 `$2y$` 就是 bcrypt，模式 3200。完整前缀表在下面。

## 工具定位

hashcat 是 GPU 加速的密码哈希离线破解工具。它不管找漏洞，只管一件事：已经拿到哈希了，把明文撞出来。

CTF 里的位置很清楚——SQL 注入拖出来的 `password` 字段是 MD5、压缩包要密码、`/etc/shadow` 拿到了、流量里有 NetNTLMv2、钱包文件要解密，这些环节最后都要落到 hashcat 上。

它是离线工具，不碰目标机器，所以不存在"打挂服务"的风险，唯一的约束是自己机器的算力和时间。

## 基本语法

```bash
hashcat -m <哈希模式> -a <攻击模式> <哈希文件> [字典/掩码/规则]
```

三个部分缺一不可：告诉它哈希是什么算法（`-m`），怎么去猜（`-a`），猜什么（字典或掩码）。

## 攻击模式（-a）

| 模式  | 名称                | 用法                       |
| --- | ----------------- | ------------------------ |
| 0   | Straight 字典       | 直接跑字典，最常用                |
| 1   | Combination 组合    | 两个字典交叉拼接                 |
| 3   | Brute-force 暴力/掩码 | 按字符集穷举                   |
| 6   | Hybrid 字典+掩码      | 字典词后面接掩码（`hunter` + `2`） |
| 7   | Hybrid 掩码+字典      | 掩码在前面（`123` + `hunter`）  |
| 9   | Association       | 关联攻击，少用                  |

实战里 95% 的情况是 `-a 0` 配字典配规则，剩下用 `-a 3` 打短口令。

## 第一步：先认出它是什么哈希

这一步比后面的破解技巧重要得多。模式选错，跑再久也是 0%。

### 方法一：hashcat 自带识别（最准）

```bash
hashcat --identify hash.txt
```

实测输出：

```
The following hash-mode match the structure of your input hash:

      # | Name                                    | Category
  ======+=========================================+======================
   1800 | sha512crypt $6$, SHA512 (Unix)          | Operating System
```

它会列出**所有**结构上匹配的模式。带 `$` 前缀的哈希通常只有一个结果，直接照抄模式号即可。

### 方法二：hashid

```bash
hashid -m '$6$12345678$vgzsI.33iqSz9Kvl/oO03IgwjTg.H7RcuOVm6mn50ZFXcKwrwgetBltay/M35UjLdI5XDPwdUiFZwvEdUaNYM0'
```

```
[+] SHA-512 Crypt [Hashcat Mode: 1800]
```

`-m` 参数让它顺带给出 hashcat 模式号，很省事。Kali 上另有一个 `hash-identifier`，交互式的，适合手工看着用。

注意 hashid 会误判，比如把 phpBB 的 `$H$` 认成 Juniper Netscreen。**带前缀的哈希以 `hashcat --identify` 为准**。

### 方法三：查 hashcat 自带的格式库

```bash
# 看某个模式的确切格式和示例哈希
hashcat -H -m 1800

# 看全部 581 个模式（很长）
hashcat --example-hashes

# 只看模式号 + 名称的清单
hashcat -hh
```

`-H`、`--hash-info`、`--example-hashes` 是同一个东西。它会给出 `Example.Hash`，拿你的目标跟示例格式对比一下就知道对不对。

### 方法四：按前缀查表

不用连机器，看下面几张表。

## 前缀速查表

### crypt(3) 家族：`$id$...`

Linux `/etc/shadow`、`openssl passwd`、各种 Web 框架都在用这套格式，`$id$` 里的 id 就是算法编号。**CTF 里最高频的一类**。

| 前缀 | 是什么 | hashcat 模式 |
| --- | --- | --- |
| `$1$` | md5crypt / MD5(Unix) | **500** |
| `$2$`、`$2a$`、`$2b$`、`$2x$`、`$2y$` | bcrypt / Blowfish(Unix) | **3200** |
| `$5$` | sha256crypt / SHA256(Unix) | **7400** |
| `$6$` | sha512crypt / SHA512(Unix) | **1800** |
| `$apr1$` | Apache htpasswd 的 MD5 | **1600** |
| `$P$` | phpass / WordPress、phpBB 通用 | **400** |
| `$H$` | phpBB3（也是 phpass） | **400** |
| `$S$` | Drupal 7 | **7900** |
| `$B$` | MediaWiki B 型 | **3711** |
| `$A$`、`$mysql$A$` | MySQL 的 sha256crypt 变体 | **7401** |
| `$argon2id$`、`$argon2i$` | Argon2 | **34000**（或 70000 桥接版） |
| `$sha1$` | Juniper / NetBSD sha1crypt | **15100** |
| `$sm3$` | 国密 SM3 crypt | **35100** |
| `$y$` | yescrypt（新版 Debian/Ubuntu 默认） | **hashcat 不支持** |
| `$7$` | scrypt crypt | **hashcat 不支持** |

`$6$` 的完整样子长这样，`$6$` 后面第一段是 salt，第二段是哈希：

```
$6$12345678$vgzsI.33iqSz9Kvl/oO03IgwjTg.H7RcuOVm6mn50ZFXcKwrwgetBltay/M35UjLdI5XDPwdUiFZwvEdUaNYM0
   └─salt─┘ └───────────────────哈希───────────────────┘
```

破解：

```bash
hashcat -m 1800 shadow.txt rockyou.txt
```

**bcrypt 的坑**：`--identify` 会给你 6 个结果（3200、25600、25800、28400、30600、33800）。普通 bcrypt 选 **3200**；那几个 `bcrypt(md5(...))` 之类的变体是别的产品的特殊封装，格式前缀相同但算法不同，只有在确认目标用了那套封装时才选。`$2a$`/`$2b$`/`$2y$` 都属于 3200。

**`$y$` 要特别注意**：Kali 新版默认用 yescrypt 存 shadow 密码，而 hashcat 至今没有 yescrypt 模式。看到 `$y$` 别浪费时间，换 john（jumbo 版）或者直接看目标环境是不是能绕。

### 应用 / 框架 / CMS

这类格式通常一眼能认，前缀就是产品名。

| 前缀 / 形态 | 是什么 | hashcat 模式 |
| --- | --- | --- |
| `$P$` / `$H$` | WordPress、phpBB3（phpass） | **400** |
| `$S$` | Drupal 7 | **7900** |
| `$B$` | MediaWiki | **3711** |
| `$shiro1$` | Apache Shiro 1 (SHA-512) | **12150** |
| `$ansible$` | Ansible Vault | **16900** |
| `$bitwarden$` | Bitwarden | **23400** |
| `$keepass$*2` / `*4` | KeePass KDBX v2/v3 / v4 | **13400** / **34300** |
| `$1password` 相关 | 1Password 各版本 | 6600 / 8200 / 31800 |
| LastPass（`hash:次数:邮箱:` 形态） | LastPass | **6800** |
| `pbkdf2_sha256$...` | Django (PBKDF2-SHA256) | **10000** |
| `sha1$...` | Django (SHA-1) | **124** |
| `md5$盐$哈希` | Python Werkzeug | **30000** |
| `sha256$盐$哈希` | Python Werkzeug SHA256 | **30120** |
| `SCRYPT:...` | scrypt 原始参数形态 | **8900** |
| 32hex`:盐` | vBulletin < 3.8.5 | **2611** |
| 32hex`:长盐` | vBulletin >= 3.8.5 | **2711** |
| 32hex`:盐` | MyBB 1.2+ / IPB2+ | **2811** |
| 40hex`:盐` | SMF > v1.1 | **121** |
| 32hex`:两位数字` | osCommerce / xt:Commerce | **21** |
| 32hex`:盐` | PrestaShop | **11000** |
| 32hex`:盐` | Joomla < 2.5.18 | **11** |
| `aaa.bbb.ccc`（三段 Base64url） | JWT | **16500** |

### Windows / 域环境

| 形态 | 是什么 | hashcat 模式 |
| --- | --- | --- |
| `32hex` | NTLM | **1000** |
| `32hex` | LM | **3000** |
| `用户::域名:挑战:响应` | NetNTLMv2 | **5600** |
| `::用户:LM响应:NT响应:挑战` | NetNTLMv1 | **5500** |
| `$DCC2$...` | 域缓存凭据 DCC2 | **2100** |
| `$krb5tgs$23$` | Kerberoast（RC4） | **13100** |
| `$krb5tgs$17$` / `$18$` | Kerberoast（AES128 / AES256） | **19600** / **19700** |
| `$krb5asrep$23$` | AS-REP Roasting（RC4） | **18200** |
| `$krb5asrep$17$` / `$18$` | AS-REP（AES） | **32100** / **32200** |
| `$krb5pa$23$` | Kerberos 预认证 | **7500** |
| `$WINHELLO$` | Windows Hello PIN | **28100** |
| `$bitlocker$` | BitLocker | **22100** |

Kerberos 那几种最容易混。记法：`tgs` 是服务票据、`asrep` 是没开预认证的账户、`pa` 是预认证过程。后面的 `23`/`17`/`18` 是加密类型：23=RC4，17=AES128，18=AES256。

### 数据库

| 形态 | 是什么 | hashcat 模式 |
| --- | --- | --- |
| `16hex` | MySQL 3.23（OLD_PASSWORD） | **200** |
| `*` + 40hex | MySQL 4.1+ / 5.x | **300** |
| `$A$...` / `$mysql$A$...` | MySQL 的 sha256crypt | **7401** |
| `$mysqlna$...` | MySQL CRAM (SHA1) | **11200** |
| `0x0100...` | MSSQL 2000 | **131** |
| `0x0100...`（更长） | MSSQL 2005 | **132** |
| `0x0200...` | MSSQL 2012 / 2014 | **1731** |
| `$postgres$...` | PostgreSQL CRAM (MD5) | **11100** |
| `SCRAM-SHA-256$...` | PostgreSQL SCRAM | **28600** |
| `$mongodb-scram$*0*` / `*1*` | MongoDB SCRAM-SHA-1 / SHA-256 | **24100** / **24200** |
| `32hex:20位数字` | PostgreSQL 旧版（md5+盐） | **12** |

MySQL 4.1+ 那个 `*` 开头别丢，40 位十六进制前面带星号才是对的。

### 加密文件 / 容器 / 钱包

| 前缀 | 是什么 | hashcat 模式 |
| --- | --- | --- |
| `$7z$` | 7-Zip | **11600** |
| `$RAR3$` | RAR3 | **12500**（或 23700） |
| `$rar5$` | RAR5 | **13000** |
| `$pkzip2$` | ZIP（新版 hashcat 提取格式） | **17200** |
| `$zip2$` | WinZip | **13600** |
| `$zip3$` | SecureZIP AES | **23001/23002/23003** |
| `$office$*2007*` / `*2010*` / `*2013*` | MS Office 对应版本 | **9400** / **9500** / **9600** |
| `$oldoffice$0` / `$oldoffice$3` | Office ≤ 2003 | **9700** / **9800** |
| `$pdf$1*` / `$pdf$2*` / `$pdf$5*` | PDF 各代 | **10400** / **10500** / **10600·10700** |
| `$bitcoin$` | Bitcoin / Litecoin wallet.dat | **11300** |
| `$ethereum$p` / `$s` / `$w` | Ethereum（PBKDF2 / scrypt / 预售） | **15600** / **15700** / **16300** |
| `$electrum$` | Electrum 钱包 | **16600** |
| `$metamask$` | MetaMask | **26600** |
| `$keepass$` | KeePass | **13400** / **34300** |
| `$truecrypt$` | TrueCrypt | **29311** 起 |
| `$veracrypt$` | VeraCrypt | **29411** 起 |
| `$luks$1` / `$luks$2` | LUKS v1 / v2 | **29511** 起 / **34100** |
| `$bitlocker$` | BitLocker | **22100** |
| `$sshng$` | OpenSSH 私钥 | **22911 / 22921 / 22931** 等 |
| `$gpg$` | GPG 私钥 | **17010 / 17020 / 17030** |
| `$pdf$`、`$office$` 之外的 `$pkzip2$` | ZIP | 见上 |

TrueCrypt / VeraCrypt / LUKS 的模式号是"哈希算法 + 加密算法"的笛卡尔积，一串十几个。不确定就先 `hashcat --identify` 让它自己挑。

### 裸十六进制按长度认

没有前缀的哈希只能数长度，而且**一定有歧义**，必须结合来源判断。

| 长度 | 可能是 | 模式 | 怎么区分 |
| --- | --- | --- | --- |
| 8 hex | LM 的一半、CRC32 | 3000 | 少见 |
| 16 hex | MySQL323、CRC-64 | **200** | 数据库场景 |
| 32 hex | MD5 / NTLM / MD4 / LM / 半 MD5 | **0 / 1000 / 900 / 3000 / 5100** | 见下 |
| 40 hex | SHA1 | **100** | Web 应用 |
| `*`+40 hex | MySQL 4.1+ | **300** | 有星号 |
| 56 hex | SHA2-224 | **1300** | |
| 64 hex | SHA2-256 / SHA3-256 / Keccak-256 | **1400** | 默认当 SHA256 |
| 96 hex | SHA2-384 | **10800** | |
| 128 hex | SHA2-512 / Whirlpool | **1700** | |
| 41 字符 `*`+40 | MySQL 4.1+ | 300 | 星号是关键 |

32 位十六进制是最大的坑，MD5、NTLM、MD4、LM 全都是 32 位。判断依据只有来源：

- Windows 的 SAM / 域环境导出 → **NTLM (1000)**
- 网站数据库的 `password` 字段 → **MD5 (0)**
- 有 `user:32hex` 这种结构 → 可能是论坛类（2611/2711/2811）
- LM 一般出现在很老的环境，且第二半常是 `aad3b435b51404eeaad3b435b51404ee`（空密码占位）

实在不确定，就 `-m 0` 和 `-m 1000` 各跑一遍，字典小的话几秒钟的事。

### 花括号 / LDAP 风格

| 前缀 | 是什么 | hashcat 模式 |
| --- | --- | --- |
| `{SHA}` | Netscape LDAP SHA-1 | **101** |
| `{SSHA}` | LDAP SSHA-1（带盐） | **111** |
| `{SSHA256}` | LDAP SSHA-256 | **1411** |
| `{SSHA512}` | LDAP SSHA-512 | **1711** |
| `{smd5}` / `{ssha1}` / `{ssha256}` / `{ssha512}` | AIX 系列 | **6300 / 6700 / 6400 / 6500** |
| `{PKCS5S2}` | Atlassian (PBKDF2-SHA1) | **12001** |
| `{PBKDF2_SHA256}` | RedHat 389-DS LDAP | **10901** |
| `{CRAM-MD5}` | CRAM-MD5 Dovecot | **16400** |

## 怎么自己生成一个哈希来验证判断

拿不准某个格式用哪个模式时，最硬的办法是：用已知密码生成一个同格式的哈希，格式对上了就对上了。

### openssl passwd（crypt 家族，最方便）

```bash
openssl passwd -1   -salt 12345678 hunter2   # $1$  → 模式 500
openssl passwd -5   -salt 12345678 hunter2   # $5$  → 模式 7400
openssl passwd -6   -salt 12345678 hunter2   # $6$  → 模式 1800
openssl passwd -apr1 -salt 12345678 hunter2  # $apr1$ → 模式 1600
```

实测输出：

```
-1     $1$12345678$yraPZIU17Gfrlf.fMmpTM0
-5     $5$12345678$ttrJq2ZUfGPrwZaz5qE8x0XDT3HOoH3m/QhTA4RSm9D
-6     $6$12345678$vgzsI.33iqSz9Kvl/oO03IgwjTg.H7RcuOVm6mn50ZFXcKwrwgetBltay/M35UjLdI5XDPwdUiFZwvEdUaNYM0
-apr1  $apr1$12345678$PxJedScFj6O5L28rmTh.i0
```

`-6` 生成的就是 `$6$` 格式，跟 `/etc/shadow` 里的一模一样。把它丢给 `hashcat -m 1800` 能立刻解出来，说明模式判断正确。

`openssl passwd` 不接受 `-bcrypt`，bcrypt 用下面的 `htpasswd`。

### mkpasswd（whois 包，Kali 自带）

```bash
mkpasswd -m sha-512 -S 12345678 hunter2
mkpasswd -m sha-256 -S 12345678 hunter2
mkpasswd -m md5     -S 12345678 hunter2
```

规则：`sha-512` 对应模式 1800，`sha-256` 对应 7400，`md5` 对应 500。`-S` 是指定盐，要 8 个字符。

### htpasswd（bcrypt / Apache）

```bash
htpasswd -nbB user hunter2     # bcrypt   → 模式 3200
htpasswd -nbm user hunter2     # 默认 MD5 → 模式 1600（$apr1$）
```

实测 `-nbB` 输出：

```
user:$2y$05$7QWmTtP/vxxGYfKJL1tQbeMPXKa/RoIXqX1ONpciyNlCaGYCzp0pO
```

拿到 `$2y$` 就对应模式 3200。

### Python

```python
import bcrypt
print(bcrypt.hashpw(b'hunter2', bcrypt.gensalt(rounds=5)))
# b'$2b$05$bQa4JbAJOT3x1IS7GNZcl.BbpptICEeS50wmnnBtE2FzR6mvqpb7u'  → 模式 3200
```

注意：Python 3.13 起标准库的 `crypt` 模块被移除了，Kali 上跑 `import crypt` 会报错。生成 crypt 系列哈希改用 `openssl passwd` 或 `mkpasswd`。

### 生成之后怎么办

1. 用 `hashcat --identify` 认一下生成的哈希，确认模式号
2. 拿这个模式号去跑那串生成的哈希，字典里放上你刚才用的明文
3. 能解出来，说明模式和格式都对，再用同一个模式去跑真目标

这个流程能排掉"跑了一天没结果，其实是模式选错了"这类冤枉路。

## 字典

Kali 自带 rockyou，但是压缩的，要先解：

```bash
sudo gunzip /usr/share/wordlists/rockyou.txt.gz
wc -l /usr/share/wordlists/rockyou.txt      # 14344392 行
```

常用的字典位置：

- `/usr/share/wordlists/rockyou.txt`：14M 行，最通用
- `/usr/share/wordlists/seclists/`：SecLists 全家桶，分类细
  - `Passwords/` 各种口令表
  - `Usernames/`、`Discovery/Web-Content/` 等其他用途
- `/usr/share/wordlists/dirb/`、`dirbuster/`：目录爆破用，不适用破解
- `john.lst`：john 自带的小字典

CTF 里经常需要临时拼字典，几个来源值得收集：题目名、页面上的公司名/人名、之前别的题泄露的口令、常用弱口令 top100。

## 规则

规则是把字典里每个词做变形再试，等于字典扩容。比换大字典省事得多。

```bash
hashcat -m 0 hash.txt rockyou.txt -r /usr/share/hashcat/rules/best64.rule
```

Kali 自带 29 个规则文件，在 `/usr/share/hashcat/rules/`：

- `best64.rule`：64 条精选规则，性价比最高，先试这个
- `rockyou-30000.rule`：3 万条，配合 rockyou 效果强，慢
- `d3ad0ne.rule`、`dive.rule`：大规则集
- `leetspeak.rule`、`Incisive-leetspeak.rule`：`a→@`、`o→0` 这类替换
- `combinator.rule`：词组合用
- `T0XlC*.rule`：一批 T0XlC 规则集

也可以内联写单条规则，不用文件：

```bash
# -j 作用于左侧词，-k 作用于右侧词
hashcat -m 0 hash.txt rockyou.txt -j 'u'   # 全部转大写
hashcat -m 0 hash.txt rockyou.txt -j 'c'   # 首字母大写
```

想看看规则到底把词变成了什么，用 `--stdout` 直接打印候选，不跑哈希：

```bash
hashcat -a 0 rockyou.txt -r best64.rule --stdout | head -20
```

这个技巧非常实用：规则写错了、候选不合预期，一眼就能看出来。

## 掩码（暴力破解）

`-a 3` 按字符集穷举。内置字符集：

| 占位 | 含义 |
| --- | --- |
| `?l` | 小写 `a-z` |
| `?u` | 大写 `A-Z` |
| `?d` | 数字 `0-9` |
| `?h` | 十六进制小写 `0-9a-f` |
| `?H` | 十六进制大写 `0-9A-F` |
| `?s` | 特殊符号 |
| `?a` | 全部可打印字符（`?l?u?d?s`） |
| `?b` | 全部字节 `0x00-0xff` |

自定义字符集用 `-1` 到 `-8`：

```bash
# 只猜 4 位小写字母
hashcat -m 0 hash.txt -a 3 '?l?l?l?l'

# 自定义字符集
hashcat -m 0 hash.txt -a 3 -1 '?l?d' '?1?1?1?1?1?1'

# 手机号形态：1 开头 + 10 位数字
hashcat -m 0 hash.txt -a 3 '1?d?d?d?d?d?d?d?d?d?d'
```

长度不确定时用递增：

```bash
hashcat -m 0 hash.txt -a 3 '?a?a?a?a?a?a' -i --increment-min=1 --increment-max=6
```

它会从 1 位开始一路试到 6 位，比直接上 6 位省很多时间。

**掩码的算力现实**：`?a` 每位 95 个字符，6 位就是 7350 亿组合。纯 CPU 环境（比如虚拟机）基本跑不动，只适合 4-5 位以内或者字符集很窄的情况。位数多一些必须靠 GPU。

## 常用例子

### 1. 最基本：MD5 + rockyou

```bash
hashcat -m 0 -a 0 hashes.txt /usr/share/wordlists/rockyou.txt
```

实测能正常解出并显示：

```
Status...........: Cracked
Hash.Mode........: 0 (MD5)
Recovered........: 1/1 (100.00%) Digests
```

### 2. 解 `/etc/shadow` 里的 `$6$`

```bash
# 从 shadow 里抠出哈希部分（去掉用户名和前面字段）
sudo cat /etc/shadow | cut -d: -f2 > shadow.txt

hashcat -m 1800 -a 0 shadow.txt rockyou.txt
```

如果文件是 `用户名:哈希` 的格式（比如从数据库导出的），加 `--username` 让 hashcat 忽略用户名：

```bash
hashcat -m 1800 -a 0 dump.txt rockyou.txt --username
```

### 3. 先查已经解出来的，不重复劳动

```bash
# 看哪些已经破了
hashcat -m 1800 shadow.txt --show

# 看哪些还没破，导出成新文件继续跑
hashcat -m 1800 shadow.txt --left > left.txt
```

`--show` 输出格式是 `哈希:明文`：

```
$6$12345678$vgzsI.33...:hunter2
```

带用户名时输出 `用户名:哈希:明文`。

### 4. 解 bcrypt

```bash
hashcat -m 3200 -a 0 bcrypt.txt rockyou.txt
```

bcrypt 是故意设计得慢的，成本因子每加 1 就翻倍。`$2y$05$` 还好，`$2y$12$` 纯 CPU 基本无望。CTF 里遇到高成本 bcrypt，先想办法从别处拿明文，别硬刚。

### 5. 字典 + 规则

```bash
hashcat -m 0 -a 0 hashes.txt rockyou.txt -r /usr/share/hashcat/rules/best64.rule
```

### 6. 字典词后面接两位数字

`hunter22` 这种形态，用混合攻击：

```bash
hashcat -m 0 -a 6 hashes.txt rockyou.txt '?d?d'
```

`-a 6` 是「字典 + 掩码」，掩码接在词后面。

反过来，数字在前：

```bash
hashcat -m 0 -a 7 hashes.txt '?d?d' rockyou.txt
```

`-a 7` 是「掩码 + 字典」。

### 7. 两个字典交叉组合

```bash
hashcat -m 0 -a 1 hashes.txt words1.txt words2.txt
```

会把 words1 的每个词和 words2 的每个词拼起来，`word1word2`。

### 8. 纯数字 / 手机号

```bash
hashcat -m 0 -a 3 hashes.txt '?d?d?d?d?d?d'          # 6 位数字
hashcat -m 0 -a 3 hashes.txt '1?d?d?d?d?d?d?d?d?d?d' # 11 位手机号
```

### 9. NetNTLMv2（内网常见）

```bash
hashcat -m 5600 -a 0 ntlmv2.txt rockyou.txt
```

文件形态是 `用户::域名:挑战:响应:时间戳`，抓 Responder 得到的原样就能用。

### 10. Kerberoast

```bash
hashcat -m 13100 -a 0 kerberoast.txt rockyou.txt
```

`$krb5tgs$23$...` 开头。如果是 `$krb5tgs$17$`（AES128）改用 `-m 19600`，`$18$`（AES256）改用 `-m 19700`。

### 11. ZIP / RAR / 7z 要密码

先把压缩包里的哈希提取出来。新版 hashcat 自带 tools：

```bash
# 看有哪些提取工具
ls /usr/share/hashcat/tools/

# 提取
python3 /usr/share/hashcat/tools/7z2hashcat.py secret.7z > 7z.txt
python3 /usr/share/hashcat/tools/rar2hashcat.py secret.rar > rar.txt

# 破解
hashcat -m 11600 -a 0 7z.txt rockyou.txt     # 7z
hashcat -m 13000 -a 0 rar.txt rockyou.txt    # rar5
```

ZIP 用 `zip2john` 更常见（john 自带），转成 hashcat 格式后是 `-m 17200`。

### 12. 批量跑并保存结果到文件

```bash
hashcat -m 0 -a 0 hashes.txt rockyou.txt -o cracked.txt
```

`-o` 把解出的结果实时写进文件，跑到一半中断也不丢。

### 13. 边跑边看进度

```bash
hashcat -m 0 -a 0 hashes.txt rockyou.txt --status --status-timer=5
```

`--status` 开启状态刷新，`--status-timer=5` 每 5 秒刷一次。长任务必备。

### 14. 限时跑，到点自动停

```bash
hashcat -m 1800 -a 0 shadow.txt rockyou.txt --runtime=3600
```

跑 1 小时自动收工。配合 `--session` 可以之后接着跑：

```bash
hashcat -m 1800 -a 0 shadow.txt rockyou.txt --session=job1
hashcat --restore --session=job1
```

### 15. 先测速，估算要跑多久

```bash
# 基准测试某个模式
hashcat -m 1800 -b

# 或者只看当前配置能跑多少速度
hashcat -m 1800 -a 0 shadow.txt rockyou.txt --speed-only
```

实测本机（CPU 后端）速度参考：

```
MD5          : 约 2257 H/s
sha512crypt  : 约 7 H/s
bcrypt       : 约 7 H/s
```

这个数字说明为什么不能硬啃 bcrypt——7 H/s 意味着 100 万条字典要跑约 40 小时。

### 16. 中文/非 ASCII 口令

口令里有中文时，输出会用 `$HEX[]` 包起来防止乱码。想让字典按正确编码读：

```bash
hashcat -m 0 -a 0 hashes.txt dict.txt --encoding-from=utf-8 --encoding-to=utf-8
```

### 17. 哈希是加盐且盐在文件里

有些格式盐和哈希用冒号分隔（`哈希:盐`），hashcat 认得这种结构，原样丢进去就行，不用手工拆。如果盐是十六进制表示的，可能需要加 `--hex-salt`。

## 性能与环境

### 后端

hashcat 支持 CUDA、HIP、OpenCL、Metal 四种后端。虚拟机里通常只有 OpenCL 走 CPU，速度极慢。查看当前环境：

```bash
hashcat -I
```

它会列出识别到的设备和驱动。

常见处理：

- `--force`：忽略不安全/异常告警强行运行。虚拟机里几乎都要加，不加可能直接报错退出。
- `--backend-ignore-opencl`、`--backend-ignore-cuda`：跳过某个后端
- `-d 1`：指定只用哪个设备

### 调优

- `-O` / `--optimized-kernel-enable`：启用优化内核，速度明显提升，**代价是限制口令最大长度**（一般 31 字符左右）。口令短的话必加。
- `-w 1-4`：工作负载档位，数字越大越吃显卡。默认 2，桌面用 3，专用机器 4。
- `-n`、`-u`、`-T`：手工调 kernel accel / loops / threads，一般不用碰。

`-O` 和 `-w 3` 是最常用的组合：

```bash
hashcat -m 1000 -a 0 hashes.txt rockyou.txt -O -w 3 --force
```

### 断点续跑

hashcat 默认会写 `.restore` 文件，Ctrl+C 之后：

```bash
hashcat --restore --session=你的会话名
```

不给 `--session` 的话会话名默认是 `hashcat`。

## 常见坑

- **模式选错，一切白搭。** 跑之前一定 `--identify` 确认一遍。模式错的表现是速度正常但永远 0%。
- **32 位十六进制不等于 MD5。** 它可能是 NTLM、MD4、LM。看来源，Windows 的就是 NTLM。
- **`$y$` 没救。** hashcat 没有 yescrypt 模式，新版 Linux shadow 默认就是它。别在这上面耗时间。
- **bcrypt 变体容易选错。** `--identify` 给 6 个结果，普通 bcrypt 是 **3200**，其余是特殊封装。选错同样跑不出结果。
- **`-O` 会截断长口令。** 开了 `-O` 之后超过长度上限的口令会被跳过。题目口令可能很长时别加。
- **potfile 会骗你。** 之前解过的哈希再跑会直接跳过（因为已有记录）。想重跑加 `--potfile-disable`，或者换 `--potfile-path`。
- **`--show` 没结果不一定是没破解。** 换个 potfile 路径跑过的结果不在默认 potfile 里，`--show` 就看不到。
- **虚拟机纯 CPU 很慢。** 上面的实测速度（MD5 2257 H/s）是 CPU 跑出来的，跟显卡差几个数量级。CTF 里能用 GPU 就用，或者优先挑计算量小的目标。
- **压缩包要先提取哈希。** 直接把 `.zip`/`.rar` 文件丢给 hashcat 是不行的，得先用对应工具转成 hashcat 格式。
- **`$HEX[]` 不是哈希的一部分。** 输出里出现 `$HEX[...]` 是 hashcat 表示非打印字符的方式，解出来是十六进制，要自己转回文本。
- **规则的顺序有讲究。** 多个 `-r` 会依次叠加，前一个的输出是后一个的输入，不是并行。叠加太多会爆炸。

## 比赛提示

- **先识别再动手。** `hashcat --identify` 一秒出结果，比猜十分钟强。
- **攻防/内网题优先看有没有能直接用的哈希。** `/etc/shadow`、数据库 `password` 字段、NetNTLMv2 抓包、Kerberoast 票据、配置文件里的明文/哈希，这些拿到就可以直接开跑。
- **字典优先级**：题目相关词（题名、公司名、flag 格式片段）> rockyou > 大规则集。自己拼的小字典经常比 rockyou 有效。
- **先小字典后大字典。** 用 rockyou 前几百条 + best64 规则先扫一遍，几秒钟的事，经常就中了。
- **注意哈希是不是带盐。** 带盐的哈希（`$6$`、bcrypt、phpass）同一口令在不同盐下哈希不同，不能用彩虹表，只能逐个撞。没盐的（MD5、NTLM）可以用在线库直接查——`cmd5`、`crackstation` 这类站点，简单口令秒出，比本地跑快得多。
- **在线查询优先于本地跑**。简单 MD5/SHA1/NTLM 先扔在线库试试，省下来的时间拿去啃难的。
- **CTF 的口令通常有规律。** 题目背景里出现过的词、flag 前缀、`admin`+年份、`ctf`+数字，这些都是好候选。写个几十行的针对性字典，命中率往往高于通用字典。
- **记录过程。** 用的什么模式、什么字典、跑了多久、明文是什么，写 writeup 时这些都是有效信息。

## 上游项目

- GitHub：https://github.com/hashcat/hashcat
- 官方 Wiki（模式表和参数说明最权威）：https://hashcat.net/wiki/
- 模式完整列表：https://hashcat.net/wiki/doku.php?id=example_hashes
- 官网：https://hashcat.net/hashcat/
