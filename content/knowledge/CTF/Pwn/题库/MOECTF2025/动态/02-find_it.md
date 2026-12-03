---
aliases:
  - "/knowledge/class/1_2025moe/%E5%8A%A8%E6%80%81/02-find_it/"
---
# [1] find it —— 文件描述符（fd）是什么

> 这题的「漏洞」是逻辑上的：程序把自己的 stdout 藏了起来，逼你搞懂 **fd 是怎么分配的**。
> 学会这一题，以后 `dup2`、`fcntl`、重定向类的题都不慌。

## 1. 附件与保护

```
find_it.zip  →  pwn  (ELF 64-bit, 动态链接)
```

| 保护 | 状态 |
|---|---|
| Arch | amd64 |
| PIE | 开启（DYN） |
| Canary | 开启 |
| NX | 开启 |
| RELRO | Full |

没有内存破坏点，纯逻辑题。

## 2. 前置知识：fd 分配规则

Linux 里「一切皆文件」，每个打开的文件/管道/socket 都由一个**非负整数**代表，叫文件描述符（fd）。

**进程刚起来时，前三个 fd 是固定占用的：**

| fd | 含义 | 常量 |
|---|---|---|
| 0 | 标准输入 | `STDIN_FILENO` |
| 1 | 标准输出 | `STDOUT_FILENO` |
| 2 | 标准错误 | `STDERR_FILENO` |

**核心规则：`open()` / `dup()` 每次都会返回「当前最小的空闲 fd」。**

这一条是本题的全部。举个例子：

```c
// 初始状态：0,1,2 被占
int fd1 = open("./flag", 0);   // → 返回 3
close(1);                       // 1 空出来了
int fd2 = open("./flag", 0);   // → 返回 1（因为 1 是最小的空闲 fd）
```

## 3. 逆向分析

```asm
0000000000001270 <main>:
  128b:  call init                        ; setvbuf 之类
  1295:  mov edi,0x1
  129a:  call dup                         ; ★ dup(1) → 返回 3（stdout 的副本）
  129f:  mov ecx,eax                      ; ecx = 3
  12a1:  mov edx,0x2f
  12a6:  lea rax,"I've hidden the fd of stdout. Can you find it?\n"
  12b2:  call write                       ; write(3, 提示, 0x2f)   ← 用备份的 fd 输出
  12b7:  mov edi,0x1
  12bc:  call close                       ; ★ close(1) —— 真正的 stdout 被关了
  12c1:  lea rax,[0x4060]                 ; fd1
  12cb:  lea rax,"%d"
  12da:  call scanf                       ; ★ 问："stdout 在哪个 fd？"
  12df:  mov eax,[0x4060]                 ; 读回 fd1
  12e5:  mov edx,0x2a
  12ea:  lea rcx,"You are right.What would you like to see?"
  12f6:  call write                       ; write(fd1, 提示, 0x2a)
  12fb:  lea rax,[rbp-0x30]
  130c:  call scanf                       ; ★ scanf("%s", buf) 文件名
  1316:  lea rax,[rbp-0x30]
  1327:  call open                        ; ★ open(文件名, 0) → 返回 1（1 空着！）
  132c:  mov eax,[0x4060]
  1332:  mov edx,0x10
  1337:  lea rcx,"What is its fd?"
  1343:  call write                       ; write(fd1, 提示, 0x10)
  1348:  lea rax,[0x4064]                 ; fd2
  1361:  call scanf                       ; ★ 问："用哪个 fd 读？"
  1366:  mov eax,[0x4064]
  136c:  mov edx,0x50
  1371:  lea rcx,[0x4080]                 ; buf
  137d:  call read                        ; read(fd2, buf, 0x50)
  1382:  mov eax,[0x4060]
  1388:  mov edx,0x50
  1399:  call write                       ; write(fd1, buf, 0x50)  ← 打印内容
```

### 3.1 三个问题，三个答案

程序一共问你三次：

**问题一：「stdout 现在在哪个 fd？」**

`dup(1)` 把 stdout 复制了一份，返回 3（因为 0、1、2 都占着，最小空闲是 3）。
然后 `close(1)` 关掉原来的 1。

所以 stdout「本人」已经关了，但**它的副本还在 fd 3 上**——后面所有输出都走 `write(3, ...)`。
答案是 **3**。

> 注意：如果答 1，程序会 `write(1, ...)` —— 而 1 已经被 close 了，什么都不输出，你就「看不见」了。
> 有些版本答错会直接 `close(fd1)` 让你卡死。

**问题二：「想看什么文件？」**

`scanf("%s", buf)` 读路径，然后 `open(path, 0)`。
此刻 fd 1 是**空闲的**（刚被 close），所以 `open` 返回的就是 **1**。

所以读的其实是 `flag`。填 `./flag`（题目 cwd 是 `/home/kct/flag` 所在目录）。

**问题三：「用哪个 fd 读？」**

flag 落在 fd 1 上（上一步的答案），所以填 **1**。
接着 `read(1, buf, 0x50)` 把 flag 读进 `buf`，再 `write(3, buf, 0x50)` 打到真正的终端。

### 3.2 全局变量位置

```bash
nm ./pwn | grep -E 'fd1|fd2|buf'
```
```
0000000000004060 b fd1
0000000000004064 b fd2
0000000000004080 b buf
```

- `fd1`（0x4060）：第一次的回答，也是后续所有输出的 fd（应该填 3）
- `fd2`（0x4064）：第三次的回答（应该填 1）
- `buf`（0x4080）：读文件内容的缓冲区

## 4. 利用

```python
#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""[1] find it —— fd 分配规则"""
from pwn import *
context(arch='amd64', os='linux', log_level='info')
D = '/home/kali/moe/1 find it/find_it'

def start():
    return remote(sys.argv[1], int(sys.argv[2])) if args.REMOTE else process(D + '/pwn', cwd=D)

io = start()

io.sendlineafter(b'find it?', b'3')      # ① stdout 的副本在 fd 3（不是 1！1 已被 close）
io.sendlineafter(b'', b'./flag')          # ② 想看 /home/ctf/flag
io.sendline(b'1')                         # ③ open 复用了刚空出来的 fd 1

print(io.recvall(timeout=3).decode(errors='replace'))
```

三次回答的推理链：

```
初始: 0=stdin 1=stdout 2=stderr
      ↓ dup(1)          → 最小空闲 3，fd3 = stdout 副本
      ↓ close(1)        → fd1 空闲
Q1: stdout 在哪？        → 3
      ↓ open("./flag")  → 最小空闲 1，flag 在 fd1
Q2: 想看什么？           → ./flag
Q3: 用哪个 fd 读？       → 1
      ↓ read(1, buf) → write(3, buf)
```

### 实测结果

```
You are right.What would you like to see?
What is its fd?
moectf{local_test_flag_2025}
```

第二个 `sendlineafter(b'', ...)` 用空串当锚点是有意的——程序在 `write(fd1, "You are right...")` 之后
直接等 `scanf("%s")`，没有额外的提示符，用 `b''` 表示「不再等待，直接发」。

## 5. GDB 调试命令

这题调试的核心是**盯着 fd 表**和**验证每次回答被写到了哪个全局变量**。

### 5.1 断在 dup / close 之后，看 fd 状态

```bash
gdb -q ./pwn
```

```gdb
b *main+0x35        # dup(1) 之后
b *main+0x4c        # close(1) 之后
r
```

停在第一处：

```gdb
p/d $eax            # dup 的返回值 → 应该是 3
```

停在第二处（close 之后），用 `/proc` 直接看这个进程的 fd 表——**这是最直观的办法**：

```gdb
p getpid()          # 先拿 pid
!ls -l /proc/<pid>/fd
```

输出大概长这样：

```
lr-x------ 1 kali kali 64 ... 0 -> /dev/pts/3      (stdin)
lrwx------ 1 kali kali 64 ... 3 -> /dev/pts/3      (stdout 的副本)
lrwx------ 1 kali kali 64 ... 2 -> /dev/pts/3      (stderr)
```

> 注意 **1 已经不在了**——这就是 close(1) 的效果，也是为什么答案是 3 而不是 1。

### 5.2 open 之后再看一次

```gdb
b *main+0xb7        # open 返回之后
c
p/d $eax            # open 的返回值 → 应该是 1
!ls -l /proc/<pid>/fd
```

此时 `/proc/<pid>/fd/1` 就会指向 `flag` 文件了：

```
lrwx------ ... 1 -> /home/kali/moe/1 find it/find_it/flag
```

### 5.3 验证全局变量确实被写对

```gdb
x/1dw &fd1          # 应为 3
x/1dw &fd2          # 应为 1
x/s &buf            # 读完之后，应该是 flag 内容
```

### 5.4 在 read/write 处停下来看参数

```gdb
b read
b write
c
info registers rdi rsi rdx     # rdi=fd, rsi=buf, rdx=len
x/s $rsi                       # write 时这里是 "You are right..." 或 flag 内容
```

如果 `write` 的 `rdi` 是 1 而不是 3，你就会发现「程序不输出任何东西」——这正是答错 Q1 的症状。

### 5.5 pwntools 挂 gdb

```python
io = start()
io.sendlineafter(b'find it?', b'3')
gdb.attach(io, gdbscript='''
b *main+0xb7
c
''')
pause()
io.sendlineafter(b'', b'./flag')
io.sendline(b'1')
```

在 gdb 里 `p/d $eax` 确认 open 返回 1，然后 `!ls -l /proc/$pid/fd` 看挂载。

### 5.6 命令速查

| 命令 | 作用 |
|---|---|
| `p/d $eax` | 看函数返回值（dup/open 的 fd 号） |
| `!ls -l /proc/<pid>/fd` | ★ 直接列进程 fd 表，本题神器 |
| `x/1dw &fd1` | 看全局变量 |
| `x/s &buf` | 按字符串看缓冲区 |
| `b read` / `b write` | 截系统调用入口，看 rdi/rsi/rdx |
| `catch syscall openat` | 也可以捕获 open 类系统调用 |

> 小技巧：`!` 开头是 gdb 里执行 shell 命令。配合 `p getpid()` 就能随时看 `/proc`，
> 比记 fd 号靠谱得多。
