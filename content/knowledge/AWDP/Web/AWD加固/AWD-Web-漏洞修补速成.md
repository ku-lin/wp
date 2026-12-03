---
aliases:
  - "/knowledge/00-handbook/09-awd/awd-web-%E6%BC%8F%E6%B4%9E%E4%BF%AE%E8%A1%A5%E9%80%9F%E6%88%90/"
---
# AWD Web 漏洞修补速成

> 重点讲 **文件上传**，后面把常见的 Web 漏洞（命令执行、SQL 注入、文件包含、任意文件读取、
> SSRF、反序列化、XSS…）逐个过一遍修法，最后给**不改业务代码的兜底方案**。
>
> 全文贯穿一个思路：**修根因 → 加校验 → 兜底封死**。三层里至少做两层。

---

## 〇、和 Pwn 最大的区别（先看这段）

| | Pwn | Web |
|---|---|---|
| 改什么 | 二进制文件 | **PHP / Java / Python 源码** |
| 怎么改 | 改机器码、等长覆盖 | **直接改代码文本**，想加多少行都行 |
| 生效方式 | 重启服务 | PHP **不用重启**（开了 OPcache 要 reload） |
| 判分关注 | 服务能连上 | **HTTP 200 + 页面内容正常** |
| 最大风险 | 改坏二进制，服务起不来 | **改狠了把正常功能也封了，判分掉分** |

**三条铁律**

1. **先备份**：`cp -r /var/www/html /root/www.orig`
2. **最小改动**：能加一行校验解决，就不要重写整个函数。
3. **改完必须验证**：原 EXP 打不通 **且** 正常访问页面还是 200。

> 判分脚本通常是 `curl http://ip:port/` 看状态码或关键字。
> 你要是把 `index.php` 也拦了，等于自己把分送掉。

---

## 一、通用流程（4 步）

```
① 定位    ② 分类    ③ 原地改     ④ 验证
grep 找  对照速查表  before/after  原EXP打不通 + 正常访问200
```

### ① 定位：先在源码里搜危险模式

```bash
cd /var/www/html

# 上传点
grep -rn "move_uploaded_file\|\$_FILES" --include=*.php .

# 命令执行 / 代码执行
grep -rnE "\b(eval|assert|system|exec|shell_exec|passthru|popen|proc_open|create_function)\s*\(" --include=*.php .

# 文件包含 / 读取
grep -rnE "\b(include|include_once|require|require_once|readfile|file_get_contents|file|fopen|unlink)\s*\(" --include=*.php .

# SQL 拼接
grep -rnE "(mysql_query|mysqli_query|->query)\s*\(.*\\\$" --include=*.php .

# 反序列化 / 变量覆盖
grep -rnE "\b(unserialize|extract|parse_str|mb_parse_str)\s*\(" --include=*.php .

# 直接用超全局变量拼接的
grep -rnE "\\\$_(GET|POST|REQUEST|COOKIE)" --include=*.php . | wc -l
```

### ② 分类：对照第二节的速查表，判断属于哪一类

### ③ 原地改：用 `before / after` 对照，只改出问题的那几行

```bash
cp /var/www/html/vuln.php /var/www/html/vuln.php.bak   # 单文件也备份
vim /var/www/html/vuln.php
```

### ④ 验证

```bash
# 1) 语法没错（改崩了 PHP 会 500，这一步能提前发现）
php -l /var/www/html/vuln.php

# 2) 正常功能还在
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1/index.php

# 3) 原来的 EXP 打一遍，应该打不通了

# 4) 如果开了 OPcache，改完要让它重新加载
systemctl reload php-fpm     # 或者访问一次 opcache_reset 的页面
```

---

## 二、漏洞速查表

| 漏洞 | 特征代码 | 修法一句话 | 兜底 |
|---|---|---|---|
| **文件上传** | `move_uploaded_file($tmp, "up/".$_FILES[f][name])` | 白名单后缀 + 随机重命名 | 上传目录禁止解析 PHP |
| **命令执行** | `system($_GET['cmd'])` | 删掉 / 白名单映射 / `escapeshellarg` | `disable_functions` |
| **SQL 注入** | `"..where id=$_GET[id]"` | 预处理语句 / 转义 / `intval` | flag 表换库换权限 |
| **文件包含** | `include($_GET['page'])` | 白名单数组 | `allow_url_include=Off` + `open_basedir` |
| **任意文件读取** | `readfile($_GET['f'])` | `basename` + `realpath` 前缀校验 | `open_basedir` |
| **SSRF** | `file_get_contents($_GET['url'])` | 协议 + 域名白名单 + 禁内网 IP | `allow_url_fopen=Off` |
| **反序列化** | `unserialize($_COOKIE['d'])` | 换 `json_decode` / `allowed_classes=>false` | 无 |
| **XSS** | `echo $_GET['name']` | 输出 `htmlspecialchars` | CSP + HttpOnly |
| **代码执行** | `eval($_POST['c'])`、`extract($_GET)` | 删掉 | `disable_functions` |
| **弱口令 / 后门** | 硬编码 `admin/123456` | 改密码 + 删后门文件 | 关掉 `phpinfo.php` 等 |

---

## 三、文件上传（重点）

AWD 里 Web 题最主流的得分方式就是 **传一个 webshell 上去**。
所以上传点是**必须第一个修的地方**。

### 3.1 漏洞长什么样

```php
// ❌ 典型的送分代码
<?php
$dir = 'uploads/';
move_uploaded_file($_FILES['file']['tmp_name'], $dir . $_FILES['file']['name']);
echo 'ok';
```

四个致命问题：

1. **完全信任用户提供的文件名** → 可以传 `shell.php`
2. **没有后缀限制** → 什么都能传
3. **没有内容校验** → 传个图片马也能配合文件包含用
4. **上传目录能解析 PHP** → 传上去就直接执行

只要修掉其中任意一条（尤其是第 1 和第 4 条），攻击就基本废了。

### 3.2 五层防御（从强到弱）

| 层 | 做法 | 强度 | 说明 |
|---|---|---|---|
| **① 上传目录禁止解析脚本** | nginx / apache 配置 | ★★★★★ | **一劳永逸**，传上去也执行不了 |
| **② 随机重命名 + 固定后缀** | `bin2hex(random_bytes(8)).'.'.$ext` | ★★★★★ | 攻击者猜不到路径，也没法控制后缀 |
| **③ 白名单后缀 + 真实 MIME 校验** | `finfo` / `getimagesize` | ★★★★ | 堵住伪造类型 |
| **④ 文件名净化** | `basename` + 正则 | ★★★ | 防路径穿越和 `.htaccess` |
| **⑤ 大小 / 数量限制** | `size <= 2MB` | ★★ | 防 DoS |

**只做第 ③ 层也能挡住 95% 的自动化脚本**，但遇到解析漏洞就完蛋。
**第 ① 层是唯一"即使全被绕过也不会被打穿"的防线**，成本最低，强烈建议先做它。

### 3.3 完整安全代码（直接抄）

```php
<?php
// upload.php —— 安全版文件上传
$UPLOAD_DIR = __DIR__ . '/uploads/';
$MAX_SIZE   = 2 * 1024 * 1024;                 // 2 MB

$ALLOW_EXT  = ['jpg', 'jpeg', 'png', 'gif'];   // 白名单：只允许这些
$ALLOW_MIME = ['image/jpeg', 'image/png', 'image/gif'];

// 1) 上传是否成功
if (empty($_FILES['file']) || $_FILES['file']['error'] !== UPLOAD_ERR_OK) {
    http_response_code(400);
    exit('上传失败');
}
$f = $_FILES['file'];

// 2) 大小
if ($f['size'] > $MAX_SIZE) {
    http_response_code(400);
    exit('文件太大');
}

// 3) 后缀白名单（用 pathinfo 取最后一段，不要用 explode('.') 取 [1]）
$ext = strtolower(pathinfo($f['name'], PATHINFO_EXTENSION));
if (!in_array($ext, $ALLOW_EXT, true)) {
    http_response_code(400);
    exit('后缀不允许');
}

// 4) 真实 MIME 校验
//    注意：$_FILES['file']['type'] 是【客户端给的】，可以随便改，绝对不能信！
$mime = (new finfo(FILEINFO_MIME_TYPE))->file($f['tmp_name']);
if (!in_array($mime, $ALLOW_MIME, true)) {
    http_response_code(400);
    exit('文件内容不是图片');
}

// 5) 图片必须真能解析出宽高（挡掉"图片马"）
if (@getimagesize($f['tmp_name']) === false) {
    http_response_code(400);
    exit('不是合法图片');
}

// 6) 随机重命名落盘 —— 彻底丢掉用户给的文件名
if (!is_dir($UPLOAD_DIR)) {
    mkdir($UPLOAD_DIR, 0755, true);
}
$newName = bin2hex(random_bytes(8)) . '.' . $ext;   // 例：3f9a1c...e2.jpg
$dest    = $UPLOAD_DIR . $newName;

if (!move_uploaded_file($f['tmp_name'], $dest)) {
    http_response_code(500);
    exit('保存失败');
}
chmod($dest, 0644);

echo '上传成功: ' . htmlspecialchars($newName, ENT_QUOTES, 'UTF-8');
```

**为什么随机重命名这么关键**

- 攻击者拿不到路径，没法直接访问 webshell
- 后缀由**你**决定，不是他给的 `.php`
- 顺带解决了 `../../` 路径穿越、`%00` 截断、文件名过长等问题

**如果你必须保留原文件名**，那至少这样净化：

```php
$name = basename($f['name']);                            // 去掉目录部分
$name = str_replace(["\0", '/', '\\', ':', '*', '?'], '', $name);  // 去空字节和特殊字符
$name = preg_replace('/[^A-Za-z0-9._-]/', '_', $name);   // 只留安全字符
$name = ltrim($name, '.');                               // 禁止 .htaccess / .user.ini
if (!preg_match('/\.(jpg|jpeg|png|gif)$/i', $name)) {    // 再确认一次后缀
    exit('后缀不允许');
}
$dest = $UPLOAD_DIR . time() . '_' . $name;
```

> `ltrim($name, '.')` 这一步很重要：`.htaccess` 和 `.user.ini` 是**配置文件**，
> 传上去之后会被服务器解析，等于直接拿到了执行权限。

### 3.4 不改代码的兜底（服务器配置）—— 优先级最高

**nginx：上传目录禁止执行**

```nginx
location ^~ /uploads/ {
    # 这个目录下的任何脚本文件一律 403
    location ~ \.(php|php5|php7|phtml|pht|phar|shtml|jsp|asp)$ {
        deny all;
    }
    autoindex off;                 # 禁止列目录
    client_max_body_size 2m;       # 限制上传大小
}
```

**Apache：上传目录关闭 PHP 引擎**

```apache
<Directory /var/www/html/uploads>
    php_admin_flag engine off
    RemoveHandler .php .phtml .php5 .pht .phar
    RemoveType    .php .phtml .php5 .pht .phar
    <FilesMatch "\.(php|php5|phtml|pht|phar|htaccess|user\.ini)$">
        Require all denied
    </FilesMatch>
    AllowOverride None          # 关键：不让目录里的 .htaccess 生效
</Directory>
```

**如果用 `.htaccess`（允许 AllowOverride 时的次选）**

```apache
# /var/www/html/uploads/.htaccess
php_flag engine off
AddType text/plain .php .phtml .php5 .pht .phar
<FilesMatch "\.(php|php5|phtml|pht|phar|htaccess|user\.ini)$">
    Require all denied
</FilesMatch>
```

> **注意**：`.htaccess` 放在上传目录里，攻击者如果能上传自己的 `.htaccess`，
> 就可能覆盖掉你的规则。所以 **服务器配置 > .htaccess**，并且上传白名单里
> 不能有 `htaccess` 这类名字。

**最彻底：把上传目录挪出 webroot**

```php
$UPLOAD_DIR = '/var/upload_data/';    // 不在 /var/www/html 下面，外网根本访问不到
```
再用一个下载脚本按"随机文件名"读取输出。这样即使传了 PHP 也永远执行不了。

**一个常见误区**

> `chmod 644 shell.php` **不能**阻止 PHP 解析它。
> PHP 是"读文件 + 解释执行"，不是 `exec()`，跟文件的可执行位无关。
> 挂载 `noexec` 也一样拦不住。**必须在 Web 服务器层面关掉解析。**

### 3.5 十种上传绕过手法对照（防守方必须知道）

| 攻击手法 | 原理 | 怎么防 |
|---|---|---|
| 改前端 JS 校验 | 前端校验只是障眼法 | **服务端必须再校验一遍** |
| 改 `Content-Type` | `$_FILES['type']` 由客户端提供 | 用 `finfo` 读**真实** MIME |
| 黑名单后缀绕（`php5`/`phtml`/`pht`/`phar`/`php.`/`.php::$DATA`） | 黑名单永远列不全 | **改成白名单** |
| 大小写 / 空格 / 点（`shell.PHP`、`shell.php `、`shell.php.`） | 过滤不严谨 | `strtolower` + 白名单 |
| `%00` 截断 | 老 PHP（< 5.3.4）才有 | 去掉 `\0` / 升级 PHP |
| 上传 `.htaccess`、`.user.ini` | 配置文件被服务器解析 | 后缀白名单 + `ltrim('.')` + 配置层禁读 |
| 图片马 + 文件包含 | 图片里塞 PHP，靠 LFI 触发 | 图片重编码（GD `imagecreatefrom*` 再存）+ 修 LFI + 目录禁执行 |
| 竞争上传 | 校验后、删除前的一瞬间文件存在 | 先写临时目录再 `rename`；目录禁执行 |
| 解析漏洞（Apache `x.php.jpg`、Nginx `x.jpg/x.php`） | 服务器配置缺陷 | 换安全配置 + **目录禁执行** |
| 压缩包路径穿越（zip 里 `../../shell.php`） | 解压不过滤 entry 名 | 解压时逐个校验文件名，不落 webroot |

**攻击者视角的常见 payload 长这样**（知道长什么样才知道要拦什么）：

```
Content-Disposition: form-data; name="file"; filename="shell.php"
Content-Type: image/jpeg          ← 伪造的，服务端信了就完蛋

<?php @eval($_POST['cmd']); ?>    ← 一句话木马
<?php system($_GET['c']); ?>
<?=`cat /flag`?>                  ← 短标签
<?php $f=fopen('/flag','r');echo fread($f,999); ?>
```

### 3.6 快速定位上传点

```bash
# 找所有接收文件的地方
grep -rn "\$_FILES" --include=*.php .
grep -rn "move_uploaded_file\|copy(\|rename(\|file_put_contents" --include=*.php .

# 看有没有做校验：如果没有 strtolower / in_array / pathinfo / finfo，
# 基本就是裸的
grep -rn -A3 -B3 "move_uploaded_file" --include=*.php .
```

---

## 四、其他常见 Web 漏洞怎么修

> 每一项都是 **❌ 危险代码 → ✅ 修法**。改完记得 `php -l` 检查语法。

### 4.1 命令执行（RCE）

```php
// ❌ 直接把参数丢给 shell
$ip = $_GET['ip'];
system("ping -c 1 " . $ip);      // 传 1.1.1.1;cat /flag 就完蛋
```

```php
// ✅ 修法 A：白名单 + 参数校验 + escapeshellarg
$actions = ['ping' => 'ping -c 1 ', 'date' => 'date'];
$act = $_GET['act'] ?? '';
if (!isset($actions[$act])) { exit('no'); }

$ip = filter_var($_GET['ip'] ?? '', FILTER_VALIDATE_IP);
if ($ip === false) { exit('no'); }

system($actions[$act] . escapeshellarg($ip));
```

```php
// ✅ 修法 B：根本不用 shell（最干净）—— 用 PHP 原生函数替代
$ip = filter_var($_GET['ip'] ?? '', FILTER_VALIDATE_IP);
if ($ip === false) { exit('no'); }

// 例：把 "ping 主机" 换成 fsockopen 探活，不经过 shell，也就没有命令注入
$fp = @fsockopen($ip, 80, $errno, $errstr, 1);
echo $fp ? 'reachable' : 'unreachable';
if ($fp) { fclose($fp); }
```

**兜底：`disable_functions`（只能写在 php.ini / FPM pool 里，`ini_set` 无效）**

```ini
disable_functions = system,exec,shell_exec,passthru,popen,proc_open,pcntl_exec,putenv,assert,mail,dl,symlink
```

> 反引号 `` `cmd` `` 用的是 `shell_exec`，也会被 `disable_functions` 拦掉。
> 但 `LD_PRELOAD` 绕过、`imap_open` 绕过等技巧在特定环境仍有效，别只依赖它。

### 4.2 SQL 注入

```php
// ❌ 直接拼接
$sql = "SELECT * FROM users WHERE name='$_GET[name]'";
$res = $mysqli->query($sql);
```

```php
// ✅ 修法 A：预处理语句（首选）
$stmt = $mysqli->prepare("SELECT id, name FROM users WHERE name = ?");
$stmt->bind_param('s', $_GET['name']);
$stmt->execute();
$res = $stmt->get_result();
```

```php
// ✅ 修法 B：改不动的时候，至少转义 / 强转
$name = $mysqli->real_escape_string($_GET['name'] ?? '');
$id   = intval($_GET['id'] ?? 0);          // 数字参数一律 intval

$sql = "SELECT * FROM users WHERE name='$name' AND id=$id";
```

**几个容易踩的点**

- `intval()` 是**数字参数**的万能解；字符串参数必须用 `real_escape_string` 或预处理。
- `addslashes()` 在 `GBK` 编码下可能被宽字节绕过，能用 `real_escape_string` 就别用它。
- 登录处别用松散比较：`if ($row['pass'] == $_POST['pass'])` 有 `0e` magic hash 问题，
  用 `hash_equals()` 或 `password_verify()`。
- **兜底**：把 flag 存在**另一个库 / 另一个账号**里，Web 用的数据库账号只给最小权限。

### 4.3 文件包含（LFI / RFI）

```php
// ❌ 页面名直接拼路径
include($_GET['page'] . '.php');       // ?page=../../../../flag 或 ?page=php://filter/...
```

```php
// ✅ 白名单（唯一可靠的修法）
$allow = ['home', 'about', 'news', 'contact'];
$page  = $_GET['page'] ?? 'home';
if (!in_array($page, $allow, true)) {
    $page = 'home';
}
include __DIR__ . '/pages/' . $page . '.php';
```

**兜底（php.ini）**

```ini
allow_url_include = Off          ; 禁远程包含（注意：PHP 8.0 已移除该选项，远程包含本身也被砍掉）
allow_url_fopen   = Off          ; 禁远程读取（PHP_INI_SYSTEM，只能写 php.ini）
open_basedir      = /var/www/html:/tmp   ; 把 PHP 关在固定目录里
```

> `open_basedir` 是关键：它让 `../../../../flag`、`php://filter` 之类的读取直接失败。
> 它属于 `PHP_INI_ALL`，**既可以在 php.ini 里写，也可以用 `ini_set()` 在运行时收紧**
> （只能收紧不能放宽）。注意它也会限制你自己代码里的路径，配错了整站 500，**改完一定要 curl 一遍**。

### 4.4 任意文件读取 / 下载

```php
// ❌ 路径直接拼
readfile('/var/www/html/files/' . $_GET['f']);     // ?f=../../../../flag
```

```php
// ✅ basename + realpath 前缀校验
$base = realpath(__DIR__ . '/files');
$f    = realpath($base . '/' . basename($_GET['f'] ?? ''));

// realpath 返回 false = 文件不存在；再用 "$base/" 做前缀比对
if ($f === false || strncmp($f, $base . DIRECTORY_SEPARATOR, strlen($base) + 1) !== 0) {
    http_response_code(403);
    exit('no');
}
header('Content-Type: application/octet-stream');
readfile($f);
```

**为什么不用 `strpos($f, $base) !== 0`？**

因为 `/var/www/html/files_evil/x` 也是以 `/var/www/html/files` 开头的，能被绕过。
一定要比较 `$base . '/'`（带目录分隔符）。

### 4.5 SSRF

```php
// ❌ 用户给的 URL 直接请求
echo file_get_contents($_GET['url']);       // ?url=http://127.0.0.1:6379/ 打内网
```

```php
// ✅ 协议白名单 + 域名白名单 + 禁内网 IP
$u = parse_url($_GET['url'] ?? '');
if (!in_array($u['scheme'] ?? '', ['http', 'https'], true)) exit('no');
if (!in_array($u['host'] ?? '', ['example.com', 'cdn.example.com'], true)) exit('no');

$ip = gethostbyname($u['host']);
if (filter_var($ip, FILTER_VALIDATE_IP,
        FILTER_FLAG_NO_PRIV_RANGE | FILTER_FLAG_NO_RES_RANGE) === false) {
    exit('no');
}

$ctx = stream_context_create([
    'http' => ['follow_location' => 0, 'timeout' => 3],
]);
echo htmlspecialchars((string)file_get_contents($_GET['url'], false, $ctx), ENT_QUOTES, 'UTF-8');
```

**curl 版本要额外加**

```php
curl_setopt($ch, CURLOPT_PROTOCOLS, CURLPROTO_HTTP | CURLPROTO_HTTPS);   // 禁 gopher/dict/file
curl_setopt($ch, CURLOPT_FOLLOWLOCATION, false);                          // 禁 302 跳内网
```

### 4.6 反序列化

```php
// ❌
$obj = unserialize($_COOKIE['data']);
```

```php
// ✅ 能换 JSON 就换
$obj = json_decode($_COOKIE['data'], true);

// ✅ 换不了时，至少禁用对象实例化
$obj = unserialize($_COOKIE['data'], ['allowed_classes' => false]);
```

还要顺手检查源码里有没有 **魔术方法链**：

```bash
grep -rnE "function\s+__(destruct|wakeup|toString|call|invoke|get|set)\s*\(" --include=*.php .
```

有 gadget 链 + 有反序列化入口 = 直接 RCE。

### 4.7 XSS

```php
// ❌ 原样输出
echo '欢迎 ' . $_GET['name'];
```

```php
// ✅ 输出转义（HTML 上下文）
echo '欢迎 ' . htmlspecialchars($_GET['name'] ?? '', ENT_QUOTES, 'UTF-8');
```

```php
// ✅ 输出到 JS 里
$data = ['name' => $_GET['name'] ?? ''];
echo '<script>var d = ' .
     json_encode($data, JSON_HEX_TAG | JSON_HEX_AMP | JSON_HEX_APOS | JSON_HEX_QUOT) .
     ';</script>';
```

**兜底**

```php
header("Content-Security-Policy: default-src 'self'");
setcookie('SESSION', $v, ['httponly' => true, 'samesite' => 'Strict', 'secure' => false]);
```

> AWD 里 XSS 一般不是拿分点（要打管理员），但**如果对手用 XSS 偷了你的 admin cookie
> 去读 flag，那就是掉分点**。输出转义是一行的事，顺手做了。

### 4.8 代码执行 / 变量覆盖

```php
// ❌ 这些都是"直接送 shell"
eval($_POST['code']);
assert($_POST['code']);
preg_replace('/.*/e', $_POST['code'], '');
create_function('', $_POST['code']);
call_user_func($_GET['fn'], $_GET['arg']);
include($_GET['tpl']);
extract($_GET);           // 可以直接覆盖 $is_admin 之类的变量
```

```php
// ✅ 全部删掉，需要动态行为就做白名单映射
$handlers = [
    'sum'  => fn($a, $b) => $a + $b,
    'diff' => fn($a, $b) => $a - $b,
];
$fn = $_GET['fn'] ?? '';
if (!isset($handlers[$fn])) exit('no');
echo (int)$handlers[$fn]((int)$_GET['a'], (int)$_GET['b']);
```

`extract()` 如果实在要留，加 `EXTR_SKIP`：

```php
extract($_GET, EXTR_SKIP);      // 已存在的变量不会被覆盖
```

### 4.9 弱口令 / 后门账号 / 隐藏文件

```bash
# 硬编码口令
grep -rniE "(password|passwd|pwd|secret|key)\s*=\s*['\"][^'\"]{1,20}['\"]" --include=*.php .
grep -rn "md5(\$" --include=*.php .

# 可疑的调试/后门文件
ls -la /var/www/html
find /var/www/html -name "phpinfo.php" -o -name "test.php" -o -name "debug.php" -o -name "shell*.php"
find /var/www/html -name ".*" -type f              # .htaccess / .user.ini / .DS_Store

# 最近被改过的文件（对手可能已经改过你的代码）
find /var/www/html -type f -newermt '-6 hours' -ls
```

**修法**

- 直接改掉硬编码口令，或者把校验改成 `password_verify()`
- 删掉 `phpinfo.php`、`test.php`、`backup.sql`、`.git/` 这类泄露文件
- 检查 `robots.txt`、`www.zip`、`www.tar.gz` 有没有把源码送出去

---

## 五、兜底：不动业务代码（php.ini + 全局 WAF）

业务代码太多改不过来？用下面这层"外挂"，几分钟覆盖全站。

### 5.1 php.ini / PHP-FPM pool

```ini
; /etc/php/*/fpm/php.ini  或  pool 配置里的 php_admin_value
disable_functions = system,exec,shell_exec,passthru,popen,proc_open,pcntl_exec,putenv,assert,mail,dl,symlink
allow_url_include = Off
allow_url_fopen   = Off
open_basedir      = /var/www/html:/tmp
expose_php        = Off
display_errors    = Off
log_errors        = On
```

```ini
; PHP-FPM pool（www.conf）—— 有效范围更大，不受 ini_set 影响
php_admin_value[disable_functions] = system,exec,shell_exec,passthru,popen,proc_open
php_admin_value[open_basedir]      = /var/www/html:/tmp
```

> **重要**：`disable_functions` 的配置模式是 `PHP_INI_SYSTEM`，
> **不能用 `ini_set()` 在运行时改**，必须写在 php.ini 或 FPM pool 里，然后 `systemctl reload php-fpm`。
> （`open_basedir` 不一样，它是 `PHP_INI_ALL`，运行时 `ini_set` 可以收紧。）

### 5.2 挂一个全局 WAF（`auto_prepend_file`）

**php.ini 方式**

```ini
auto_prepend_file = /var/www/waf.php
```

**`.user.ini` 方式**（不需要重启，对 CGI / FastCGI 生效；mod_php 无效）

```ini
; /var/www/html/.user.ini
auto_prepend_file = /var/www/waf.php
```

这样**每个 PHP 脚本执行前都会先跑 `waf.php`**，等于全站加了一层过滤。

> **注意**：`.user.ini` 只对**它所在目录及子目录**生效。
> 而且攻击者如果能在你的目录里上传 `.user.ini`，他也能改这个配置 ——
> 所以上传白名单一定要把这类文件挡掉。

### 5.3 通用 `waf.php`（直接抄）

```php
<?php
// /var/www/waf.php —— 通过 auto_prepend_file 全局生效
// 建议先用 LOG_ONLY = true 观察一天，确认不误伤再改成拦截

const LOG_ONLY = true;          // true = 只记录不拦；false = 直接 403

$patterns = [
    // 路径穿越 / 包含
    '#(?:\.\./|\.\.\\\\)#',
    // 常见 webshell 特征
    '#\b(?:eval|assert|system|exec|shell_exec|passthru|popen|proc_open)\s*\(#i',
    '#(?:base64_decode|gzinflate|str_rot13|assert)\s*\(\s*[\'"]#i',
    '#<\?(?:php)?\s*(?:@)?\s*(?:eval|system|assert)#i',
    // SQL 注入
    '#(?:union\s+all\s+select|union\s+select|information_schema|sleep\s*\(\s*\d|benchmark\s*\()#i',
    // XSS
    '#<script\b|onerror\s*=|onload\s*=|javascript:#i',
    // 命令拼接
    '#[;|&`$]\s*(?:cat|ls|id|whoami|curl|wget|nc|bash|sh)\b#i',
];

$hit = null;
foreach (['_GET', '_POST', '_COOKIE'] as $k) {
    if (empty($GLOBALS[$k]) || !is_array($GLOBALS[$k])) {
        continue;
    }
    foreach ($GLOBALS[$k] as $key => $val) {
        $s = is_array($val) ? http_build_query($val) : (string)$val;
        $s = urldecode($s);                       // 再解一次编码
        foreach ($patterns as $p) {
            if (preg_match($p, $s)) {
                $hit = [$p, $k, $key, $s];
                break 3;
            }
        }
    }
}

if ($hit !== null) {
    error_log(sprintf('[WAF] %s | %s[%s] = %s | ip=%s',
        $hit[0], $hit[1], $hit[2], substr($hit[3], 0, 200),
        $_SERVER['REMOTE_ADDR'] ?? '-'));

    if (!LOG_ONLY) {
        http_response_code(403);
        exit('403 Forbidden');
    }
}
```

**这个 WAF 的定位是"应急"，不是"解决方案"**

- 它**会误伤**：正常功能里出现"system("、`<script`、`../` 的合法输入都会被拦。
  所以先 `LOG_ONLY = true` 跑一段时间，看日志 `/var/log/php-fpm/*.log`。
- **一定要同时修根因**。WAF 只是拖时间的。
- 别把 `curl http://ip/` 这种正常访问拦掉，否则判分直接判你服务挂。

### 5.4 目录权限与文件布局

```bash
# 代码目录：Web 用户只读，不能写（防止对手改你的马/种马）
chown -R root:www-data /var/www/html
find /var/www/html -type d -exec chmod 755 {} \;
find /var/www/html -type f -exec chmod 644 {} \;

# 只有 uploads 可写
chown -R www-data:www-data /var/www/html/uploads
chmod 755 /var/www/html/uploads
```

**flag 文件**：如果判分不要求从 Web 读，就把它放到 Web 用户读不到的地方，并且在 php.ini 里
`open_basedir` 排除掉。这样即使被打穿，`cat /flag` 也拿不到（要结合 `disable_functions`）。

### 5.5 nginx / apache 通用加固

```nginx
# 拦截路径穿越
if ($request_uri ~* "(\.\.|%2e%2e|%252e)") { return 403; }

# 禁止访问敏感文件
location ~ /\.(git|svn|env|user\.ini|htaccess) { deny all; }
location ~* \.(sql|bak|zip|tar\.gz|log|old|swp)$ { deny all; }

# 限制上传体积
client_max_body_size 2m;
```

```apache
# 关掉目录列表和敏感文件
Options -Indexes
<FilesMatch "\.(sql|bak|zip|tar\.gz|log|old|swp|user\.ini)$">
    Require all denied
</FilesMatch>
```

---

## 六、已经被种马了怎么办（排查 + 清理）

上传点没修之前，对手大概率已经传了 webshell。**光删马没用，必须同时修上传点**，
否则下一轮又被种回来。

```bash
# 1) 找最近新增/修改的 PHP 文件 —— 最有效的一招
find /var/www/html -type f -name "*.php" -newermt '-6 hours' -ls

# 2) 找 webshell 特征
grep -rnE "eval\s*\(|assert\s*\(|base64_decode\s*\(|gzinflate\s*\(|\\\$_(POST|GET|REQUEST|COOKIE)\s*\[" \
    --include=*.php /var/www/html | head -50

# 3) 找"一句话"特征：短变量名 + 超全局变量 + 执行函数
grep -rnE "\\\$_\\w+\s*\[\s*['\"][a-zA-Z0-9_]{1,5}['\"]\s*\]\s*\)" --include=*.php /var/www/html

# 4) 找被改过的正常文件（对手可能直接改你的 index.php 加后门）
diff -r /root/www.orig /var/www/html | head -100

# 5) 看 web 日志里的 POST / 上传行为
grep -E "POST .*\.(php|phtml)" /var/log/nginx/access.log | tail -50
```

清理顺序：

```
① 先把上传点/包含点修死 → ② 再删马 → ③ 恢复被改的正常文件 → ④ 改掉所有口令 → ⑤ 观察日志
```

顺序不能反：先删马后修洞，对手一秒就重新种回来。

---

## 七、多轮比赛 & 上线 checklist

Web 题同样可能每轮重置源码，所以修补要**幂等 + 定时**。

```bash
#!/bin/bash
# guard.sh —— 每 30 秒检查一次关键补丁是否还在
SRC=/var/www/html/vuln.php
MARK='FINFO_UPLOAD_V2'          # 在安全版代码里放一个标记注释

while true; do
    if ! grep -q "$MARK" "$SRC" 2>/dev/null; then
        cp /root/patch/vuln.php "$SRC"        # 用你的安全版本覆盖回去
        chown root:www-data "$SRC"
        chmod 644 "$SRC"
        systemctl reload php-fpm 2>/dev/null
        echo "$(date) 已重新打补丁" >> /root/guard.log
    fi
    sleep 30
done
```

```bash
# 或者 crontab
* * * * * /bin/bash /root/guard.sh > /dev/null 2>&1
```

**改完一定要做的 5 件事**

```bash
php -l /var/www/html/vuln.php                                  # 1. 语法
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1/      # 2. 正常访问 200
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1/admin.php  # 3. 其他页面也正常
# 4. 原 EXP 再打一遍 → 应该失败
systemctl reload php-fpm                                        # 5. 让 OPcache 重新加载
```

**上线前 checklist**

- [ ] 备份了 `/root/www.orig`
- [ ] 上传目录**已禁止解析脚本**（nginx/apache 配置层）
- [ ] 上传代码改成**白名单后缀 + 随机重命名**
- [ ] 每个漏洞点都用原 EXP 打过：**打不通**
- [ ] 正常页面 `curl` 还是 200，功能没坏
- [ ] `php -l` 全部通过，没有 500
- [ ] `display_errors = Off`（别把报错路径泄露给对手）
- [ ] 敏感文件（`phpinfo.php`、`.git`、备份包、`.user.ini`）已删/已拦
- [ ] 定时脚本已挂，防每轮重置
- [ ] 确认比赛规则允许改源码 / 改配置

---

## 附：常用一行命令

```bash
# 语法检查全站
find /var/www/html -name "*.php" -exec php -l {} \; 2>&1 | grep -v "No syntax errors"

# 快速找所有可疑执行函数
grep -rnE "\b(eval|assert|system|exec|shell_exec|passthru|popen|proc_open|create_function)\s*\(" --include=*.php /var/www/html

# 找所有用户输入入口
grep -rnE "\\\$_(GET|POST|REQUEST|COOKIE|FILES|SERVER)" --include=*.php /var/www/html | wc -l

# 实时看有没有人在打你
tail -f /var/log/nginx/access.log | grep -E "\.(php|phtml)|\.\./|union|select"
```

---

*本文档面向 AWD 攻防场景，请在获得授权的比赛 / 靶场环境中使用。*
