靶机：Charon
作者：倒春寒 (QQ: 2455737890)
靶机ID: 840
系统：Linux
难度：Easy
测试：群主
# user
扫描一下端口
```bash
PORT     STATE SERVICE
22/tcp   open  ssh
8080/tcp open  http-proxy
```
开幕雷击，一大堆日志
丢给ai，懒得看
服务是`crewdesk-assistant 1.4.2 (bundle 2026.11-offline)`
输出了环境变量，这个是4096的登录认证密码
```
ASSISTANT_SERVER_USER=assistant
ASSISTANT_SERVER_PASSWORD=qriRdligFy9ikHFmGY
auth: basic ASSISTANT_SERVER_USER / ASSISTANT_SERVER_PASSWORD
```
4096的服务上面的路由包括
- `GET /healthz`
- `GET /api/info`
- **`POST /api/shell`** ← 提交 shell 命令
- **`GET /api/shell/<id>/output`** ← 取命令输出
出现了三次model端点失败的日志，连接不上
只有sandbox的8080端口开放

查看一下接受到的包，有一个post包，返回了token值和tenant值
```json
{"token": "TWHwiTG1czSJa2LfwFRQ4sXpZJJYViuD", "tenant": "guest-2f1475ee"}
```
对外开放的只有8080的端口，剩下的8000端口应该是错误的，所以应该是想办法找到内网的4096端口的访问办法
看到前面assistant_server直接开始猜，是assistant进行的服务转发
直接尝试拼接一下路径，直接/assistant/api/info尝试
返回值如下
```json
{"error":"authentication required"}
```
等会，重新看一下刚才的/assistant的报错
```json
{"error": "not found"}
```
两个格式不一样，多了一个空格
说明确实进入了第二个服务，应该是存在代理的
