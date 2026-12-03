---
aliases:
  - "/knowledge/04-tools-systems/kali/%E6%8C%89%E4%BD%BF%E7%94%A8%E9%A2%86%E5%9F%9F%E6%95%B4%E7%90%86/03-%E7%BD%91%E7%BB%9C%E6%89%AB%E6%8F%8F%E4%B8%8E%E9%9A%A7%E9%81%93vpn/nmap_%E8%AF%A6%E7%BB%86%E4%BD%BF%E7%94%A8%E6%89%8B%E5%86%8C/"
---
# Nmap 详细使用手册

## 1. 判断

这份手册面向以下场景：

- CTF 靶场信息收集
- 授权渗透测试中的端口与服务探测
- Web / 中间件 / 常见服务枚举
- 从“开放端口”逐步收敛到“具体攻击面”

本文重点不是罗列全部参数，而是建立一套实战可复用的 `nmap` 使用方法，尤其适合：

- 不知道目标上有什么服务
- 不知道该先扫哪些端口
- 不知道什么时候该用 `-sV`、`-sC`、`--script`
- 不知道如何从扫描结果联想到漏洞方向

---

## 2. 关键线索

`nmap` 在实战里的核心价值有四个：

1. 发现主机
2. 发现端口
3. 识别服务
4. 用 NSE 脚本做轻量枚举

你需要始终记住：

- `nmap` 主要解决“目标暴露了什么”
- 不直接等于“拿下目标”
- 扫描结果的意义在于建立攻击面模型

例如：

- `80/tcp open http` -> 需要继续做 Web 指纹
- `8080/tcp open http Apache Tomcat` -> 需要联想到 Java 中间件
- `8009/tcp open ajp13` -> 需要联想到 AJP / Ghostcat
- `6379/tcp open redis` -> 需要考虑未授权
- `7001/tcp open weblogic` -> 需要考虑 WebLogic 历史洞

---

## 3. 解题步骤

下面按实战顺序讲。

## 3.1 基本语法

最基本格式：

```bash
nmap [扫描选项] [目标]
```

常见目标写法：

```bash
nmap 192.168.1.10
nmap 192.168.1.0/24
nmap 192.168.1.10 192.168.1.20
nmap example.com
```

常见端口写法：

```bash
-p 80
-p 80,443,8080
-p 1-1000
-p-
```

说明：

- `-p 80`：扫单端口
- `-p 80,443,8080`：扫多个端口
- `-p 1-1000`：扫范围
- `-p-`：扫全部 65535 个 TCP 端口

---

## 3.2 常用扫描流程

建议固定成三段式：

1. 先发现开放端口
2. 再做服务识别
3. 再做脚本枚举

最常见模板：

```bash
nmap -Pn -sS -p- --min-rate 3000 <TARGET_IP>
nmap -Pn -sV -sC -p <开放端口列表> <TARGET_IP>
nmap -Pn --script <脚本名> -p <端口> <TARGET_IP>
```

这样做的原因：

- 先全端口找暴露面
- 再对真正开放的端口精细分析
- 避免对全端口直接 `-sV -sC` 导致过慢

---

## 3.3 主机发现相关

### 默认主机发现

```bash
nmap 192.168.1.10
```

默认会先判断目标是否在线。

### 跳过主机发现

```bash
nmap -Pn 192.168.1.10
```

适用场景：

- 靶场常禁 ICMP
- 防火墙丢弃探测包
- 明知目标在线，只想直接扫端口

在 CTF / 靶场里，`-Pn` 很常用。

### 仅做主机发现

```bash
nmap -sn 192.168.1.0/24
```

作用：

- 只判断哪些主机在线
- 不做端口扫描

常用于内网存活探测。

---

## 3.4 端口扫描方式

## 3.4.1 SYN 扫描

```bash
nmap -sS <TARGET_IP>
```

特点：

- 常用
- 速度快
- 隐蔽性比全连接稍好
- 需要较高权限

在 Kali 里这是最常用的 TCP 扫描方式。

## 3.4.2 TCP 全连接扫描

```bash
nmap -sT <TARGET_IP>
```

特点：

- 不依赖原始套接字权限时可用
- 比 `-sS` 笨重一些
- 在受限环境里常作为替代

## 3.4.3 UDP 扫描

```bash
nmap -sU <TARGET_IP>
```

特点：

- 慢
- 容易出现 `open|filtered`
- 常用于 DNS、SNMP、TFTP、NTP 等

实战里不要一开始就全 UDP 全端口，优先扫常见 UDP 端口。

例如：

```bash
nmap -sU -p 53,67,68,69,123,137,138,161,162 <TARGET_IP>
```

## 3.4.4 指定端口

```bash
nmap -p 80,443,8080 <TARGET_IP>
```

适用于：

- 已知服务端口
- 二次精扫
- 只关注 Web 或中间件端口

## 3.4.5 全端口扫描

```bash
nmap -p- <TARGET_IP>
```

适用于：

- 初始摸排
- 靶场题目
- 容易藏服务的环境

推荐搭配：

```bash
nmap -Pn -sS -p- --min-rate 3000 <TARGET_IP>
```

---

## 3.5 端口状态说明

扫描结果中常见状态：

- `open`：端口开放
- `closed`：端口关闭
- `filtered`：被过滤，通常有防火墙
- `open|filtered`：无法确定是开放还是被过滤
- `closed|filtered`：无法确定是关闭还是被过滤

实战理解：

- `open` 最重要，说明有服务面
- `filtered` 不代表没东西，可能只是被拦
- `open|filtered` 在 UDP 里很常见

---

## 3.6 服务识别

### 版本识别

```bash
nmap -sV <TARGET_IP>
```

作用：

- 识别服务类型
- 尝试识别产品和版本

例如：

```text
80/tcp   open  http    nginx 1.18.0
8080/tcp open  http    Apache Tomcat/Coyote JSP engine
22/tcp   open  ssh     OpenSSH 8.4p1 Debian 5
```

实战价值：

- 你可以据此判断技术栈
- 再去归因漏洞方向

### 提高识别强度

```bash
nmap -sV --version-intensity 9 <TARGET_IP>
```

说明：

- 数字越高，探测越积极
- 更耗时

默认情况下通常够用，必要时再提高。

### 只扫指定端口做版本识别

```bash
nmap -Pn -sV -p 22,80,443,8080,8009 <TARGET_IP>
```

这是实战里最常用的方式。

---

## 3.7 默认脚本与基础枚举

### 使用默认脚本

```bash
nmap -sC <TARGET_IP>
```

作用：

- 运行一组安全、常用的 NSE 脚本
- 常用于基础信息收集

### 与服务识别一起用

```bash
nmap -Pn -sV -sC -p <PORTS> <TARGET_IP>
```

这是最常见的精扫命令。

默认脚本可能帮你发现：

- HTTP 标题
- SSL 证书
- SMB 信息
- FTP 匿名登录
- SSH 主机指纹
- RPC / NFS 信息

---

## 3.8 NSE 脚本系统

NSE 是 `nmap` 的脚本引擎，用来做更深入的枚举、检测和验证。

## 3.8.1 查看脚本帮助

```bash
nmap --script-help http-title
```

也可以看多个：

```bash
nmap --script-help ajp-headers,ajp-methods
```

## 3.8.2 运行单个脚本

```bash
nmap --script http-title -p 80 <TARGET_IP>
```

## 3.8.3 运行多个脚本

```bash
nmap --script http-title,http-headers -p 80,8080 <TARGET_IP>
```

## 3.8.4 使用脚本分类

```bash
nmap --script default,safe <TARGET_IP>
```

常见分类：

- `default`
- `safe`
- `discovery`
- `auth`
- `brute`
- `vuln`

CTF / 靶场建议优先：

- `default`
- `safe`
- `discovery`

对 `vuln` 和 `brute` 要明确用途再用。

## 3.8.5 传递脚本参数

```bash
nmap --script http-enum --script-args http.useragent=test -p 80 <TARGET_IP>
```

再例如 AJP：

```bash
nmap -Pn -p 8009 --script ajp-request --script-args 'ajp-request.path=/'
```

---

## 3.9 常见 NSE 脚本实战

## 3.9.1 HTTP 标题

```bash
nmap --script http-title -p 80,8080,8081,8443 <TARGET_IP>
```

用于：

- 看站点标题
- 辅助识别系统

## 3.9.2 HTTP 头

```bash
nmap --script http-headers -p 80,8080 <TARGET_IP>
```

用于：

- 看 `Server`
- 看安全头
- 看跳转

## 3.9.3 HTTP 枚举

```bash
nmap --script http-enum -p 80,8080 <TARGET_IP>
```

用于：

- 探测常见路径
- 辅助识别组件

## 3.9.4 SSL 证书

```bash
nmap --script ssl-cert -p 443,8443 <TARGET_IP>
```

用于：

- 看证书主题
- 看备用域名
- 辅助判断组件和环境

## 3.9.5 SMB 枚举

```bash
nmap --script smb-os-discovery -p 445 <TARGET_IP>
```

用于：

- 获取 Windows / Samba 信息

## 3.9.6 FTP 匿名登录

```bash
nmap --script ftp-anon -p 21 <TARGET_IP>
```

## 3.9.7 Redis 简单识别

`nmap` 能做识别，但 Redis 未授权更常结合 `redis-cli`。

先用：

```bash
nmap -Pn -sV -p 6379 <TARGET_IP>
```

## 3.9.8 AJP 枚举

```bash
nmap -Pn -p 8009 --script ajp-headers,ajp-methods <TARGET_IP>
```

如果要试请求：

```bash
nmap -Pn -p 8009 --script ajp-request --script-args 'ajp-request.path=/'
```

适用于：

- Tomcat / AJP 场景
- Ghostcat 线索确认

---

## 3.10 扫描速度控制

### 最小发包速率

```bash
nmap --min-rate 3000 <TARGET_IP>
```

作用：

- 提高扫描速度
- 靶场和内网里很常用

常见搭配：

```bash
nmap -Pn -sS -p- --min-rate 3000 <TARGET_IP>
```

### 时间模板

```bash
nmap -T4 <TARGET_IP>
```

常用等级：

- `-T3`：中等
- `-T4`：较快，实战常用
- `-T5`：激进，可能不稳定

如果目标脆弱或网络不稳，不建议上来就 `-T5`。

---

## 3.11 输出结果保存

### 普通输出

```bash
nmap -oN result.txt <TARGET_IP>
```

### XML 输出

```bash
nmap -oX result.xml <TARGET_IP>
```

### Grepable 输出

```bash
nmap -oG result.gnmap <TARGET_IP>
```

### 一次输出三种格式

```bash
nmap -oA result <TARGET_IP>
```

会生成：

- `result.nmap`
- `result.xml`
- `result.gnmap`

这是最推荐的方式。

---

## 3.12 常见实战命令模板

## 3.12.1 通用初扫

```bash
nmap -Pn -sS -p- --min-rate 3000 -oA fullscan <TARGET_IP>
```

## 3.12.2 对已知开放端口做精扫

```bash
nmap -Pn -sV -sC -p 22,80,443,8080,8009 -oA svcscan <TARGET_IP>
```

## 3.12.3 只扫 Web 常见端口

```bash
nmap -Pn -sV -p 80,443,8080,8081,8443,8000,8888 <TARGET_IP>
```

## 3.12.4 只扫数据库端口

```bash
nmap -Pn -sV -p 1433,1521,3306,5432,6379,27017 <TARGET_IP>
```

## 3.12.5 扫 Java 中间件相关端口

```bash
nmap -Pn -sV -p 7001,7002,8009,8080,8443,1099 <TARGET_IP>
```

## 3.12.6 扫一个网段存活主机

```bash
nmap -sn 192.168.1.0/24
```

## 3.12.7 扫一个网段的常见 Web 端口

```bash
nmap -Pn -sV -p 80,443,8080,8443 192.168.1.0/24
```

---

## 3.13 从扫描结果到漏洞思路

这是最重要的一节。

你不能只会“扫”，还要会“解释扫描结果”。

### 例 1：Tomcat + AJP

结果：

```text
8080/tcp open  http    Apache Tomcat/Coyote JSP engine
8009/tcp open  ajp13
```

联想：

- Java Web
- Tomcat
- AJP 对外开放
- 优先怀疑 Ghostcat

下一步：

```bash
nmap -Pn -p 8009 --script ajp-headers,ajp-methods <TARGET_IP>
msfconsole -q -x "use auxiliary/admin/http/tomcat_ghostcat; set RHOSTS <TARGET_IP>; set RPORT 8009; check; run; exit"
```

### 例 2：Jenkins

结果：

```text
8080/tcp open  http    Jetty
http-title: Dashboard [Jenkins]
```

联想：

- Jenkins 面板
- 看匿名访问
- 看脚本控制台
- 看历史未授权和版本问题

### 例 3：Redis

结果：

```text
6379/tcp open  redis
```

联想：

- 可能未授权
- 下一步用 `redis-cli` 验证

### 例 4：WebLogic

结果：

```text
7001/tcp open  http    Oracle WebLogic Server
```

联想：

- 经典高危中间件
- 看控制台
- 看版本与历史漏洞

---

## 4. Payload / 脚本

## 4.1 通用 Nmap 初扫脚本

```bash
#!/bin/bash
set -e

TARGET="$1"

if [ -z "$TARGET" ]; then
  echo "Usage: $0 <target-ip>"
  exit 1
fi

echo "[*] Full TCP scan"
nmap -Pn -sS -p- --min-rate 3000 -oA "${TARGET}_fullscan" "$TARGET"

echo "[*] Service detection"
nmap -Pn -sV -sC \
  -p 21,22,23,25,53,80,110,111,135,139,143,443,445,873,993,995,1433,1521,2049,2181,2375,3306,3389,5432,5900,6379,7001,8009,8080,8081,8443,9000,9200,11211,27017 \
  -oA "${TARGET}_svcscan" "$TARGET"
```

## 4.2 Web / Java 中间件扫描脚本

```bash
#!/bin/bash
set -e

TARGET="$1"

if [ -z "$TARGET" ]; then
  echo "Usage: $0 <target-ip>"
  exit 1
fi

echo "[*] Scan Web related ports"
nmap -Pn -sV -sC -p 80,443,7001,7002,8009,8080,8081,8443 "$TARGET"

echo "[*] AJP enum"
nmap -Pn -p 8009 --script ajp-headers,ajp-methods "$TARGET" || true

echo "[*] HTTP title and headers"
nmap -Pn --script http-title,http-headers -p 80,443,8080,8081,8443 "$TARGET" || true
```

## 4.3 网段快速探测脚本

```bash
#!/bin/bash
set -e

NET="$1"

if [ -z "$NET" ]; then
  echo "Usage: $0 <cidr>"
  exit 1
fi

echo "[*] Host discovery"
nmap -sn "$NET"

echo "[*] Web ports"
nmap -Pn -p 80,443,8080,8443 "$NET"
```

---

## 5. 使用方法

## 5.1 建议执行顺序

面对一个未知靶机时，推荐顺序如下：

```bash
nmap -Pn -sS -p- --min-rate 3000 -oA fullscan <TARGET_IP>
nmap -Pn -sV -sC -p <开放端口列表> -oA svcscan <TARGET_IP>
```

如果有 Web：

```bash
nmap --script http-title,http-headers,http-enum -p <WEB端口> <TARGET_IP>
```

如果有 AJP：

```bash
nmap -Pn -p 8009 --script ajp-headers,ajp-methods <TARGET_IP>
```

如果有 HTTPS：

```bash
nmap --script ssl-cert -p 443,8443 <TARGET_IP>
```

## 5.2 在你的 Kali 虚拟机中使用

你当前环境优先使用 Kali。连接方式：

```bash
ssh kali-mem
```

如果把脚本放到 Windows 共享目录：

```text
S:\share\misc\
```

那么 Kali 中路径是：

```text
~/Desktop/share/misc/
```

执行：

```bash
chmod +x ~/Desktop/share/misc/<script>.sh
~/Desktop/share/misc/<script>.sh <TARGET_IP>
```

---

## 6. 结果判断

## 6.1 什么结果最值得优先分析

优先级通常如下：

1. 非常见但高价值端口
2. 直接暴露中间件
3. 暴露管理接口
4. 暴露数据库
5. 暴露文件共享服务

例如：

- `8009` 比单纯 `80` 更值得关注
- `7001` 比普通静态站点更值得关注
- `2375`、`6379`、`27017` 都是高风险线索

## 6.2 如何判断该继续用 Nmap 还是切换工具

继续用 `nmap` 的情况：

- 还没弄清楚服务画像
- 还要补脚本枚举
- 还要扫其他端口或网段

切换其他工具的情况：

- 已确认是 Web，转 `whatweb`、`curl`、`nikto`、`gobuster`
- 已确认是 Redis，转 `redis-cli`
- 已确认是 SMB，转 `smbclient`
- 已确认是漏洞方向，转 Metasploit 或专项脚本

## 6.3 常见误区

- 一上来只扫 `80/443`
- 全端口直接 `-sV -sC`，过慢
- 扫到端口不会解释
- 过度依赖 `vuln` 类脚本
- 把 `nmap` 当成漏洞利用工具

---

## 7. 下一步

学会 `nmap` 之后，你下一步应该补齐的是：

- Web 指纹与目录枚举
- 中间件专项打法
- 常见服务验证工具
- 漏洞归因思维

建议把你的实战流程固定为：

```text
nmap 全端口 -> nmap 精扫 -> NSE 枚举 -> 指纹识别 -> 漏洞归因 -> 无害验证
```

如果你后面要做 Tomcat / WebLogic / Redis / Jenkins 这类题，这套流程都能直接复用。

---

## 附：最常用命令速查

### 全端口初扫

```bash
nmap -Pn -sS -p- --min-rate 3000 <TARGET_IP>
```

### 服务识别

```bash
nmap -Pn -sV -sC -p <PORTS> <TARGET_IP>
```

### HTTP 标题

```bash
nmap --script http-title -p 80,8080 <TARGET_IP>
```

### HTTP 头

```bash
nmap --script http-headers -p 80,8080 <TARGET_IP>
```

### HTTP 枚举

```bash
nmap --script http-enum -p 80,8080 <TARGET_IP>
```

### SSL 证书

```bash
nmap --script ssl-cert -p 443,8443 <TARGET_IP>
```

### AJP 枚举

```bash
nmap -Pn -p 8009 --script ajp-headers,ajp-methods <TARGET_IP>
```

### 存活探测

```bash
nmap -sn 192.168.1.0/24
```

### 输出到文件

```bash
nmap -oA result <TARGET_IP>
```
