# Nuclei 使用手册

- 平台：Kali Linux
- 使用领域：授权范围内的 Web 安全检查、暴露面验证与 CTF 靶场学习
- 主要用途：使用模板对 URL、主机或目标列表执行可复现的安全检查，并保存便于复核的结果。
- 工具位置：通常可通过 Kali 软件包安装；实际路径以 `command -v nuclei` 为准。
- 文档核对日期：2026-12-04；以 Nuclei v3 命令体系为主，参数与目录行为须结合本机版本确认。
- 安全边界：只扫描自己拥有或获得明确书面授权的目标。先核对资产范围、允许的测试时间、请求速率、认证方式及禁止项；不要把未确认授权的公网域名、IP、网段或第三方平台交给扫描器。

> Nuclei 是一个模板驱动的扫描引擎，不是“无副作用的漏洞清单”。模板会实际发送网络请求；不同模板可能登录、探测组件、读取敏感路径、触发带外请求，某些检查甚至可能改变目标状态。执行前先读模板、确认行为和影响，再选择范围。

## 目录

- [1. Nuclei 是什么](#1-nuclei-是什么)
- [2. 安装与首次初始化](#2-安装与首次初始化)
- [3. 模板和扫描工作方式](#3-模板和扫描工作方式)
- [4. 最常用的命令](#4-最常用的命令)
- [5. 模板选择与过滤](#5-模板选择与过滤)
- [6. 目标列表、认证与代理](#6-目标列表认证与代理)
- [7. 速率、并发和扫描影响](#7-速率并发和扫描影响)
- [8. 输出、复核与报告](#8-输出复核与报告)
- [9. 自定义 HTTP 模板入门](#9-自定义-http-模板入门)
- [10. 安全的日常工作流](#10-安全的日常工作流)
- [11. 常见问题排查](#11-常见问题排查)
- [12. 常用参数速查](#12-常用参数速查)
- [13. 官方资料](#13-官方资料)

## 1. Nuclei 是什么

Nuclei 由 ProjectDiscovery 维护，核心是“目标 + 模板 + 匹配条件”：它按照模板构造请求，将响应与匹配器（matcher）或提取器（extractor）定义的条件比较，最终输出命中的记录。模板本身通常是 YAML 文件，也可以覆盖 DNS、TCP、SSL、文件、WebSocket、Headless 等协议。

它适合做：

- 在已确认范围内复查已知 CVE、公开暴露文件和常见安全配置问题。
- 对自有靶场或 CTF 环境进行定向验证，辅助理解某个模板检查了什么。
- 将重复检查固化成版本可控的模板，并保存 JSONL、Markdown 或 SARIF 结果供审计。

它不等同于人工渗透测试，也不能仅凭一条命中就认定漏洞成立。模板可能过时、受代理或 CDN 影响、只检测到指纹而未证明可利用，或者因目标行为不同产生误报。最终结论必须结合请求/响应、版本信息、业务上下文和独立复测判断。

## 2. 安装与首次初始化

### 2.1 Kali 软件包安装

先查看 Kali 源中的版本，再安装：

```bash
apt-cache policy nuclei
sudo apt update
sudo apt install nuclei
nuclei -version
nuclei -h
```

Kali 软件包版本可能落后于上游发布。升级通过 Kali 软件包管理器完成：

```bash
sudo apt update
sudo apt install --only-upgrade nuclei
```

若项目需要特定上游版本，可从 [Nuclei Releases](https://github.com/projectdiscovery/nuclei/releases) 下载与系统架构匹配的官方二进制；或按[官方安装说明](https://docs.projectdiscovery.io/opensource/nuclei/install)使用 Go 安装。不要在同一环境中无意混用 apt、手动二进制和 Go 安装版本；先用 `command -v nuclei` 确认当前实际调用的是哪一个。

Go 安装方式（需要符合当前上游要求的 Go 版本）：

```bash
go install -v github.com/projectdiscovery/nuclei/v3/cmd/nuclei@latest
export PATH="$PATH:$(go env GOPATH)/bin"
nuclei -version
```

### 2.2 更新模板并检查运行环境

引擎版本和模板版本是两件事：Kali 通过 apt 更新引擎；模板由 Nuclei 单独管理。初次使用可分别检查并更新：

```bash
nuclei -version
nuclei -update-templates
nuclei -health-check
```

`-update-templates` 会安装或更新社区模板。模板来源、内容和更新版本都会影响扫描请求及结果，因此正式审计建议记录引擎版本、模板版本、扫描时间和所用模板范围。离线或需要固定模板版本的环境，应按团队流程管理模板副本，不要在每次运行时无意拉取新模板。

可用以下命令查看当前版本提供的参数和模板信息：

```bash
nuclei -h
nuclei -tl
nuclei -tgl
```

上游会持续迭代引擎和参数；遇到未知参数时，以本机 `nuclei -h` 和对应版本的官方文档为准。

## 3. 模板和扫描工作方式

典型扫描流程如下：

1. **输入目标**：单个 URL / 主机，或每行一个目标的文件。
2. **选定模板**：默认模板、指定目录、模板 ID、标签、严重级别或工作流。
3. **发送请求**：引擎按模板和限速参数执行检查。
4. **判断命中**：匹配器判断状态码、响应头、正文、正则或 DSL 条件；提取器可提取用于报告的值。
5. **保存和复核**：记录命中证据，手工确认真实影响与误报可能性。

社区模板通常放在用户数据目录下的 `nuclei-templates` 中；具体目录会因系统和环境变量而异。用 `nuclei -h`、`nuclei -health-check` 或启动时输出查看本机模板状态，不要假设所有机器都在相同路径。

常见模板类别包括：

- `http/`：HTTP 服务、Web 漏洞和暴露面检查。
- `dns/`、`ssl/`、`network/`：域名、证书和网络服务检查。
- `file/`：本地文件数据检查；需显式启用文件模板相关选项并确认本机路径范围。
- `headless/`：依赖浏览器的检查；需显式启用 Headless 功能。
- `code/`：代码协议模板；需显式启用 `-code`，执行前应审查模板。
- Fuzzing / DAST 模板：需要显式启用相关功能；当前帮助已将旧 `-fuzz` 标为弃用并推荐 `-dast`。此类检查与普通指纹检查不同，应单独审查模板与请求量。

默认模板集可能排除部分需要显式开启的模板；不要仅凭“使用了默认扫描”就推断某类检查一定运行过。选项可查看本机帮助和[运行文档](https://docs.projectdiscovery.io/opensource/nuclei/running)。

## 4. 最常用的命令

以下示例中的 `https://目标.example`、`target.example` 和文件名均为占位内容。执行前必须替换成**授权范围内**的真实目标。

### 4.1 单个 URL 的基础扫描

```bash
nuclei -u https://目标.example
```

这会使用默认模板集扫描一个 URL。由于默认模板集会变化、请求类型可能多样，不建议不看范围就直接对生产目标运行。

### 4.2 指定模板目录或文件

```bash
nuclei -u https://目标.example -t http/misconfiguration/
nuclei -u https://目标.example -t ./my-templates/check.yaml
```

本地自定义模板建议使用 `./my-templates/check.yaml` 或绝对路径。`http/misconfiguration/` 这类社区模板路径还可由活动模板根目录解析，不应一律当作当前目录下的文件。排查“找不到模板”时先用 `-tl` 查看实际模板路径，再核对工作目录和活动模板根目录。

### 4.3 先小范围试跑并显示详细信息

```bash
nuclei -u https://目标.example -tags misconfig -severity info,low,medium -v
```

这里筛选的是模板标签与严重级别，不代表请求一定低影响。先查看模板内容，确认访问日志、目标响应和误报情况后，再决定是否扩大模板范围。

### 4.4 仅检查一个自建本地靶场

例如自有靶场监听在本机 `8080` 端口：

```bash
nuclei -u http://127.0.0.1:8080 -tags misconfig -rate-limit 2 -concurrency 1 -bulk-size 1
```

这里的 `127.0.0.1` 仅作为本地练习地址示例；若服务不在本机，请先确认目标归属和授权。命令行参数也可使用短形式，如 `-rl 2 -c 1 -bs 1`。

### 4.5 扫描 URL 列表

建立 `targets.txt`，每行写一个完整 URL，例如：

```text
https://app-a.授权域名.example
https://app-b.授权域名.example
```

然后执行：

```bash
nuclei -list targets.txt -tags misconfig -severity info,low,medium -rate-limit 5 -concurrency 2 -bulk-size 2 -jsonl-export results.jsonl
```

扫描前先人工检查 `targets.txt`，确认没有超出授权范围的域名、跳转目的地或第三方资产。批量扫描默认影响更大，需先确认测试窗口和请求上限。

## 5. 模板选择与过滤

### 5.1 常用过滤参数

| 参数 | 作用 | 示例 |
| --- | --- | --- |
| `-tags` | 只运行含指定标签的模板 | `-tags cve,misconfig` |
| `-severity` | 按模板标注的严重级别筛选 | `-severity medium,high,critical` |
| `-id` | 按模板 ID 选择 | `-id <模板ID>` |
| `-author` | 按作者元数据筛选 | `-author projectdiscovery` |
| `-exclude-tags` | 排除标签 | `-exclude-tags dos,fuzz` |
| `-exclude-severity` | 排除级别 | `-exclude-severity info` |
| `-t` | 指定模板或模板目录 | `-t http/exposures/` |
| `-et` | 排除指定模板或目录 | `-et ./templates/noisy/` |

筛选可以组合，例如：

```bash
nuclei -u https://目标.example -tags cve -severity high,critical -exclude-tags dos,fuzz
```

模板 `severity` 是模板作者的分类，不是对目标风险的最终评级。`-tags cve` 也只表示筛选带有该标签的模板，并不保证它覆盖了所有 CVE。

不同过滤维度一般按 AND 组合：上面的命令选择“带 `cve` 标签”且“级别为 high 或 critical”的模板，再排除指定标签。逗号分隔的多个标签通常表示任选其一；如果需要同时满足两个标签，可使用模板条件：

```bash
nuclei -tl -tc "contains(tags, 'cve') && contains(tags, 'wordpress')"
```

这只列出模板，不会发起目标扫描。`-tl` 检查通过后，再增加 `-u` 或 `-list` 并去掉 `-tl` 执行。

查看本机可用模板 ID：

```bash
nuclei -tl
nuclei -tl -tags misconfig
nuclei -tl -severity high,critical
```

### 5.2 运行前检查模板行为

模板运行前，至少检查：

- `id`、`info.name`、`severity`、`tags`、参考链接和模板来源。
- `http` / `dns` / `tcp` 等请求块将访问哪些路径、端口和主机。
- 是否包含 `POST`、上传、删除、写入、命令执行、暴力尝试或其他可能改变状态的操作。
- 是否使用 `interactsh-url` 等外部带外服务，可能向第三方发送目标相关数据或触发外联请求。
- 是否依赖 Cookie、Authorization、客户端证书、环境变量或本地文件。

可以用 `-t` 精确选择文件，并用 `-td` 查看模板内容（参数支持情况以本机帮助为准）。若不需要带外检测，可使用 `-no-interactsh`（短参数 `-ni`）；这会跳过依赖 Interactsh 的模板，结果覆盖面也会相应减少。

### 5.3 固定模板目录和可重复扫描

显式指定社区模板目录，便于记录版本及避免路径混淆：

```bash
nuclei -update-templates -update-template-dir "$HOME/security/nuclei-templates"
nuclei -tl -t "$HOME/security/nuclei-templates/http/misconfiguration/"
```

更新检查与扫描可以分开做。完成模板更新、审查与版本记录后，扫描时使用 `-disable-update-check`，减少运行中自动更新带来的变化：

```bash
nuclei -u http://127.0.0.1:8080 \
  -t "$HOME/security/nuclei-templates/http/misconfiguration/" \
  -disable-update-check -no-interactsh -rate-limit 2
```

`-disable-update-check` 不是离线开关，也不是禁止外联的防火墙；网络访问仍由目标、模板行为及网络环境决定。需要精确重现时，还应保存被使用的模板文件或其 Git 提交及校验值。

## 6. 目标列表、认证与代理

### 6.1 输入文件

基础文本列表示例：

```bash
nuclei -list targets.txt
```

Nuclei 也支持 Burp、JSONL、YAML、OpenAPI 和 Swagger 等输入格式。使用这些格式时应指定与文件匹配的 `-input-mode`，并先检查输入中是否含有超范围域名或敏感请求数据。例如：

```bash
nuclei -list openapi.yaml -input-mode openapi
```

### 6.2 HTTP Header、Cookie 和认证

仅对已授权测试且妥善保管的凭据使用认证参数：

```bash
nuclei -u https://测试环境.授权域名.example \
  -header 'Authorization: Bearer <测试令牌>' \
  -header 'Cookie: session=<测试会话>'
```

也可在 `-header` 中添加自定义 Header。不要将真实令牌、Cookie、密码或个人信息写入公开模板、Git 仓库、命令历史、截图和共享报告。示例中的尖括号占位符必须替换，不能原样使用。

如果模板需要复杂登录流程，应针对会话维持、CSRF 和动态参数编写多请求模板或使用对应版本的认证机制；一条 `-H` 不会自动完成登录、刷新令牌或浏览器交互。Nuclei 另有显式启用的 Headless 模板功能，但它与简单附加请求头不同。测试前检查会话是否仍有效，以及响应是否实际上是登录页。

为避免直接把令牌写进命令历史，可以交互读取并通过变量传递；这仍可能出现在进程参数或调试日志中，不是完整的秘密管理方案：

```bash
read -rsp 'Test token: ' NUCLEI_TEST_TOKEN
printf '\n'
nuclei -u https://测试环境.授权域名.example \
  -t ./my-templates/check.yaml \
  -H "Authorization: Bearer ${NUCLEI_TEST_TOKEN}" -rate-limit 2
unset NUCLEI_TEST_TOKEN
```

### 6.3 代理

需要将**授权测试流量**导入本机代理进行观察时：

```bash
nuclei -u https://测试环境.授权域名.example -proxy http://127.0.0.1:8080
```

代理会改变流量路径和 TLS 行为；只有在测试设备与代理配置可信时使用。不要通过代理规避组织访问控制或隐瞒未授权扫描。

## 7. 速率、并发和扫描影响

Nuclei 有多层并发：

- `-rate-limit` / `-rl`：全局每秒请求上限。
- `-concurrency` / `-c`：同时执行的模板数。
- `-bulk-size` / `-bs`：每个模板并行处理的主机数量。
- `-timeout`：单次请求等待超时秒数。
- `-retries`：失败请求的重试次数。

从保守参数开始，观察目标健康状态和访问日志，再按书面授权逐步调整：

```bash
nuclei -list targets.txt -tags misconfig -rate-limit 3 -concurrency 2 -bulk-size 2 -timeout 10 -retries 0
```

这些参数会共同影响吞吐和目标负载，降低某一个值不代表其他维度也自动足够低。响应变慢、出现大量 `429` / `403`、服务告警或目标方要求停止时，应立即停止扫描并联系授权方，不要通过切换 IP、代理或提高并发继续请求。`-stats` 可用于查看扫描进度。

### 7.1 将常用参数写入配置

把下面内容保存为 `nuclei-lab.yaml`；它是**扫描配置文件**，不是用 `-t` 执行的检测模板：

```yaml
rate-limit: 3
concurrency: 2
bulk-size: 2
timeout: 10
retries: 0
exclude-tags:
  - dos
  - fuzz
```

执行时通过 `-config` 载入，模板仍单独指定：

```bash
nuclei -config ./nuclei-lab.yaml -no-interactsh -list targets.txt \
  -t ./reviewed-templates/ -jsonl-export results.jsonl
```

显式命令行参数可覆盖配置中的对应值。例如临时添加 `-rate-limit 1`，可把本次请求速率进一步降低。排查“命令没写这个选项却生效了”时，检查用户配置、显式配置文件和 profile 是否添加了过滤条件。

### 7.2 中断与续跑

使用 `Ctrl+C` 中断时，查看输出是否给出了恢复文件；只有存在有效恢复文件时才能续跑。对帮助中支持 `-resume` 的版本，可使用实际输出的路径：

```bash
nuclei -resume /实际路径/resume-example.cfg
```

续跑会禁用请求聚类；不要假设它与全新扫描有完全相同的请求组织方式。恢复前再次确认测试窗口和原目标范围。

## 8. 输出、复核与报告

### 8.1 JSONL 和 Markdown

保存 JSONL 结果，便于后续脚本处理：

```bash
nuclei -list targets.txt -tags misconfig -rate-limit 3 -jsonl-export results.jsonl
```

导出 Markdown 报告：

```bash
nuclei -list targets.txt -tags misconfig -markdown-export reports/
```

如流程需要 SARIF：

```bash
nuclei -list targets.txt -tags misconfig -sarif-export results.sarif
```

不同版本支持的导出格式会有差异；运行 `nuclei -h` 核对当前标志。扫描输出可能包含内部主机名、路径、响应片段、软件版本、Cookie 或令牌。报告应按敏感数据处理、限制访问并遵循组织保留期限。除非确实需要，不要启用保存全部请求/响应的选项。

### 8.2 用 jq 查看 JSONL

JSONL 每行是一条独立 JSON 记录，不是一个 JSON 数组。安装 `jq` 后可按行提取关键信息：

```bash
sudo apt install jq
jq -r '[."template-id", .info.severity, ."matched-at"] | @tsv' results.jsonl
```

按模板统计命中数量：

```bash
jq -r '."template-id"' results.jsonl | sort | uniq -c | sort -nr
```

`template-id` 是模板标识，`info.severity` 是模板标注的级别，`matched-at` 是匹配位置；不同协议及版本的结果字段可能不同。先查看一条实际记录，不要把“命中条数”直接当成“独立漏洞数”。

对不需要原始请求/响应的报告，可在支持的版本添加 `-omit-raw`。`-markdown-export` 的参数是目录，而 `-jsonl-export` / `-sarif-export` 的参数是文件路径。

### 8.3 命中之后

对每条发现至少进行以下复核：

1. 记录模板 ID、模板版本、引擎版本、目标 URL、时间和完整扫描参数。
2. 阅读命中模板，确认请求与匹配逻辑；判断它检测的是漏洞、配置特征还是单纯指纹。
3. 检查响应状态、响应片段、重定向和实际受影响的服务版本；排除 CDN、WAF、缓存和代理造成的假象。
4. 在授权范围内用低影响方式独立验证；不要直接执行会产生写入、删除、命令执行、数据外传或服务中断风险的复现步骤。
5. 区分“模板命中”“已验证问题”和“业务风险”；将误报和无法确认的结果明确标注，不要把未经复核的报告直接当成已确认漏洞。

## 9. 自定义 HTTP 模板入门

### 9.1 最小可运行模板

模板通常使用 YAML。下面的示例仅对目标发出一次 `GET`，检查 `/.well-known/security.txt` 是否返回 HTTP 200 且包含 `Contact:`，适合在**自建本地靶场**练习模板结构；这不是漏洞利用，也不能单凭命中判断安全问题。

保存为 `demo-security-txt.yaml`：

```yaml
id: demo-security-txt

info:
  name: Demo security.txt Presence
  author: local-lab
  severity: info
  description: Check whether the target exposes a security.txt contact file.
  tags: local,misconfig

http:
  - method: GET
    path:
      - "{{BaseURL}}/.well-known/security.txt"
    matchers-condition: and
    matchers:
      - type: status
        status:
          - 200
      - type: word
        part: body
        words:
          - "Contact:"
```

先校验语法，再只对本机自有靶场运行：

```bash
nuclei -validate -t ./demo-security-txt.yaml
nuclei -u http://127.0.0.1:8080 -t ./demo-security-txt.yaml -rate-limit 1 -concurrency 1 -bulk-size 1
```

关键字段说明：

- `id`：稳定且唯一的模板标识。
- `info`：名称、作者、严重级别、描述和标签等元数据。
- `http`：HTTP 请求列表；`method` 指定方法，`path` 为访问路径。
- `matchers`：响应匹配规则。上例要求 **status 200 且正文含 `Contact:`**。
- `matchers-condition`：多个 matcher 之间的逻辑关系；上例为 `and`。
- `part`：指定匹配响应的哪个部分，常见为 `body`、`header` 或 `all`。

模板编写建议：

- 只发送完成检查所需的最少请求；首选只读、可重复、无副作用的验证逻辑。
- 使用明确而独特的匹配条件，并尽量使用多个互相印证的条件降低误报。
- 结果中避免回显口令、密钥、Cookie、个人信息或大段敏感响应；不需要展示的提取器应使用内部提取逻辑。
- 用本机校验命令检查 YAML 和模板语法；在可控靶场先测正例、反例和超时情况，再申请正式使用。
- 不要未经审查就从陌生 URL 下载并执行模板；模板就是可执行的请求逻辑。

有关 HTTP 模板、匹配器和提取器的完整语法，见[HTTP 模板文档](https://docs.projectdiscovery.io/templates/protocols/http/basic-http)、[Matchers](https://docs.projectdiscovery.io/templates/reference/matchers) 与 [Extractors](https://docs.projectdiscovery.io/templates/reference/extractors)。

### 9.2 在本机完成正例与反例练习

以下命令在 Kali 的一个新临时目录中准备练习文件，HTTP 服务仅绑定回环地址。先按上一节保存好模板，然后在终端 A 执行：

```bash
NUCLEI_LAB_DIR="$(mktemp -d -t nuclei-lab-XXXXXX)"
mkdir -p "$NUCLEI_LAB_DIR/.well-known"
printf 'Contact: mailto:security@example.test\nExpires: 2099-01-01T00:00:00Z\n' \
  > "$NUCLEI_LAB_DIR/.well-known/security.txt"
python3 -m http.server 18080 --bind 127.0.0.1 --directory "$NUCLEI_LAB_DIR"
```

在终端 B 切换到模板所在目录，再执行：

```bash
curl -i http://127.0.0.1:18080/.well-known/security.txt
nuclei -validate -t ./demo-security-txt.yaml
nuclei -u http://127.0.0.1:18080 -t ./demo-security-txt.yaml \
  -rate-limit 1 -concurrency 1 -bulk-size 1 -no-interactsh \
  -jsonl-export demo-results.jsonl
```

预期输出中含 `demo-security-txt` 和 `[info]`。这仅表示示例文件满足匹配条件，不表示发现漏洞，也不代表完成了 RFC 9116 全部格式校验。

在终端 A 用 `Ctrl+C` 停止服务，将测试文件内容改为不含 `Contact:` 的文本后重启服务并重跑，预期不再命中。这样可以同时验证“应当命中”和“不应命中”的分支。练习结束后停止 HTTP 服务。

### 9.3 BaseURL 与 RootURL

若输入为 `https://app.example.test/team/page`：

| 变量 | 含义 | 示例值 |
| --- | --- | --- |
| `{{BaseURL}}` | 输入 URL，包含其路径 | `https://app.example.test/team/page` |
| `{{RootURL}}` | scheme、主机与端口组成的站点根 | `https://app.example.test` |
| `{{Hostname}}` | 主机与端口（若有） | `app.example.test` |
| `{{Host}}` | 不含端口的主机 | `app.example.test` |
| `{{Scheme}}` | URL 协议 | `https` |

入门模板使用 `BaseURL` 便于演示，但若检查的文件规定必须位于站点根路径，应把路径改为 `{{RootURL}}/.well-known/security.txt`。二者用错可能访问到业务子路径，造成漏报或与预期不同的请求。

### 9.4 Matcher、DSL 与 Extractor

上例有两个 matcher，并通过 `matchers-condition: and` 连接。如果一个 `word` matcher 内有多个词，控制这些词之间关系的是该 matcher 自己的 `condition: and`，两者不能混淆。未显式指定时，两类组合通常都默认 OR。

同样的示例也可将原 `matchers` 块替换成一个 DSL matcher：

```yaml
    matchers:
      - type: dsl
        dsl:
          - 'status_code == 200 && contains(body, "Contact:")'
```

Matcher 用于判断是否命中；Extractor 用于提取结果。需要从演示文件提取联系地址时，可以在 HTTP 请求块内，与 `matchers` 同级增加：

```yaml
    extractors:
      - type: regex
        name: contact
        part: body
        group: 1
        regex:
          - '(?m)^Contact:[ \t]*([^\r\n]+)'
```

`group: 1` 表示只取第一个捕获组。复杂多请求流程还可使用命名的内部提取器传递动态值；具体作用域和请求格式要求应按对应版本的 Extractors 文档核对。

### 9.5 调试模板

只对前面的本机练习模板打开详细请求/响应：

```bash
nuclei -u http://127.0.0.1:18080 -t ./demo-security-txt.yaml -debug
```

排查顺序是：确认加载了正确模板 → 核对最终请求 URL → 查看状态码及正文 → 对照 matcher → 检查过滤条件。`-validate` 只校验模板，不会证明目标确实存在对应问题；`-debug` 输出可能包含凭据和响应内容，分享前应脱敏。

## 10. 安全的日常工作流

一个适用于内部授权资产的基础流程：

1. **确认范围**：取得书面许可，确定域名、IP、环境、账号、窗口、请求速率、禁止模板和紧急联系人。
2. **准备清单**：只收录范围内的目标；去重并检查 DNS、重定向和第三方托管边界。
3. **固定工具**：记录 `nuclei -version` 和模板版本；必要时将模板更新与正式扫描分开执行。
4. **先小后大**：先用少量主机、明确的模板目录和低限速试跑，关注目标负载和误报。
5. **分阶段扩展**：经授权方确认后再增加模板类别和资产；不默认启用 Headless、Code、Fuzzing 或可能产生外联的模板。
6. **保存证据**：输出到受控目录，去除不必要的请求/响应和秘密数据。
7. **人工复核**：验证命中、评估影响、标记误报，并让修复方能够复现。
8. **结束清理**：停止任务、妥善保存或删除临时文件、报告凭据问题并按要求撤销测试账号。

### 扫描记录建议

```text
任务编号：
授权方 / 授权文件：
范围：
排除项：
测试窗口：
Nuclei 引擎版本：
模板来源与版本：
模板筛选：
限速 / 并发 / 超时：
认证方式（不记录秘密本身）：
输出位置与访问控制：
复核人 / 复核结论：
```

## 11. 常见问题排查

### `nuclei: command not found`

```bash
command -v nuclei
echo "$PATH"
```

检查是否已安装、当前用户的 `PATH` 是否包含二进制目录，以及 apt / Go / 手动安装是否指向不同的程序。

### 没有模板或提示模板目录异常

检查网络访问、模板更新错误和用户目录写权限：

```bash
nuclei -update-templates
nuclei -health-check
```

需要自定义模板目录时查看当前版本帮助中的 `-update-template-dir` 选项。不要以 root 长期运行扫描来掩盖普通用户目录权限问题。

### 模板校验失败

```bash
nuclei -validate -t ./my-template.yaml
```

检查 YAML 缩进、字段名称、引号、列表格式和 Nuclei 版本兼容性；从官方 HTTP 模板文档核对字段，不要用关闭严格校验来掩盖不确定语法。

### 没有命中

无结果只表示本次选定模板、版本、输入和网络条件下没有记录到匹配，不代表目标没有漏洞。检查：URL scheme / 端口、TLS、模板筛选条件、重定向、认证状态、代理、WAF、模板更新和目标响应是否正确。

### 命中太多或疑似误报

先停止扩大扫描；缩小到单个目标和具体模板，查看响应和模板匹配条件，再用独立、低影响方式复测。不要先通过关闭证书校验、无限跟随跳转或启用全部模板来追求“更多结果”。

### 超时、连接失败或 429 / 403 增多

确认目标服务是否可达、DNS 和代理是否正常；降低 `-rate-limit`、`-concurrency` 和 `-bulk-size`，并遵守目标限速要求。若服务异常或授权方要求停止，立即终止。

## 12. 常用参数速查

| 参数 | 作用 |
| --- | --- |
| `-u` / `-target` | 指定单个目标 URL 或主机 |
| `-list` / `-l` | 从文件读取目标 |
| `-t` | 指定模板文件或目录 |
| `-w` | 指定工作流 |
| `-tags` | 按标签筛选模板 |
| `-severity` | 按严重级别筛选模板 |
| `-id` | 按模板 ID 筛选 |
| `-exclude-tags` | 排除指定标签 |
| `-rate-limit` / `-rl` | 限制每秒请求数 |
| `-concurrency` / `-c` | 限制并行执行模板数 |
| `-bulk-size` / `-bs` | 限制每个模板并行处理的主机数 |
| `-timeout` | 设置请求超时秒数 |
| `-retries` | 设置失败重试次数 |
| `-header` / `-H` | 添加请求 Header / Cookie |
| `-proxy` | 配置 HTTP / SOCKS 代理 |
| `-jsonl-export` | 导出 JSONL |
| `-markdown-export` | 导出 Markdown 报告目录 |
| `-sarif-export` | 导出 SARIF 文件 |
| `-validate` | 校验模板 |
| `-update-templates` | 更新社区模板 |
| `-no-interactsh` / `-ni` | 禁用依赖 Interactsh 的模板 |
| `-stats` | 显示运行统计 |
| `-h` | 查看本机版本的完整帮助 |

## 13. 官方资料

- [Nuclei 官方文档](https://docs.projectdiscovery.io/opensource/nuclei/overview)
- [安装 Nuclei](https://docs.projectdiscovery.io/opensource/nuclei/install)
- [运行 Nuclei](https://docs.projectdiscovery.io/opensource/nuclei/running)
- [Nuclei 输入格式](https://docs.projectdiscovery.io/opensource/nuclei/input-formats)
- [官方模板仓库](https://github.com/projectdiscovery/nuclei-templates)
- [HTTP 模板](https://docs.projectdiscovery.io/templates/protocols/http/basic-http)
- [Matchers 匹配器](https://docs.projectdiscovery.io/templates/reference/matchers)
- [Extractors 提取器](https://docs.projectdiscovery.io/templates/reference/extractors)
- [Kali Nuclei 工具页](https://www.kali.org/tools/nuclei/)

> 最后提醒：Nuclei 的扫描结果是待复核线索，不是自动生成的最终安全结论。每次运行前先确认授权、范围、模板行为、限速和数据处理方式。
