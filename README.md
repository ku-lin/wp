# ku-lin 的知识博客

Hugo + PaperMod 静态站点，主要整理 CTF、安全和取证学习笔记。发布地址：https://ku-lin.github.io/wp/ 。

## 内容与路径

日常只编辑 `D:\wp` 中的 Obsidian 笔记。默认路径固定如下，网站仓库自身可以放在任意位置：

| 来源 | 同步到仓库 |
| --- | --- |
| `D:\wp\ctf` 中的 Markdown | `content/knowledge` |
| `D:\wp\ctf\assets\img` | `static/knowledge-assets` |
| `D:\wp\assets\img\ctf` | `static/img` |

这些目标目录是自动生成的镜像，直接修改会在下次同步时被覆盖。同步先准备完整副本，再替换目标；发布副本失败会尝试恢复旧目录。缺少笔记源或源目录为空时会停止，保留现有内容。

博客只发布 `D:\wp\ctf` 下的六个一级文件夹：`CTF`、`渗透`、`取证`、`工具`、`大数据`、`AWDP`。白名单在 `data/publish-roots.json`；其他文件夹和 `D:\wp` 根目录笔记保留原样，不进入博客。二级按方向（如 Pwn、Web、服务器）划分，三级按题库、比赛、基础等用途划分。工具按使用领域分类，三级保留手册、Kali、Windows 等版本来源，避免不同版本相互覆盖。

`scripts/Organize-Vault.py` 是一次性迁移工具，默认只预览，`--apply` 才移动文件；迁移前在仓库上级 `.audit/taxonomy-*` 备份全部 Markdown 和映射清单。`data/notealiases.json` 用于为迁移文章生成旧链接跳转。

语雀导入脚本和导入缓存已移除。笔记正文中的历史来源链接和仍在使用的图片会保留。

## 构建与预览

在仓库目录执行，支持 Windows PowerShell 5.1：

```powershell
# 同步 D:\wp、更新图片映射及日期，然后构建 public/
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\Build-Site.ps1

# 同步后启动预览：http://localhost:1420/wp/
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\Build-Site.ps1 -Serve

# 不访问 D:，只构建仓库已经保存的内容，适合 CI 或其他电脑
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\Build-Site.ps1 -SkipSync
```

Hugo 优先使用仓库上级的 `tools/hugo/hugo.exe`，也可安装到 PATH。主题在 `themes/PaperMod` 子模块；首次克隆需要 `git submodule update --init --recursive`。

仓库上级的 `update-blog.bat` 会执行完整构建，并提交和推送修改；只想预览时使用上面的 PowerShell 命令。GitHub Pages 使用仓库内的笔记快照，不读取本机 D:。

## 页面维护

- `data/topics.yaml`：首页分类显示名称。
- `layouts/index.html`：首页；`layouts/knowledge/section.html`：目录及筛选。
- `assets/js/fastsearch.js`：全文搜索，支持 `search/?q=关键词` 分享链接及键盘操作。
- `assets/css/extended/zzz-usability.css`：首页、搜索及移动端阅读样式。
- `scripts/New-WikiMap.ps1`：解析 Obsidian 图片嵌入，递归查找两个图片目录；同名冲突需要在笔记中写明相对路径。

缺失图片的名称记录在 `data/wikimap-missing.json`，应在源笔记库补齐后重新构建。

同步安全检查：`powershell -NoProfile -ExecutionPolicy Bypass -File scripts\tests\Sync-Vault.Tests.ps1`，覆盖缺失/空源保护、镜像替换、图片复制和发布失败恢复。
