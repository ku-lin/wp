---
aliases:
  - "/knowledge/00-handbook/09-awd/awd-pwn-%E6%94%B9%E9%A2%98%E9%80%9F%E6%88%90/"
---
# AWD Pwn 改题速成（简版）

> 只讲**一条流程**：怎么找到要改的代码 → 怎么确定函数位置 → 怎么替换函数参数 / 替换函数本身。
> 后面附加：栈溢出、格式化字符串、堆溢出 分别怎么修。
>
> 全程只用 `pwntools` 一个库。全文核心就一句话：
>
> **找到地址 → 用等长的新字节覆盖 → `save()` → 重启服务。**

---

## 一、唯一要掌握的流程（4 步）

```
┌─────────────┐   ┌─────────────┐   ┌─────────────┐   ┌─────────────┐
│ 1. 找到要改  │ → │ 2. 拿到地址  │ → │ 3. 决定改什么│ → │ 4. 写回验证  │
│    的那行    │   │  (vaddr)    │   │ 参数/函数/删 │   │ save+重启    │
└─────────────┘   └─────────────┘   └─────────────┘   └─────────────┘
```

### 第 1 步：找到要改的那一行

用 IDA 打开题目二进制：

1. 按 `F5` 看伪代码，找到出问题的那句，比如：

```c
char buf[0x20];          // ← 缓冲区只有 0x20
read(0, buf, 0x400);     // ← 却让读 0x400  → 溢出点
```

2. 在伪代码那一行上**按空格 / Tab**（IDA 里叫"图形视图 ↔ 文本视图"，Ghidra 里是左右联动），
   或者双击函数名，跳到**汇编窗口**。
3. 汇编窗口左边那一列十六进制数字（例如 `00000000004011A9`）**就是你要的地址**。
   它叫 **vaddr（虚拟地址）**，pwntools 的 `write()` 要的就是它。

```asm
.text:00000000004011A9    BF 3C 00 00 00       mov     edi, 3Ch        ; ← 这一行的地址是 0x4011A9
.text:00000000004011AE    E8 A7 FE FF FF       call    alarm
```

> **小抄**：`mov edi, 3Ch` 里的 `BF` 就是这条指令的机器码开头。
> 你不需要背机器码，用 `asm()` 让 Python 帮你生成（见第 3 步）。

**如果 IDA 反编译不出来**（去符号/加壳/静态链接），用两个替代手段：

```bash
objdump -d -M intel ./pwn | less      # 看汇编
strings -tx ./pwn | grep -i flag      # 按字符串找，-tx 会给出文件偏移
```

### 第 2 步：确定函数位置（拿地址的三种情况）

| 你想改的东西 | 你要的地址 | 怎么拿（一句代码） |
|---|---|---|
| **库函数**（`alarm` / `system` / `read`…） | 它的 **PLT 桩**地址 | `elf.plt['system']` |
| **库函数被调用的那一处** | 调用指令的 vaddr | 用 capstone 扫（下面有函数） |
| **程序自己的函数**（`vuln` / `edit` / `add`…） | 函数 vaddr | `elf.sym['vuln']` |
| **某个字符串**（`/bin/sh`、`/flag`、`admin`） | 字符串 vaddr | `list(elf.search(b'/bin/sh\x00'))` |
| **某个数值**（长度、上限、magic） | 含该立即数的指令 vaddr | `list(elf.search(asm('mov edx, 0x400')))` |

**先跑这一句，把所有有用地址打印出来：**

```python
from pwn import *

elf = ELF('./pwn', checksec=False)      # checksec=False 防止没装 checksec 报错
context.clear(arch=elf.arch)            # 让 asm() 知道是 32 位还是 64 位

print('架构      :', elf.arch, elf.bits, 'PIE' if elf.pie else 'No-PIE')
print('入口      :', hex(elf.entry))
print('PLT       :', {k: hex(v) for k, v in elf.plt.items()})
print('自有函数  :', {k: hex(v) for k, v in elf.sym.items() if k in ('main', 'vuln', 'edit', 'add', 'show', 'delete')})
print('/bin/sh   :', [hex(a) for a in elf.search(b'/bin/sh\x00')])
print('/flag     :', [hex(a) for a in elf.search(b'/flag')])
```

**在 IDA 里抄地址抄不准、或者题目有很多版本时，用这个函数自动找调用点：**

```python
from pwn import *
from capstone import Cs, CS_ARCH_X86, CS_MODE_64, CS_MODE_32

def symaddr(elf, name):
    """PLT 优先，其次符号表；找不到返回 None"""
    if name in elf.plt:
        return elf.plt[name]
    if name in elf.sym:
        return elf.sym[name]
    return None

def where_called(path, funcname):
    """列出所有 call <funcname> 的地址"""
    elf = ELF(path, checksec=False)
    tgt = symaddr(elf, funcname)
    if tgt is None:
        print(f'[!] 找不到 {funcname}（可能是静态链接）')
        return elf, []

    md = Cs(CS_ARCH_X86, CS_MODE_64 if elf.bits == 64 else CS_MODE_32)
    sec = elf.get_section_by_name('.text')
    code = elf.read(sec.header.sh_addr, sec.header.sh_size)

    hits = []
    for insn in md.disasm(code, sec.header.sh_addr):
        if insn.mnemonic == 'call' and insn.op_str.startswith('0x'):
            if int(insn.op_str, 16) == tgt:
                hits.append((insn.address, insn.size))
    for a, s in hits:
        print(f'{funcname:10s} 被调用 @ {hex(a)}  (指令长度 {s})')
    return elf, hits

elf, hits = where_called('./pwn', 'read')
```

**静态链接的题**（`elf.plt` 是空的）就用 **字节特征搜**：

```python
from pwn import *
elf = ELF('./pwn', checksec=False)
context.clear(arch=elf.arch)

# alarm(60) 的特征：mov edi, 0x3c
for a in elf.search(asm('mov edi, 0x3c')):
    print('alarm(60) 的参数在', hex(a))
```

### 第 3 步：决定改什么（就三种改法）

| 改法 | 适用场景 | 做法 | 长度变化 | 难度 |
|---|---|---|---|---|
| **A. 改参数** | 长度太大、上限太松、magic 不对 | 换掉 `mov reg, imm` 里的立即数 | 等长 | ★ |
| **B. 改判断** | 校验可以被绕过 | 改 `jcc` 1 个字节，反转跳转方向 | 等长 | ★ |
| **C. 改函数** | 这个函数不该生效 | ① 把 PLT 桩改成 `xor eax,eax; ret`<br>② 把 `call` 的 5 字节改成 NOP<br>③ 把 `call printf` 改成 `call puts` | 等长 | ★★ |

**A. 改参数**——从 IDA 抄到 `mov edi, 3Ch`（十进制 60），改成想要的数：

```python
old = asm('mov edi, 0x3c')          # b'\xbf<\x00\x00\x00'
new = asm('mov edi, 0x7fffffff')
assert len(old) == len(new), '长度必须一样！'
for a in elf.search(old):
    elf.write(a, new)
```

**B. 改判断**——只改 1 个字节，最省事。常用对照表：

| 原指令 | 字节 | 改成 | 字节 | 效果 |
|---|---|---|---|---|
| `je`  | `74` | `jne` | `75` | 判断反转 |
| `jl`  | `7C` | `jge` | `7D` | 判断反转 |
| `jle` | `7E` | `jg`  | `7F` | 判断反转 |
| `jb`  | `72` | `jae` | `73` | 判断反转 |
| `jbe` | `76` | `ja`  | `77` | 判断反转 |
| `js`  | `78` | `jns` | `79` | 判断反转 |
| 任意 `jxx` | — | `jmp` | `EB`（短）/ `E9`（长） | **无条件跳，直接绕过整个检查** |

```python
# 例：0x401234 处是 jbe（长度没超就继续），改成 ja（长度没超就直接跳走）
elf.write(0x401234, b'\x77')
```

**C. 改函数**——三种招，从简单到复杂：

```python
# C-1：让整个函数失效（最狠最省事）——把 PLT 桩改成"立刻返回 0"
elf.write(elf.plt['system'], asm('xor eax, eax; ret'))

# C-2：只让某一处调用失效——把 call 的 5 字节全部 NOP 掉
for a, size in hits:
    elf.write(a, b'\x90' * size)          # 0x90 就是 nop

# C-3：换掉被调用的函数（等长重定向）——call 是 E8 + rel32，长度不变
#      把 call printf 改成 call puts（puts 不解析 %，天然免疫格式化字符串）
printf_plt = elf.plt['printf']
puts_plt   = elf.plt['puts']
for a, size in where_called('./pwn', 'printf')[1]:
    elf.write(a, asm(f'call {puts_plt:#x}', vma=a))   # vma= 非常关键！
```

> **`vma=` 是什么？**
> `call` / `jmp` 的机器码是"相对偏移"，它取决于**这条指令自己在哪里**。
> 不传 `vma=`，pwntools 会按 0 地址去算，算出来的偏移是错的。
> **凡是用 `asm()` 生成 `call`/`jmp`，都要带上 `vma=当前地址`。**

### 第 4 步：写回 + 验证

```python
elf.save('./pwn.new')       # 先存成新文件，别覆盖原件
```

```bash
# 权限必须对，否则服务起不来
chmod 755 ./pwn.new

# 看一眼确实改上了
cmp -l ./pwn ./pwn.new | head        # 列出所有被改的字节偏移

# 先备份，再替换，再重启
cp ./pwn ./pwn.orig
cp ./pwn.new ./pwn
systemctl restart pwn        # 或 service xinetd restart / pkill socat

# 最后必须真的连一次，确认服务活着
nc 127.0.0.1 9999
```

**四条铁律**

1. **长度必须相等。** 不够就用 `0x90`（nop）补齐：`new.ljust(old_len, b'\x90')`。
2. **一定要备份** `pwn.orig`，改崩了 10 秒回滚。
3. **改完必须本地连一次**。服务挂了每轮扣分，比被打还亏。
4. **每轮可能重置文件**，修补脚本要能重复执行（见第五节）。

---

## 二、一个完整例子（走完四步）

题目：`vuln()` 里有个栈溢出。

```c
void vuln() {
    char buf[0x20];
    alarm(60);
    read(0, buf, 0x400);      // 溢出
}
```

**① 找到要改的行** → IDA `F5` 定位到 `read`，切汇编视图：

```asm
.text:00000000004011A9    BF 3C 00 00 00    mov   edi, 3Ch
.text:00000000004011AE    E8 A7 FE FF FF    call  alarm
.text:00000000004011B3    BA 00 04 00 00    mov   edx, 400h     ; ← 读入长度，就是它
.text:00000000004011B8    48 89 C6          mov   rsi, rax
.text:00000000004011BB    E8 90 FE FF FF    call  read
```

**② 拿地址**：长度在 `0x4011B3`（`mov edx, 0x400`）。

**③ 决定改什么**：改参数，`0x400` → `0x20`。

**④ 写回验证**：

```python
from pwn import *
elf = ELF('./pwn', checksec=False)
context.clear(arch='amd64')

old = asm('mov edx, 0x400')          # ba 00 04 00 00
new = asm('mov edx, 0x20')           # ba 20 00 00 00
assert len(old) == len(new)

hit = list(elf.search(old))
print('找到', [hex(a) for a in hit])
for a in hit:
    elf.write(a, new)

elf.save('./pwn.new')
```

```bash
chmod 755 pwn.new && cmp -l pwn pwn.new
cp pwn pwn.orig && cp pwn.new pwn && systemctl restart pwn && nc 127.0.0.1 9999
```

**检查漏洞修没修好**：把原来的 EXP 再打一遍，打不通就说明修上了；
同时用正常输入跑一遍，确认功能没坏。

---

## 三、附加：三种漏洞怎么修

### 3.1 栈溢出

**根因**：读入长度 > 局部数组大小。

**修法（按推荐顺序）**

**① 改读入长度**（最直接，等长改立即数）

```python
context.clear(arch='amd64')          # 32 位题改成 'i386'

# 64 位：read(fd, buf, n) 的 n 在 rdx，常见形式有两种，都试一遍
for old, new in [
    (asm('mov edx, 0x400'), asm('mov edx, 0x20')),        # BA imm32
    (asm('mov rdx, 0x400'), asm('mov rdx, 0x20')),        # 48 C7 C2 imm32（7 字节）
    (asm('mov esi, 0x400'), asm('mov esi, 0x20')),        # 32 位 / 第 2 参
]:
    if len(old) != len(new):
        continue
    for a in elf.search(old):
        elf.write(a, new)
        print('改小读入长度 @', hex(a))
```

**② 把长度比较改严**（长度来自变量时用）

```asm
cmp   eax, 100h
jbe   ok          ; 76 xx —— 不超过 0x100 就放行
```

```python
# 关键技巧：只换指令末尾的立即数，opcode 原样保留 → 长度必然相等
old = asm('cmp eax, 0x100')        # 3d 00 01 00 00
new = old[:-4] + p32(0x40)         # 3d 40 00 00 00  → 上限从 0x100 压到 0x40
assert len(old) == len(new)

for a in elf.search(old):
    elf.write(a, new)
    print('上限改小 @', hex(a))

# 或者更省事：把 jbe 改成 ja  →  只要长度不是远小于 0x100 就直接跳走
elf.write(0x401253, b'\x77')
```

> `old[:-4] + p32(...)` 这个写法对 `mov`/`cmp`/`test` 全都适用，
> 不管 keystone 选的是 5 字节还是 6 字节编码。
> （`mov edx, imm32`、`mov rdx, imm32`、`cmp eax, imm32` 的立即数**都是 4 字节**，
> 所以一律用 `p32`；只有 `mov rax, imm64` 那种带 `movabs` 的才要 `p64`。）

**③ 改源头**：把 `read` 换成 `read` 但缓冲区变大——做不到（要改栈布局）。
所以栈溢出题**优先改长度**，改不了就改判断。

**④ 兜底：`LD_PRELOAD` 限制所有 read**（见第三节），一行代码搞定，不动二进制。

**注意**
- 改小长度可能把**正常功能**也改坏（比如正常报文就要 0x200 字节）→ 改完必须走一遍正常流程。
- 别忘了 `gets` / `strcpy` / `sprintf` 也是溢出源，思路一样：找目标调用点，换掉或 NOP 掉。

---

### 3.2 格式化字符串

**根因**：`printf(buf)` 少了 `"%s"`，用户输入被当格式串。

**修法**

**① 有源码**：直接改，一行的事。

```c
- printf(buf);
+ printf("%s", buf);
```

**② 无源码，改调用目标：`call printf` → `call puts`**

`puts` 不解析 `%`，把格式化字符串攻击直接废掉，而且**等长**（都是 `E8 rel32`，5 字节）。

```python
from pwn import *
elf = ELF('./pwn', checksec=False)
context.clear(arch=elf.arch)

if 'puts' not in elf.plt:
    print('[!] 程序没导入 puts，换别的方案（见下面 ③④）')
else:
    _, hits = where_called('./pwn', 'printf')
    for a, size in hits:
        if size != 5:
            continue
        # 生成 "call puts@plt"，vma= 必须传
        patch = asm('call %#x' % elf.plt['puts'], vma=a)
        assert len(patch) == size
        elf.write(a, patch)
        print('printf -> puts @', hex(a))
```

**代价**：`puts` 会自动补一个换行；如果原来有多个参数（`printf("%d", x)`），
输出会变成字面量 `%d` 加换行。**输出难看但服务不会崩**——AWD 里可接受。

**③ 如果调用的是 `__printf_chk`（开了 FORTIFY）**

它的参数是 `__printf_chk(flag, fmt, ...)`，字符串在 **rsi** 而不是 rdi，
直接换成 `puts` 会打印错误内容。这时用 `LD_PRELOAD` 最省事（见第三节）：

```c
int __printf_chk(int flag, const char *fmt, ...) {
    va_list ap; va_start(ap, fmt);
    int r = -1;
    if (!fmt || !strstr(fmt, "%n")) {
        extern int __vprintf_chk(int, const char *, __gnuc_va_list);
        r = __vprintf_chk(flag, fmt, ap);
    }
    va_end(ap);
    return r;
}
```

**④ 只屏蔽 `%n`（最稳，破坏性最小）**

格式化字符串要写内存必须靠 `%n`。只拦 `%n` 就废掉了攻击能力，
而 `%p`/`%s` 泄露虽然还在，但光泄露打不通题。
上面的 `LD_PRELOAD` 例子就是这么干的（`strstr(fmt, "%n")` 就返回 -1）。

> 为什么不直接把 `printf` 改成 `xor eax,eax; ret`？
> 可以（PLT 桩一改就完事），但**所有输出都没了**，
> 有些判分脚本会检查 banner，可能直接判服务异常。风险要自己权衡。

---

### 3.3 堆溢出

堆溢出**不是一个长度能修完的**，先看清楚是哪一类。

| 症状 | 根因 | 修法 |
|---|---|---|
| `read` / `memcpy` 长度大于分配大小 | 大小算错，或根本不检查 | **改小长度立即数**（同 3.1） |
| 下标越界（`chunk[idx]`） | 没检查 `idx` 上界 / 负数 | **改小 `cmp` 里的上限** 或 **反转 `jcc`** |
| off-by-one / off-by-null | size 计算少 1 | **把长度立即数减 1** |
| double free / UAF | 用完没置 NULL | **把 `call free` NOP 掉**（最有效） |
| 整数溢出导致 `malloc(负数)` | `size * count` 不检查 | **改小 `count` 上限**，或反转判断 |

**① 改下标上限**（等长，最常用）

```asm
mov   eax, [rbp+idx]
cmp   eax, 0Fh        ; 83 F8 0F  —— 上限 15
jbe   ok
```

```python
# 把上限从 15 改成 3（cmp eax, 0xf  ->  cmp eax, 0x3）
elf.write(addr_of_cmp, asm('cmp eax, 0xf')[:-1] + b'\x03')
```

> 更简单：连 `cmp` 都不改，直接把后面的 `jbe`（`76`）改成 `ja`（`77`），
> 让"看起来合法"的输入反而被踢出去 —— 攻击者就进不来了。

**② 禁用 `free`，直接消灭 double free / UAF**

`free` 返回 `void`，不会有人检查它的返回值，所以**改掉它几乎零副作用**：

```python
# 全局禁用（最狠）：把 free 的 PLT 桩改成立刻返回
elf.write(elf.plt['free'], asm('xor eax, eax; ret'))

# 或者只 NOP 掉出问题的那一处调用
for a, size in where_called('./pwn', 'free')[1]:
    elf.write(a, b'\x90' * size)
```

**代价**：内存只增不减，长时间跑可能 OOM。AWD 一局几小时、每题流量不大，
通常没问题；如果题目有循环分配（比如每轮 `add` 一次），要评估一下会不会爆。

**③ 改小分配大小 / 拷贝长度**

```python
# malloc(n) 的 n 在 rdi；memcpy(dst, src, n) 的 n 在 rdx
for old, new in [
    (asm('mov edi, 0x400'), asm('mov edi, 0x100')),
    (asm('mov edx, 0x400'), asm('mov edx, 0x100')),
]:
    for a in elf.search(old):
        elf.write(a, new)
        print('改小 @', hex(a))
```

**④ 兜底：`LD_PRELOAD` hook `malloc` / `free`**

给每个分配都加 guard 太复杂，实战里更常见的做法就是 ②：**只留 `malloc`，废掉 `free`**。

**注意**
- 堆溢出题的 struct 布局通常精心设计，**改错一个偏移会让整个功能崩**。
  改之前先在本地把题目完整玩一遍，搞清楚哪个字段是 size / 哪个是 fd。
- 优先改"用来做边界判断的那个数"，而不是改"用来分配的那个数"——
  分配改小了会导致正常功能失败，判断改严了只是挡住越界。

---

## 四、兜底方案：`LD_PRELOAD`（完全不动二进制）

前面所有"改不了"的情况（静态链接、`__printf_chk`、长度来自变量），
都可以用这个方案：写一个 `.so`，让服务启动时加载它，把库函数"劫持"掉。

```c
/* fix.c —— 编译：gcc -shared -fPIC -o fix.so fix.c -ldl */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include <unistd.h>
#include <dlfcn.h>

extern int __vprintf_chk(int, const char *, __gnuc_va_list);

/* ---- 1. 限制 read 长度：修栈溢出 ---- */
ssize_t read(int fd, void *buf, size_t n) {
    static ssize_t (*real)(int, void *, size_t);
    if (!real) real = dlsym(RTLD_NEXT, "read");
    if (n > 0x100) n = 0x100;
    return real(fd, buf, n);
}

/* ---- 2. 屏蔽 %n：修格式化字符串 ---- */
int printf(const char *fmt, ...) {
    if (fmt && strstr(fmt, "%n")) return -1;
    va_list ap; va_start(ap, fmt);
    int r = vprintf(fmt, ap);
    va_end(ap);
    return r;
}

int __printf_chk(int flag, const char *fmt, ...) {
    if (fmt && strstr(fmt, "%n")) return -1;
    va_list ap; va_start(ap, fmt);
    int r = __vprintf_chk(flag, fmt, ap);
    va_end(ap);
    return r;
}

/* ---- 3. 禁用 free：修堆溢出 / double free / UAF ---- */
void free(void *p) {
    (void)p;                 /* 只漏不还 */
}
```

```bash
gcc -shared -fPIC -o fix.so fix.c -ldl

# 本地先测
LD_PRELOAD=./fix.so ./pwn

# 挂到服务上：改启动脚本，xinetd 的 server 指向 run.sh
cat > run.sh <<'EOF'
#!/bin/sh
exec env LD_PRELOAD=/home/ctf/fix.so /home/ctf/pwn
EOF
chmod 755 run.sh
```

**优点**：不动题目文件、不用对地址、改错了删掉就行，零风险。
**限制**：静态链接的二进制无效；setuid 程序会被内核忽略 `LD_PRELOAD`；
有些比赛规则禁止使用。

---

## 五、多轮比赛：让修补能重复执行

AWD 每轮可能把文件重置回来，所以脚本必须**幂等**（重复跑不会改坏）。

```python
#!/usr/bin/env python3
"""fix.py —— 每 30 秒检查一次，需要就修，然后重启服务"""
import os, shutil, subprocess, time
from pwn import ELF, asm, context

TARGET = '/home/ctf/pwn'
context.clear(arch='amd64', log_level='error')

def patch_once():
    elf = ELF(TARGET, checksec=False)
    changed = []

    # 幂等：先看现在是什么，需要改才改
    if 'free' in elf.plt:
        stub = elf.plt['free']
        want = asm('xor eax, eax; ret')
        if elf.read(stub, len(want)) != want:
            elf.write(stub, want)
            changed.append('disable free')

    old, new = asm('mov edx, 0x400'), asm('mov edx, 0x20')
    for a in elf.search(old):
        if elf.read(a, len(old)) == old:
            elf.write(a, new)
            changed.append('read len @ %#x' % a)

    if changed:
        elf.save(TARGET)
        os.chmod(TARGET, 0o755)
        subprocess.run(['systemctl', 'restart', 'pwn'], capture_output=True)
    return changed

if __name__ == '__main__':
    if not os.path.exists(TARGET + '.orig'):
        shutil.copy2(TARGET, TARGET + '.orig')
    while True:
        c = patch_once()
        print('已修补:', c or '（无需改动）', flush=True)
        time.sleep(30)
```

```bash
# 挂着跑
nohup python3 fix.py > /root/fix.log 2>&1 &

# 或者 crontab
* * * * * /usr/bin/python3 /root/fix.py
```

---

## 六、小抄

### 常用机器码（不想用 `asm()` 时查）

| 汇编 | x86-64 | 说明 |
|---|---|---|
| `nop` | `90` | 填补空位专用 |
| `ret` | `C3` | 直接返回 |
| `xor eax, eax` | `31 C0` | eax = 0 |
| `xor eax,eax; ret` | `31 C0 C3` | "立刻返回 0"，改 PLT 桩用 |
| `mov edi, imm32` | `BF xx xx xx xx` | 第 1 个参数 |
| `mov esi, imm32` | `BE xx xx xx xx` | 第 2 个参数 |
| `mov edx, imm32` | `BA xx xx xx xx` | 第 3 个参数（read 的长度） |
| `mov eax, imm32` | `B8 xx xx xx xx` | 32 位下第 1 个参数 |
| `call rel32` | `E8 xx xx xx xx` | 5 字节 |
| `jmp rel32` | `E9 xx xx xx xx` | 5 字节 |
| `jmp rel8` | `EB xx` | 2 字节 |
| `cmp eax, imm8` | `83 F8 xx` | 比较上限 |
| `syscall` | `0F 05` | — |
| `int 0x80` | `CD 80` | 32 位 |

### 每次改完必做的 5 件事

```bash
chmod 755 ./pwn                        # 1. 权限
readelf -h ./pwn > /dev/null && echo OK # 2. 文件没坏
cmp -l ./pwn.orig ./pwn | head          # 3. 确认只改了想改的
systemctl restart pwn                   # 4. 重启服务
nc 127.0.0.1 9999                       # 5. 真的连一次
```

### 上线前 checklist

- [ ] 备份了 `pwn.orig`
- [ ] 用原 EXP 打过一遍，确认漏洞确实存在
- [ ] patch 之后：**原 EXP 打不通 + 正常功能可用**
- [ ] `chmod 755`，属主正确
- [ ] 服务重启且能连上
- [ ] 修补脚本挂了循环 / crontab，防每轮重置
- [ ] 确认比赛规则允许这种改法（有的只准改源码重编译）

---

*本文档面向 AWD 攻防场景，请在获得授权的比赛 / 靶场环境中使用。*
