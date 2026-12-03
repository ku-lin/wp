---
aliases:
  - "/knowledge/class/1_2025moe/%E5%8A%A8%E6%80%81/00-%E5%85%A5%E9%97%A8%E6%8C%87%E5%8C%97-hellopwn/"
---
# [0] 二进制漏洞审计入门指北 —— hellopwn

> 这是整套 pwn 的开胃菜。它的目的不是「难」，而是让你把 **pwn 的完整流程**走一遍：
> 读二进制逻辑 → 找到程序要什么 → 构造输入 → 和程序交互 → 拿到 shell。
> 题目附了 `pwn_tutorial.pdf`，建议先过一遍再看本文。

## 1. 附件与保护

```
hellopwn.zip  →  pwn  (ELF 64-bit, 动态链接)
                  image.txt  (一张 ASCII 像素画，程序启动时打印)
```

| 保护 | 状态 |
|---|---|
| Arch | amd64 |
| PIE | 开启（DYN） |
| Canary | 开启 |
| NX | 开启 |
| RELRO | Full |

**PIE + Canary 全开，但没有栈溢出**——所以好消息是：这题跟内存破坏无关，纯粹是「看懂逻辑」。

## 2. 逆向分析

### 2.1 有哪些函数

```bash
nm ./pwn | grep -E ' [Tt] ' | grep -viE '_|plt'
```

```
0000000000001a43 T bypass          ← 第二关的校验函数
0000000000001ad2 T backdoor        ← 后门，通关后调用
0000000000001b8a T main
00000000000013c9 T get_abs_path
00000000000018a1 T get_pokemon_name
00000000000019b7 T print_desc
000000000000175e T print_image
```

`backdoor` 这个名字基本把答案写脸上了：**只要走到它就能拿 shell**。所以题目就是「过两关」。

### 2.2 main 的流程

`objdump -d --no-show-raw-insn -M intel ./pwn | sed -n '/<main>:/,/^$/p'`，去掉 `setvbuf` 那三行清理后：

```asm
1bff:  puts("Guess who am i!")
1c0e:  print_desc()                     ; 内部 print_image(buf, "image.txt") 打印那张画
1c18:  puts("Before u answer me,solve some bypass function!")
1c27:  puts("First,you need to tell me the password.")
1c36:  lea rax,[rbp-0x74]
1c3d:  lea rax,"%d"
1c4c:  call scanf                       ; 读一个 int 到 [rbp-0x74]
1c51:  mov edx,[rbp-0x74]
1c54:  mov eax,[0x4010]                 ; 全局变量 passwd
1c5a:  cmp edx,eax
1c5c:  je  1c77
1c5e:  puts("Maybe you should recall what the password is!")
1c72:  exit(1)                          ; 口令错就直接退
1c77:  puts("Right!Then,give the answer.")
1c86:  lea rax,[rbp-0x70]
1c97:  call read                        ; read(0, rbp-0x70, 0x64)
1c9c:  lea rax,[rbp-0x70]
1ca3:  call bypass                      ; 把刚读的 100 字节交给 bypass 校验
1ca8:  test eax,eax
1caa:  jne 1cc5                         ; 返回非 0 → 结束
1cac:  puts("You are right!Now i give u what u want!")
1cc0:  call backdoor                    ; 返回 0 → 进后门
```

两关：

1. **口令**：`scanf("%d")` 输入必须等于全局 `passwd`。
2. **answer**：`read(0, buf, 0x64)` 读 100 字节，交给 `bypass()` 检查，返回 0 才放行。

### 2.3 第一关：passwd 是多少

`passwd` 在 `.data` 段的 `0x4010`，是个**静态初始化的全局变量**，直接看数据段：

```bash
objdump -s -j .data ./pwn
```

```
 4000 00000000 00000000 08400000 00000000  .........@......
 4010 4fbf0100                             O...
```

`0x4010` 处 4 字节是 `4f bf 01 00`，小端序 = `0x0001bf4f` = **114511**。

> 这类「硬编码口令」的题不需要动态调试，`objdump -s` 就能看穿。
> 如果它是运行时生成的（比如从 `/dev/urandom` 读），就得靠 `gdb` 断点看内存了——
> 后面 `ez_u64` 那题正好是那种情况。

### 2.4 第二关：bypass 要什么

```asm
1a62:  cmp QWORD PTR [rbp-0x18],0x0    ; p == NULL ?
1a67:  jne 1a70
1a69:  mov eax,0x0                      ; NULL 直接放行（这里用不上）
1a70:  mov rax,[rbp-0x18]               ; rax = p
1a74:  mov eax,[rax]                    ; eax = *(int*)p     ← 取前 4 字节
1a79:  mov eax,[rbp-0xc]
1a7c:  cmp eax,0xdeadbeef
1a81:  jne 1aa1                         ; 不等于 0xdeadbeef → 失败
1a83:  mov rax,[rbp-0x18]
1a87:  add rax,0x4                      ; rax = p + 4
1a8b:  lea rdx,"shuijiangui"            ; 0x2066
1a98:  call strcmp
1a9d:  test eax,eax
1a9f:  je  1ab7                         ; 相等 → return 0
1aa1:  puts("Something wrong")          ; 失败
1ab5:  mov eax,0x1
```

翻译成 C 就是：

```c
int bypass(char *p) {
    if (p == NULL) return 0;
    if (*(int *)p != 0xdeadbeef) { puts("Something wrong"); return 1; }
    if (strcmp(p + 4, "shuijiangui") != 0) { puts("Something wrong"); return 1; }
    return 0;    // 只有两个条件都满足才返回 0
}
```

要的字节流非常明确：

```
偏移 0  .. 3 :  ef be ad de      (0xdeadbeef 的小端序)
偏移 4  ..14 :  "shuijiangui"    (11 个字符 + '\0')
```

`"shuijiangui"` 在 `.rodata` 的 `0x2066`，可以直接核对：

```bash
objdump -s -j .rodata ./pwn | sed -n '/2060/,/2070/p'
```
```
 2060 652e7478 74007368 75696a69 616e6775  e.txt.shuijiangu
 2070 6900536f 6d657468 696e672077 726f6e  i.Something wron
```

（`0x2060` 是 `image.txt` 的尾巴，`0x2066` 起是 `shuijiangui\0`）

> ⚠️ 这里用的是 `strcmp`，所以**必须带 `\0` 结尾**。
> 如果写成 `p32(0xdeadbeef) + b'shuijiangui'` 后面恰好跟着别的字节，`strcmp` 会继续比下去而失败。
> 显式加 `\x00` 最稳。

### 2.5 整体的输入时序

很多新手卡在「我发的数据顺序不对」。实际交互是这样：

```
程序: Guess who am i!
程序: [打印那张 ASCII 画]
程序: Before u answer me,solve some bypass function!
程序: First,you need to tell me the password.
      ↓ 这里等 scanf("%d")
我们: 114511
程序: Right!Then,give the answer.
      ↓ 这里等 read(0, buf, 0x64)
我们: \xef\xbe\xad\xde + shuijiangui\0
程序: You are right!Now i give u what u want!
      ↓ 进 backdoor，拿到 shell
```

## 3. 利用

没有任何地址计算、没有溢出——照着逻辑把字节摆对就行。

```python
#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""[0] 二进制漏洞审计入门指北 / hellopwn"""
from pwn import *
context(arch='amd64', os='linux', log_level='info')
D = '/home/kali/moe/0 二进制漏洞审计入门指北/hellopwn'

def start():
    return remote(sys.argv[1], int(sys.argv[2])) if args.REMOTE else process(D + '/pwn', cwd=D)

io = start()

# 第一关：scanf("%d") 读口令，与全局 passwd(0x4010) = 0x1bf4f = 114511 比较
io.sendlineafter(b'tell me the password.', b'114511')

# 第二关：read(0, rbp-0x70, 0x64) 之后交给 bypass()
#   要求 *(int*)buf == 0xdeadbeef 且 strcmp(buf+4, "shuijiangui") == 0
io.sendafter(b'give the answer.', p32(0xdeadbeef) + b'shuijiangui\x00')

# 已经拿到 shell，直接读 flag
io.sendline(b'echo PWNED; cat flag 2>/dev/null; cat /flag 2>/dev/null')
print(io.recvall(timeout=3).decode(errors='replace'))
```

要点说明：

- `sendlineafter(b'tell me the password.', b'114511')`：`scanf("%d")` 不关心换行，`sendline` 更省事。
- `sendafter(b'give the answer.', ...)`：`read` 读多少算多少，**不要加换行**，
  否则 `\n` 会插在 `shuijiangui` 之后、`\0` 之前，`strcmp` 就比不过了。
- `p32(0xdeadbeef)` = `b'\xef\xbe\xad\xde'`，正好对上 `cmp eax,0xdeadbeef`。

### 实测结果

```
You are right!Now i give u what u want!
moectf{local_test_flag_2025}
```

## 4. GDB 调试命令

这题没有内存破坏，调试的目的主要是**确认 passwd 的值**和**验证 bypass 的入参**。

### 4.1 看全局变量 passwd

```bash
gdb -q ./pwn
```

```gdb
# 方式一：静态看，不用跑
x/4xb 0x4010                  # 但 PIE 开着，0x4010 是文件里的偏移，不是运行地址

# 方式二：跑起来看（推荐，PIE 下必须用符号或算基址）
starti
vmmap                         # pwndbg：看映射，找 pwn 的加载基址
p &passwd                     # 符号还在（没 strip），gdb 自己算好地址
x/1xw &passwd                 # 打印 4 字节 → 应为 0x1bf4f
p/d *(int*)&passwd            # 十进制 → 114511
```

> 因为二进制 **not stripped**，`p &passwd` / `p/x *(int*)&passwd` 直接可用，不用手算基址。

### 4.2 在两个关键点下断

```gdb
b *main+0x72          # 或直接 b *(main+0x72)，停在 scanf 之后的口令比较处
b bypass              # 停在第二关校验入口
r                     # 运行
```

停在 `bypass` 时，看它拿到的指针和内容：

```gdb
info registers rdi           # rdi = 传给 bypass 的参数（指向我们输入的数据）
x/16xb $rdi                  # 应为 ef be ad de 73 68 75 69 6a 69 61 6e 67 75 69 00
x/s $rdi+4                   # 应输出 "shuijiangui" —— 验证 strcmp 的第二参数
x/1xw $rdi                   # 应输出 0xdeadbeef
```

如果 `x/1xw $rdi` 出来不是 `0xdeadbeef`，就是第一段 `p32` 摆错了；
如果 `x/s $rdi+4` 不是 `"shuijiangui"`，多半是中间插了 `\n`。

### 4.3 跟着走完两个条件

```gdb
ni                            # 单步往下
si                            # 进 strcmp 看比较过程（可选）
finish                        # 从当前函数返回，看 eax（返回值）
p $eax                        # 0 = 放行，1 = 失败
```

### 4.4 pwntools 一键挂 gdb（最实用）

在 exp 里加两行：

```python
io = start()
gdb.attach(io, gdbscript='''
b bypass
c
''')
pause()          # 让 exp 停住，等你在 gdb 里操作完按回车
```

`gdb.attach` 会自动起一个终端跑 gdb 并 attach 到目标进程；`pause()` 是给**你**留的操作时间，
看完按回车 exp 才继续。这是做题时最常用的姿势。

### 4.5 常用 pwndbg 命令速查

| 命令 | 作用 |
|---|---|
| `checksec` | 看 PIE/Canary/NX/RELRO |
| `vmmap` | 看内存映射（找 PIE 基址、libc 基址） |
| `telescope $rsp 20` / `stack 20` | 以「指针 + 指向内容」的形式看栈，找返回地址特别直观 |
| `x/20gx $rsp` | 原始十六进制看栈 |
| `info registers` | 看所有寄存器 |
| `p/x $rbp-0x70` | 算缓冲区地址 |
| `canary` | 直接打印当前线程的 canary 值 |
| `got` / `plt` | 列 GOT/PLT，找可达函数 |
| `search "/bin/sh"` | 在内存里搜字符串 |

> 这题用不上 canary/got，但后面几题会反复用到，先记住名字。
