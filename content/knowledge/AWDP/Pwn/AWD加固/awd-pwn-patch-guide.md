---
aliases:
  - "/knowledge/00-handbook/09-awd/awd-pwn-patch-guide/"
---
# AWD Pwn 二进制 / 源码修改实战手册

> 场景：AWD（Attack With Defense）攻防赛中的 Pwn 题。
> 目标：**用 Python 直接对二进制文件"动刀"**——修漏洞、关 alarm、去后门、改比较逻辑；
> 或者在拿到源码时改源码重编译。
>
> 本文所有脚本都可直接复制运行，依赖 `pwntools` / `LIEF` / `capstone` / `keystone`，
> 也给了**不依赖任何第三方库**的纯 `struct` 版本（很多比赛机器没网、装不上轮子）。

---

## 目录

- [0. 30 秒速查](#0-30-秒速查)
- [1. AWD 中"改题"的两条路](#1-awd-中改题的两条路)
- [2. 必须先搞懂：文件偏移 vs 虚拟地址](#2-必须先搞懂文件偏移-vs-虚拟地址)
- [3. Python 武器库选型](#3-python-武器库选型)
- [4. pwntools 篇（最常用）](#4-pwntools-篇最常用)
- [5. LIEF 篇（改结构、加段、改入口）](#5-lief-篇改结构加段改入口)
- [6. 纯 struct 手写（零依赖）](#6-纯-struct-手写零依赖)
- [7. 常见 AWD 补丁配方](#7-常见-awd-补丁配方)
- [8. 源码级修改（有源码时首选）](#8-源码级修改有源码时首选)
- [9. LD_PRELOAD 无痕修补（不改二进制）](#9-ld_preload-无痕修补不改二进制)
- [10. 自动化：批量/多轮幂等修补](#10-自动化批量多轮幂等修补)
- [11. 验证与回滚](#11-验证与回滚)
- [12. 机器码速查表](#12-机器码速查表)
- [13. 踩坑清单](#13-踩坑清单)
- [14. 附：一键防守脚本模板](#14-附一键防守脚本模板)

---

## 0. 30 秒速查

```python
from pwn import *
context.clear(arch='amd64')          # 或 arch='i386'

elf = ELF('./pwn')                   # 加载
print(hex(elf.entry), elf.plt, elf.got)

# 1) 固定长度原地改写（最常用）：call alarm -> 5 个 NOP
elf.write(0x4011A9, b'\x90' * 5)     # 参数是【虚拟地址】
elf.save('./pwn.patched')            # 另存，不要覆盖原件

# 2) 想写汇编：自动取机器码
code = asm('xor eax, eax; ret')      # b'1\xc0\xc3'

# 3) 搜索字节序列 / 字符串，拿到虚拟地址
list(elf.search(b'/bin/sh'))
list(elf.search(asm('mov edi, 0x3c')))
```

三句话总结：
1. **改二进制 = 在正确的文件偏移上写正确的字节**；
2. **长度只能原地覆盖，不能变长**（想变长必须上 LIEF 加段 / code cave / 重编译）；
3. **虚拟地址 → 文件偏移的换算交给库**，别自己拿 IDA 地址去 hex 编辑。

---

## 1. AWD 中"改题"的两条路

| 条件 | 做法 | 优点 | 风险 |
|---|---|---|---|
| 题目目录里有源码（`src/`、`*.c`、`Makefile`） | 改源码 → `make` → 替换二进制 | 最干净、最自由、可加日志 | 编译环境/依赖可能不一致；改动大容易改崩服务 |
| 只有二进制 | Python 原地 patch | 秒级生效、可控、不依赖编译器 | 只能等长覆盖；改复杂逻辑很难 |

**AWD 铁律**
- **服务可用性 > 一切**。服务挂了每轮扣分，比被打还亏。改完必须本地起服务验证。
- **先备份**：`cp pwn pwn.orig`。
- **每轮可能重置文件**：修补脚本要幂等 + 定时/循环执行（见第 10 节）。
- **确认规则**：有的比赛只允许改源码重编译，有的禁止替换二进制，有的禁止 `LD_PRELOAD`，先读规则再动手。
- **patch 是双刃剑**：你把 `read` 长度改小了，自己的 EXP/队友的 EXP 可能也打不穿了；改之前想清楚影响面。

**防守端 vs 攻击端**

| 视角 | 目的 | 典型操作 |
|---|---|---|
| 防守 | 让对手的 EXP 失效，且服务正常 | 加长度检查、干掉后门、`/bin/sh` 屏蔽、随机化、关 fork、改 flag 路径 |
| 攻击 | 复现/绕过对手的修补 | 在本地副本上 patch 掉对手的 check，验证 EXP 是否能绕过 |

---

## 2. 必须先搞懂：文件偏移 vs 虚拟地址

这是所有 patch 脚本的唯一难点。

```
     文件 (磁盘)                          内存 (进程)
   +----------------+                 +----------------+
   | ELF Header     |                 |                |
   | Program Headers| --- p_offset ---|> p_vaddr       |
   | .text          |   (文件偏移)     |  .text         |
   | .rodata        |                 |                |
   +----------------+                 +----------------+
```

- `p_offset`：该段在**文件**中的起始位置
- `p_vaddr`：该段加载到**内存**后的起始地址
- 同一段内：`file_offset = p_offset + (vaddr - p_vaddr)`
- **IDA / Ghidra / objdump 给你的都是 vaddr**，`xxd -s` 用的是文件偏移，两者不通用。
- **PIE / 非 PIE 都一样**：patch 时用的是"链接时地址"，不用管运行时基址。
- **只有 PT_LOAD 段参与映射**，`.symtab`、`.comment` 这些 section 改了没用（改坏了反而让 IDA 打不开）。

**pwntools 的 `ELF.read/write` 自动做这个换算**，所以能用库就用库。
手写版本在第 6 节。

---

## 3. Python 武器库选型

| 库 | 安装 | 擅长 | 不适合 |
|---|---|---|---|
| **pwntools** (`pwnlib.elf`) | `pip install pwntools` | 等长原地 patch、汇编、符号/PLT/GOT、搜索、保存 | 不能改变文件大小、不能加段 |
| **LIEF** | `pip install lief` | 改入口点、加 LOAD 段、改 section、改 interpreter | API 跨版本变动大 |
| **pyelftools** | `pip install pyelftools` | **只读**解析（段/节/符号/DWARF） | 不写回 |
| **capstone** | `pip install capstone` | 反汇编、自动定位要改的指令 | 只读 |
| **keystone** | `pip install keystone-engine` | 汇编成机器码（pwntools 内置用它） | 只做翻译 |
| **r2pipe** | `pip install r2pipe` + radare2 | 脚本化 `r2 -w`，`wa nop at addr` 一句话搞定 | 依赖 r2 安装 |
| **angr** | `pip install angr` | 符号执行找 patch 点、校验 patch 后行为 | 慢、重 |
| **struct + bytearray** | 无 | 零依赖，AWD 机器裸奔保命 | 全手写 |

> **推荐组合**：`pwntools`（主力） + `capstone`（找位置） + `LIEF`（要加代码时）。
> 没网就背第 6 节那段 40 行的纯 struct 代码。

---

## 4. pwntools 篇（最常用）

### 4.1 基础 API

```python
from pwn import *

context.clear(arch='amd64', log_level='info')
elf = ELF('./pwn')            # checksec=False 可跳过安全检查

elf.arch            # 'amd64' / 'i386' / 'aarch64'
elf.bits            # 64 / 32
elf.pie             # 是否 PIE
elf.entry           # 入口 vaddr
elf.plt['system']   # PLT 桩 vaddr（KeyError 表示没有）
elf.got['free']     # GOT 项 vaddr（需 ELF 有重定位信息）
elf.sym['main']     # 符号 vaddr（strip 过就没有）
elf.bss()           # bss 起址
elf.address         # 基址（默认 0；PIE 下 `elf.address = leak - sym` 后可算运行时地址）

elf.read(0x401000, 16)          # 按 vaddr 读
elf.write(0x401000, b'\x90'*16) # 按 vaddr 写（只改内存缓存）
elf.save('./pwn.patched')       # 落盘（不要直接覆盖原件）
elf.search(b'/bin/sh')          # 生成器，产出 vaddr
elf.search(asm('xor eax,eax'))  # 按字节搜
```

> `elf.write` 只改 `ELF` 对象内部的 `bytearray`，**必须 `save()` 才生效**；
> 而且它**只能等长覆盖**，写超长不会自动扩展，会覆盖后面的内容（危险）。

### 4.2 汇编 / 反汇编

```python
context.arch = 'amd64'
asm('nop')                       # b'\x90'
asm('xor eax, eax; ret')         # b'1\xc0\xc3'
asm('mov edx, 0x20')             # b'\xba \x00\x00\x00'
asm('jmp 0x402000', vma=0x4011A9)   # 【关键】vma= 让相对跳转算对

# 反汇编
print(disasm(b'\x31\xc0\xc3', arch='amd64'))
```

**`vma=` 参数是写 trampoline 的核心**：相对跳转（`jmp rel8/rel32`、`call rel32`）的机器码依赖于"这条指令自己所在的位置"，不传 `vma` 会算错。

### 4.3 用 capstone 自动找要 patch 的指令（强烈推荐）

手工在 IDA 里抄地址容易错，特别是题目有多个版本时。写个自动定位器：

```python
from pwn import *
from capstone import Cs, CS_ARCH_X86, CS_MODE_64, CS_MODE_32

def find_calls_to(path, names):
    """找出所有 call <func> 的调用点 (vaddr, size, mnemonic, op_str)"""
    elf = ELF(path, checksec=False)
    mode = CS_MODE_64 if elf.bits == 64 else CS_MODE_32
    md = Cs(CS_ARCH_X86, mode)
    md.detail = False
    targets = {}
    for n in names:
        if n in elf.plt:
            targets[elf.plt[n]] = n
        elif n in elf.sym:
            targets[elf.sym[n]] = n
    sec = elf.get_section_by_name('.text')
    base = sec.header.sh_addr
    code = elf.read(base, sec.header.sh_size)
    hits = []
    for insn in md.disasm(code, base):
        if insn.mnemonic == 'call' and insn.op_str.startswith('0x'):
            t = int(insn.op_str, 16)
            if t in targets:
                hits.append((insn.address, insn.size, targets[t]))
    return elf, hits

elf, hits = find_calls_to('./pwn', ['alarm', 'fork', 'system', 'execve'])
for a, s, n in hits:
    print(f'{hex(a)}  size={s}  -> {n}')

# 批量 NOP 掉
for a, s, n in hits:
    if n == 'alarm':
        elf.write(a, b'\x90' * s)
elf.save('./pwn.patched')
```

对 **静态链接** 的题（musl / `-static`），没有 PLT，`elf.plt` 是空的。这时改成**按机器码模式搜**：

```python
def find_bytes(path, pattern):
    elf = ELF(path, checksec=False)
    data = open(path, 'rb').read()
    out = []
    i = data.find(pattern)
    while i != -1:
        # 文件偏移 -> vaddr：需要在 LOAD 段里反查
        out.append(i)
        i = data.find(pattern, i + 1)
    return out

# 例：找 mov edi, 0x3c ; call xxx   （alarm(60) 的特征）
pat = asm('mov edi, 0x3c')          # b'\xbf<\x00\x00\x00'
print([hex(x) for x in find_bytes('./pwn', pat)])
```

### 4.4 只 patch PLT 桩（更稳的"关函数"手法）

如果同一函数被调用很多次，一个个 NOP 太累，直接**把 PLT 桩改成 `xor eax,eax; ret`**：

```python
elf = ELF('./pwn')
plt = elf.plt['alarm']            # 64 位下每个 PLT 桩 16 字节，够放
# push/jmp 的桩在 64 位上首字节是 0xff 0x25...；改成直接返回
elf.write(plt, asm('xor eax, eax; ret'))
elf.save('./pwn.patched')
```

注意：32 位 PLT 桩是 16 字节、`jmp [got]`，同样够放。
**前提**：这个函数返回值的调用方不依赖它返回非 0（比如 `malloc` 就不能这么干）。

---

## 5. LIEF 篇（改结构、加段、改入口）

`pwntools` 做不到的事：**增加文件体积、插入新代码、改入口点、改 PT_INTERP**。
这时用 LIEF。

```bash
pip install lief
python -c "import lief; print(lief.__version__)"
```

### 5.1 基础：等长 patch + 改入口

```python
import lief

b = lief.parse('./pwn')
print(hex(b.entrypoint))
print([ (s.type, hex(s.virtual_address), hex(s.physical_size)) for s in b.segments ])

# 等长 patch（第二个参数默认按虚拟地址解释）
b.patch_address(0x4011A9, [0x90, 0x90, 0x90, 0x90, 0x90])

# 改入口点：让程序先执行自己的代码
b.entrypoint = 0x402000

b.write('./pwn.patched')
```

> **版本差异**：LIEF ≤ 0.12 用 `b.patch_address(addr, [..], is_virtual_address=True)`；
> 0.13+ 用 `type=lief.ELF.Binary.VA_TYPES.VA`。跨版本请先 `print(lief.__version__)` 再查文档。

### 5.2 加一个可执行 LOAD 段（放 trampoline / 补丁代码）

思路：把 shellcode 挂到文件末尾的一块新页，注册成 `R|X` 的 `PT_LOAD`，然后把原处改成 `jmp` 过去。

```python
import lief
from pwn import asm, context
context.arch = 'amd64'

b = lief.parse('./pwn')

seg = lief.ELF.Segment()
seg.type = lief.ELF.Segment.TYPE.LOAD
seg.flags = lief.ELF.Segment.FLAGS.R | lief.ELF.Segment.FLAGS.X
seg.content = list(asm('xor eax, eax; ret'))
seg.alignment = 0x1000
seg.virtual_address = 0x0        # 让 LIEF 自己挑（AUTO 模式下会分配）

try:
    # LIEF 0.13+
    new_seg = b.add(seg, lief.ELF.Binary.BASE.VA)
except (AttributeError, TypeError):
    # LIEF <= 0.12 风格
    new_seg = b.add(seg, loaded=True)

print('new cave va =', hex(new_seg.virtual_address))
b.write('./pwn.patched')
```

拿到 `new_seg.virtual_address` 后，再回头把原指令改成 `jmp cave`：

```python
from pwn import asm
cave = new_seg.virtual_address
orig = 0x4011A9
tramp = asm(f'jmp {cave:#x}', vma=orig)          # 一般 5 字节 E9
b2 = lief.parse('./pwn.patched')
b2.patch_address(orig, list(tramp) + [0x90] * (5 - len(tramp)))
b2.write('./pwn.patched')
```

**如果 LIEF 不顺手**，还有个更土但极稳的办法：**抢一个用不到的函数当 code cave**。
`_fini`、`frame_dummy`、`__libc_csu_init`、某个只在出错路径调用的 `usage()`——它们通常有几十字节，
把它整段覆盖成你的代码，再把入口 `jmp` 过去。下面是"找可执行段里空闲 0 区"的思路：

```python
from pwn import *
elf = ELF('./pwn', checksec=False)
sec = elf.get_section_by_name('.text')
base, size = sec.header.sh_addr, sec.header.sh_size
blob = elf.read(base, size)
need = 32
run = 0
for i, byte in enumerate(blob):
    run = run + 1 if byte == 0 else 0
    if run >= need:
        cave = base + i - need + 1
        print('可用 cave:', hex(cave), '长度', run)
        break
```

> 编译器在 `.text` 里对齐时经常留几十到几百字节的 `0x00` 填充，直接白嫖。
> 也可以专门用 `-fpatchable-function-entry` 编译预留空间（有源码时）。

### 5.3 改 PT_INTERP / 强制加载自己的 libc

```python
b = lief.parse('./pwn')
interp = b.get(lief.ELF.SEGMENT_TYPES.INTERP)
print(interp.content)          # b'/lib64/ld-linux-x86-64.so.2'
```
改 interpreter 更推荐用 `patchelf`（见第 7.8 节），LIEF 处理字符串长度变化较麻烦。

---

## 6. 纯 struct 手写（零依赖）

AWD 机器经常没网、pip 装不上东西。这段 40 行代码是保命技能，
**功能等价于 `ELF.read/write`**：vaddr ↔ file offset 互转 + 原地写。

```python
#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""零依赖 ELF 原地 patch：vaddr -> file offset"""
import struct, shutil, os

PF_X = 1

def _phdrs(data):
    """产出 (p_type, p_offset, p_vaddr, p_filesz, p_memsz, p_flags)"""
    is64 = data[4] == 2
    if is64:
        e_phoff    = struct.unpack_from('<Q', data, 0x20)[0]
        e_phentsize, e_phnum = struct.unpack_from('<HH', data, 0x36)
    else:
        e_phoff    = struct.unpack_from('<I', data, 0x1C)[0]
        e_phentsize, e_phnum = struct.unpack_from('<HH', data, 0x2A)
    for i in range(e_phnum):
        o = e_phoff + i * e_phentsize
        if is64:
            p_type = struct.unpack_from('<I', data, o)[0]
            p_flags = struct.unpack_from('<I', data, o + 4)[0]
            p_offset, p_vaddr, _p_paddr, p_filesz, p_memsz = \
                struct.unpack_from('<QQQQQ', data, o + 8)
        else:
            p_type, p_offset, p_vaddr, _p_paddr, p_filesz, p_memsz = \
                struct.unpack_from('<IIIIII', data, o)
            p_flags = struct.unpack_from('<I', data, o + 24)[0]
        if p_type == 1:                       # PT_LOAD
            yield p_type, p_offset, p_vaddr, p_filesz, p_memsz, p_flags

def vaddr_to_offset(data, vaddr):
    for _t, p_offset, p_vaddr, p_filesz, _m, _f in _phdrs(data):
        if p_vaddr <= vaddr < p_vaddr + p_filesz:
            return p_offset + (vaddr - p_vaddr)
    raise ValueError('vaddr %#x 不在任何可映射段内' % vaddr)

def offset_to_vaddr(data, off):
    for _t, p_offset, p_vaddr, p_filesz, _m, _f in _phdrs(data):
        if p_offset <= off < p_offset + p_filesz:
            return p_vaddr + (off - p_offset)
    raise ValueError('offset %#x 不在任何可映射段内' % off)

def patch_file(path, patches, out=None):
    """patches: [(vaddr, bytes), ...]"""
    data = bytearray(open(path, 'rb').read())
    assert data[:4] == b'\x7fELF', '不是 ELF'
    for vaddr, blob in patches:
        off = vaddr_to_offset(data, vaddr)
        data[off:off + len(blob)] = blob
        print('[+] %#x -> file off %#x : %s' % (vaddr, off, blob.hex()))
    out = out or path
    if out == path:
        shutil.copy2(path, path + '.orig')
    with open(out, 'wb') as f:
        f.write(data)
    os.chmod(out, 0o755)
    return out

def find_in_file(path, pattern):
    """在可映射区域里搜字节，返回 vaddr 列表"""
    data = open(path, 'rb').read()
    out, i = [], data.find(pattern)
    while i != -1:
        try:
            out.append(offset_to_vaddr(data, i))
        except ValueError:
            pass
        i = data.find(pattern, i + 1)
    return out

if __name__ == '__main__':
    # 例子：把 call alarm 的 5 字节换成 NOP（地址从 IDA/Ghidra 抄）
    patch_file('./pwn', [(0x4011A9, b'\x90' * 5)], out='./pwn.patched')
```

**机器码从哪来？** 没 keystone 的时候：

```python
# 用 objdump 现造
# echo 'xor eax,eax; ret' | as --64 -o /tmp/a.o -  (需 binutils)
# 或者查第 12 节的速查表硬编码
```

或者本地开发时用 `pwntools` 生成好字节，把 `bytes` 硬编码进脚本，扔到比赛机上跑。

---

## 7. 常见 AWD 补丁配方

> 下面 `elf = ELF('./pwn', checksec=False)`，最后统一 `elf.save(out)`。

### 7.1 关掉 `alarm`（防超时 / 便于调试）

```python
# 方案 A：PLT 桩直接返回
elf.write(elf.plt['alarm'], asm('xor eax, eax; ret'))

# 方案 B：NOP 掉调用点（多个调用点用 4.3 的 capstone 扫描）
elf.write(0x4011A9, b'\x90' * 5)

# 方案 C：把参数改成超大值（只改 imm32，更"温和"）
#   mov edi, 0x3c  (BF 3C 00 00 00)  ->  mov edi, 0x7fffffff
#   BF 3C 00 00 00 -> BF FF FF FF 7F
pat = asm('mov edi, 0x3c')
new = asm('mov edi, 0x7fffffff')
for a in elf.search(pat):
    elf.write(a, new)
```

**注意**：有些题用 `signal(SIGALRM, handler)` + `alarm` 做"断线清理"，关掉后残留连接会堆积，
如果服务是 fork 模型要留意 fd 泄漏。

### 7.2 关掉 `fork`，改成单进程

好处：调试方便、`/proc/<pid>` 好看、`gdb attach` 简单。

```python
# fork 调用点，5 字节：E8 xx xx xx xx
# 改成 xor eax,eax; nop; nop; nop  -> eax=0 -> 走"子进程"分支 -> 单进程
elf.write(0x401234, asm('xor eax, eax') + b'\x90' * 3)
```

或者更彻底：把 `fork` 也换成一个 PLT 桩 patch。

> **风险**：改成单进程后并发能力下降，AWD 里对手打你的时候可能被"占坑"打满导致服务不可用。
> 一般只在自己机器上调题时改，比赛时**不建议**关 fork。

### 7.3 修栈溢出：改 `read`/`recv` 长度或比较常量

溢出题的典型：`char buf[0x20]; read(0, buf, 0x400);`

```python
# mov edx, 0x400  (BA 00 04 00 00)  ->  mov edx, 0x20
old = asm('mov edx, 0x400')
new = asm('mov edx, 0x20')
for a in elf.search(old):
    elf.write(a, new)

# 如果是 mov esi, 0x400（32 位 / 不同寄存器）
# 同理，注意用 capstone 确认是"缓冲区长度参数"那一个，别改错
```

**更通用的定位方法**——用 capstone 找"给 read/recv 的第 3 个参数赋大立即数"的指令：

```python
from capstone import *
md = Cs(CS_ARCH_X86, CS_MODE_64)
sec = elf.get_section_by_name('.text')
for insn in md.disasm(elf.read(sec.header.sh_addr, sec.header.sh_size),
                      sec.header.sh_addr):
    if insn.mnemonic == 'mov' and insn.op_str.startswith('edx, 0x'):
        imm = int(insn.op_str.split('0x')[1], 16)
        if imm >= 0x100:
            print(hex(insn.address), insn.mnemonic, insn.op_str)
```

**改 `cmp`/`jcc` 更省事**（改一个字节就够）：

```python
# 溢出检查：cmp eax, 0x100 ; jbe ok
# 想把上限压低 -> 改 imm32；想直接拒绝 -> 改 jcc 方向
# jbe(76) -> ja(77) 表示"超过就跳（去报错）"的反转
elf.write(0x4012AB, b'\x77')
```

**只改一个字节的 jcc 反转表**：

| 原 | 字节 | 反转 | 字节 |
|---|---|---|---|
| `je`  | `74` | `jne` | `75` |
| `jl`  | `7C` | `jge` | `7D` |
| `jle` | `7E` | `jg`  | `7F` |
| `jb`  | `72` | `jae` | `73` |
| `jbe` | `76` | `ja`  | `77` |
| `js`  | `78` | `jns` | `79` |
| `jp`  | `7A` | `jnp` | `7B` |
| `jo`  | `70` | `jno` | `71` |

（`0F 8x` 是 near 版本：`0F 84` = `je`，`0F 85` = `jne`，改最后一个字节同理。）

### 7.4 干掉后门 / 危险调用

常见后门：`if (strcmp(name, "admin") == 0) system("/bin/sh");`、
`if (magic == 0xdeadbeef) ...`、`system("cat /flag")`。

```python
# 手法 1：把 system/execve 的 PLT 桩改成直接返回
for f in ('system', 'execve', 'popen', 'execl'):
    if f in elf.plt:
        elf.write(elf.plt[f], asm('xor eax, eax; ret'))

# 手法 2：把后门字符串换掉（等长替换，注意长度必须一致）
for a in elf.search(b'/bin/sh\x00'):
    elf.write(a, b'/bin/xx\x00')     # 长度相同

# 手法 3：把比较立刻改成永假
#   cmp eax, 0xdeadbeef ; jne skip  ->  jmp skip（E9/EB 无条件跳）
#   或把 je 改成 jne，让后门分支走不到

# 手法 4：把 /flag 路径换掉（等长）
for a in elf.search(b'/flag\x00'):
    elf.write(a, b'/nope\x00')
```

> **手法 2/4 的等长限制**：`/bin/sh` 是 7 字节，替换串也必须 7 字节。
> 想变长/变短就得改 `.rodata` 结构，用 LIEF 或直接改源码。

### 7.5 屏蔽 `/bin/sh`（防 shell 型 EXP）

```python
# 【必须等长】/bin/sh\x00 共 8 字节，替换串也必须 8 字节
for a in elf.search(b'/bin/sh\x00'):
    elf.write(a, b'/dev/nul\x00')        # 8 字节，长度一致
```

常见的等长替换对照（左边原串 → 右边新串，字节数必须相同）：

| 原串 | 长度 | 等长替换 |
|---|---|---|
| `/bin/sh\x00` | 8 | `/dev/nul\x00` |
| `/bin/bash\x00` | 11 | `/bin/false\x00` |
| `/flag\x00` | 6 | `/nope\x00` |
| `/bin/cat\x00` | 9 | `/bin/xxx\x00` |

> 如果字符串不在可写段（`.rodata` 只读），运行时改内存是没用的，
> 但**改文件里的字节是有效的**——因为加载时就带着新内容。
> 这就是为什么 patch 二进制和 patch 内存是两回事。

### 7.6 改 GOT 表（把危险函数指向无害函数）

```python
# 把 free 的 GOT 指向一个无害函数（需要地址在同一 libc 且 ABI 兼容）
# 一般用于"hook"到自己的函数
free_got = elf.got['free']
print(hex(free_got))
# elf.write(free_got, p64(my_func_addr))
```
>AWD 里更常用 `LD_PRELOAD` 干这件事（见第 9 节），比改 GOT 稳。

### 7.7 容不下新指令时：jmp 到 code cave

```python
cave = 0x402000          # 从 5.2 / 空闲 0 区找出来的可执行地址
orig = 0x4011A9          # 要改的原指令（5 字节）

tramp = asm('jmp %#x' % cave, vma=orig).ljust(5, b'\x90')
elf.write(orig, tramp)
elf.write(cave, asm('''
    xor eax, eax
    ret
''', vma=cave))
```

如果是 32 位、`rel32` 跳不到（>±2GB），只能跳到附近的 cave，或者用 `push addr; ret`：

```python
context.arch = 'i386'
elf.write(orig, asm('push %#x; ret' % cave, vma=orig))   # 6 字节，需原位够长
```

### 7.8 修 libc / interpreter 相关问题（patchelf、pwninit）

```bash
# 让本地用题目给的 libc 跑（EXP 环境对齐）
patchelf --set-interpreter ./ld-linux-x86-64.so.2 --set-rpath . ./pwn

# 或者用 pwninit 一条龙（自动下 libc、patch、生成 Dockerfile）
pwninit --bin ./pwn --libc ./libc.so.6 --ld ./ld-linux-x86-64.so.2
```

```bash
# 只读检查
readelf -l ./pwn | grep -A1 INTERP
readelf -d ./pwn | grep -E 'RPATH|RUNPATH|NEEDED'
```

> **AWD 注意**：`patchelf` 会改变文件大小和段布局，**不要在生产环境随便对题目二进制做**；
> 它主要用于本地调 EXP。另外 `patchelf` 对静态链接 / Go 二进制基本会搞坏。

### 7.9 换个思路：不改二进制，改启动方式

有些环境允许你改服务启动脚本（`/etc/xinetd.d/xxx`、`run.sh`、`socat` 命令行）。
这时可以只在启动时加环境变量，零风险：

```bash
# /etc/xinetd.d/pwn
server = /home/ctf/run.sh
```

```bash
#!/bin/sh
# run.sh —— 不改二进制，靠 LD_PRELOAD 拦截
exec env LD_PRELOAD=/home/ctf/fix.so /home/ctf/pwn
```

---

## 8. 源码级修改（有源码时首选）

只要题目给了源码，**别去 patch 二进制**，改源码重编译。可读、可维护、能加日志和蜜罐。

### 8.1 典型修改点

```c
/* 1. 关 alarm / 关 setvbuf（便于调试，比赛时也可关掉超时） */
// alarm(60);            -> 注释掉
// setvbuf(stdout, 0, 2, 0);

/* 2. 修栈溢出 */
char buf[0x20];
- read(0, buf, 0x400);
+ read(0, buf, sizeof(buf) - 1);
+ buf[sizeof(buf) - 1] = 0;

/* 3. 修格式化字符串 */
- printf(user_input);
+ printf("%s", user_input);

/* 4. 修整数溢出 */
- if (idx < 0) return;
- ptr[idx] = val;
+ if (idx < 0 || idx >= MAX) return;
+ ptr[idx] = val;

/* 5. 干掉后门 */
- if (!strcmp(name, "admin")) system("/bin/sh");
+ /* removed */

/* 6. 修 UAF / double free */
- free(p);
+ free(p); p = NULL;
```

### 8.2 编译与替换

```bash
# 看清原编译参数
file ./pwn; checksec --file=./pwn
cat Makefile 2>/dev/null || cat build.sh 2>/dev/null

# 尽量对齐原参数（PIE / NX / Canary / 静态与否）
gcc -o pwn src/*.c -O2 -fstack-protector-all -fPIE -pie -Wl,-z,relro,-z,now

# 静态题就加 -static
# 32 位加 -m32

# 备份 + 覆盖 + 权限
cp pwn pwn.orig
cp pwn.new pwn && chmod 755 pwn
```

### 8.3 用脚本批量改源码（幂等）

```python
import re, pathlib, shutil

SRC = pathlib.Path('src')
for f in SRC.rglob('*.c'):
    s = f.read_text(errors='ignore')
    orig = s
    s = s.replace('read(0, buf, 0x400);', 'read(0, buf, sizeof(buf) - 1);')
    s = re.sub(r'\balarm\([^)]*\);', '/*alarm disabled*/', s)
    s = re.sub(r'\bprintf\(\s*buf\s*\)', 'printf("%s", buf)', s)
    if s != orig:
        shutil.copy2(f, str(f) + '.orig')
        f.write_text(s)
        print('[patched]', f)
```

### 8.4 "加蜜罐"（进阶防守）

有源码时可以加：记录攻击者 IP、把攻击者 payload 存下来、检测到攻击就返回假 flag、
甚至主动把攻击者的 EXP 反打回去（视规则允许程度）。
但**前提是服务不能崩**，任何新增逻辑都要 `try/catch` 包住并做好超时。

---

## 9. LD_PRELOAD 无痕修补（不改二进制）

**这是 AWD Pwn 防守里性价比最高的手段之一**：不动题目文件，纯 hook。

```c
/* fix.c */
#define _GNU_SOURCE
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <dlfcn.h>

static ssize_t (*real_read)(int, void *, size_t);

ssize_t read(int fd, void *buf, size_t count) {
    if (!real_read) real_read = dlsym(RTLD_NEXT, "read");
    if (count > 0x100) count = 0x100;      /* 掐死溢出 */
    return real_read(fd, buf, count);
}

char *strcpy(char *dest, const char *src) {
    return strncpy(dest, src, 0x20), dest;  /* 示例 */
}

int system(const char *cmd) {
    return -1;                              /* 屏蔽 system */
}

__attribute__((constructor)) static void init(void) {
    /* 也可以在这里改 alarm */
    alarm(0);
}
```

```bash
gcc -shared -fPIC -o fix.so fix.c -ldl
LD_PRELOAD=./fix.so ./pwn
```

**配置成服务启动时生效**（见 7.9）：
```bash
echo 'export LD_PRELOAD=/home/ctf/fix.so' >> /home/ctf/run.sh
```

**注意事项**
- `LD_PRELOAD` 对**静态链接**二进制无效（静态程序不查 `DT_NEEDED`）。
- 对 **setuid** 程序，内核会忽略 `LD_PRELOAD`（除非在 `/etc/ld.so.preload` 里且路径安全）。
- 有些比赛环境禁用 `LD_PRELOAD` 或会校验文件哈希，先看清规则。
- hook 要**保持 ABI 完全一致**（返回值、errno、可重入），否则服务会随机崩。

**另一种"预加载"手法**：`/etc/ld.so.preload` 全局生效，但要极小心，写错会让**整个系统所有程序**起不来。

---

## 10. 自动化：批量/多轮幂等修补

AWD 每轮可能重置文件 / 重启服务，手工改一次不够。写一个**幂等 + 可定时跑**的脚本。

### 10.1 幂等判断（关键）

```python
def already_patched(elf, addr, expect):
    return elf.read(addr, len(expect)) == expect
```

### 10.2 一个完整的修补脚本

```python
#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""awd_fix.py —— 幂等修补 + 自动重启服务
用法: python3 awd_fix.py /home/ctf/pwn
"""
import os, sys, shutil, subprocess, time
from pwn import ELF, asm, context

context.clear(arch='amd64', log_level='error')

TARGET = sys.argv[1] if len(sys.argv) > 1 else './pwn'
BACKUP = TARGET + '.orig'

def fix(path):
    elf = ELF(path, checksec=False)
    changed = []

    # --- 1. 关 alarm ---
    if 'alarm' in elf.plt:
        stub = elf.plt['alarm']
        patch = asm('xor eax, eax; ret')
        if elf.read(stub, len(patch)) != patch:
            elf.write(stub, patch)
            changed.append('alarm@plt -> ret')

    # --- 2. 掐 read 长度（示例：所有 mov edx, 0x400） ---
    old, new = asm('mov edx, 0x400'), asm('mov edx, 0x100')
    for a in elf.search(old):
        if elf.read(a, len(old)) == old:
            elf.write(a, new)
            changed.append('read len @%#x' % a)

    # --- 3. 屏蔽 /bin/sh ---
    for a in elf.search(b'/bin/sh\x00'):
        if elf.read(a, 8) == b'/bin/sh\x00':
            elf.write(a, b'/dev/nul\x00')
            changed.append('/bin/sh @%#x' % a)

    if changed:
        elf.save(path)
        os.chmod(path, 0o755)
    return changed

def restart():
    # 按你环境改：xinetd / socat / systemd / supervisor
    for cmd in (
        ['systemctl', 'restart', 'pwn'],
        ['service', 'xinetd', 'restart'],
        ['pkill', '-f', 'socat.*pwn'],
    ):
        try:
            subprocess.run(cmd, check=True, capture_output=True, timeout=10)
            print('[+] restart ok:', ' '.join(cmd))
            return
        except Exception:
            continue
    print('[!] 没找到重启方式，请手动确认')

def main():
    if not os.path.exists(TARGET):
        print('[!] 目标不存在:', TARGET); return
    if not os.path.exists(BACKUP):
        shutil.copy2(TARGET, BACKUP)
        print('[+] 已备份 ->', BACKUP)
    ch = fix(TARGET)
    if ch:
        print('[+] 本次修改:'); [print('    -', c) for c in ch]
        restart()
    else:
        print('[*] 已是修补后状态，无需改动')

    # 简单自检：跑一下不崩、看能否连上
    try:
        p = subprocess.run([TARGET], input=b'\n', capture_output=True, timeout=3)
        print('[*] 自检 exit code =', p.returncode)
    except subprocess.TimeoutExpired:
        print('[*] 自检：程序等待输入（正常）')
    except Exception as e:
        print('[!] 自检异常:', e)

if __name__ == '__main__':
    main()
```

### 10.3 定时循环（比赛期间盯着）

```bash
# 方式 1：screen/tmux 里挂着跑
while true; do python3 awd_fix.py /home/ctf/pwn; sleep 30; done

# 方式 2：crontab 每分钟（注意 crontab 环境变量少，路径写绝对）
* * * * * /usr/bin/python3 /root/awd_fix.py /home/ctf/pwn >> /root/fix.log 2>&1

# 方式 3：把修补做进服务启动脚本，每次拉起都先修
# run.sh:  python3 /root/awd_fix.py /home/ctf/pwn && exec /home/ctf/pwn
```

### 10.4 批量处理多份样本（攻击方 / 本地复现）

```python
import glob
from pwn import ELF, asm, context
context.clear(arch='amd64', log_level='error')

for path in glob.glob('/srv/awd/round*/pwn*'):
    try:
        elf = ELF(path, checksec=False)
    except Exception as e:
        print('[skip]', path, e); continue
    # 对手把 check 改掉了，本地把 check 还原，验证 EXP
    print(path, 'pie=', elf.pie, 'arch=', elf.arch, 'plt=', list(elf.plt)[:8])
```

---

## 11. 验证与回滚

### 11.1 改完必须做的 5 件事

```bash
# 1. 权限
chmod 755 ./pwn; ls -l ./pwn

# 2. 结构没坏
file ./pwn
readelf -h ./pwn | head -20
readelf -l ./pwn | grep -E 'LOAD|INTERP'

# 3. 保护没意外变化
checksec --file=./pwn

# 4. 确认字节真的改上了
python3 -c "
from pwn import context; context.clear(arch='amd64', log_level='error')
from pwn import ELF
e = ELF('./pwn', checksec=False)
print('patched bytes =', e.read(0x4011A9, 16).hex())
"
# 想用 xxd 看文件偏移，先用第 6 节的 vaddr_to_offset 换算，
# 或让 pwntools 直接告诉你：
python3 -c "
import struct
d = open('./pwn','rb').read()
e_phoff = struct.unpack_from('<Q', d, 0x20)[0]
n = struct.unpack_from('<H', d, 0x38)[0]
for i in range(n):
    o = e_phoff + i*56
    t = struct.unpack_from('<I', d, o)[0]
    off, va, fs = struct.unpack_from('<Q', d, o+8)[0], struct.unpack_from('<Q', d, o+16)[0], struct.unpack_from('<Q', d, o+32)[0]
    if t == 1 and va <= 0x4011A9 < va+fs:
        print('file offset =', hex(off + 0x4011A9 - va))
"

# 5. 真的能跑 + 行为符合预期
echo test | ./pwn
nc 127.0.0.1 9999
```

### 11.2 二进制 diff

```bash
cmp -l ./pwn.orig ./pwn | head -50
# 输出：<文件偏移(十进制)> <原字节(八进制)> <新字节(八进制)>
```

### 11.3 回滚

```bash
cp ./pwn.orig ./pwn && chmod 755 ./pwn && systemctl restart pwn
```

> **永远保留 `.orig`**。改崩了 10 秒回滚，比什么技巧都值钱。

---

## 12. 机器码速查表

> 全部可以用 `asm()` 现生成，但断网时靠背。

### x86-64

| 汇编 | 机器码 |
|---|---|
| `nop` | `90` |
| `ret` | `C3` |
| `leave; ret` | `C9 C3` |
| `syscall` | `0F 05` |
| `int 0x80` | `CD 80` |
| `xor eax, eax` | `31 C0` |
| `xor edi, edi` | `31 FF` |
| `xor esi, esi` | `31 F6` |
| `xor edx, edx` | `31 D2` |
| `mov eax, 1` | `B8 01 00 00 00` |
| `mov edi, imm32` | `BF xx xx xx xx` |
| `mov esi, imm32` | `BE xx xx xx xx` |
| `mov edx, imm32` | `BA xx xx xx xx` |
| `mov eax, imm32` | `B8 xx xx xx xx` |
| `xor eax, eax; ret` | `31 C0 C3` |
| `mov eax, 0x3c; syscall` | `B8 3C 00 00 00 0F 05` |
| `call rel32` | `E8 xx xx xx xx` |
| `jmp rel32` | `E9 xx xx xx xx` |
| `jmp rel8` | `EB xx` |
| `pop rdi; ret` | `5F C3` |
| `push imm32; ret` | `68 xx xx xx xx C3` |
| `mov rdi, imm64; ret` | `48 BF <8字节> C3` |
| `lea rdi, [rip+off]` | `48 8D 3D xx xx xx xx` |

### i386

| 汇编 | 机器码 |
|---|---|
| `nop` | `90` |
| `ret` | `C3` |
| `int 0x80` | `CD 80` |
| `xor eax, eax` | `31 C0` |
| `inc eax` | `40` |
| `xor eax,eax; inc eax; int 0x80` | `31 C0 40 CD 80` (`exit(0)`) |
| `push imm32; ret` | `68 xx xx xx xx C3` |
| `call rel32` | `E8 xx xx xx xx` |
| `jmp rel32` | `E9 xx xx xx xx` |

### 常用 jcc（rel8）

见 [7.3 表格](#73-修栈溢出改-readrecv-长度或比较常量)。

### 一键生成

```python
from pwn import *
context.clear(arch='amd64')
for s in ['nop', 'ret', 'xor eax, eax; ret', 'mov edi, 0x3c', 'syscall']:
    print(f'{s:30s} {asm(s).hex(" ")}')
```

---

## 13. 踩坑清单

| 坑 | 现象 | 解决 |
|---|---|---|
| 把 vaddr 当文件偏移 | 改了别的字节，程序行为诡异/直接崩 | 用 `ELF.write` 或第 6 节换算；改完 `xxd` 复查 |
| 直接原地覆盖写超长 | 后面的指令/数据被吃掉 | 只做等长覆盖；要变长就 jmp 到 cave 或 LIEF 加段 |
| `elf.save()` 覆盖了原件 | 没备份，回不去 | `save` 到新文件；先 `cp pwn pwn.orig` |
| 忘了 `chmod +x` | 服务起不来 / `Permission denied` | `chmod 755` |
| 改完忘了重启服务 | 内存里还是老进程 | 重启 xinetd/socat/systemd |
| 题是 PIE，照着运行时地址改 | 完全改错 | patch 用**链接时地址**（IDA 默认基址），别用 `elf.address` 修正后的 |
| 静态链接题找 `elf.plt` | `KeyError` / 空字典 | 用 capstone 扫 `.text` 找调用点，或按字节模式搜 |
| `patchelf` 用在静态/Go 上 | 二进制彻底废掉 | 只对动态链接 ELF 用；Go 用源码改 |
| `LD_PRELOAD` 不生效 | hook 没进去 | 检查静态链接 / setuid / 路径权限 / `ldd` 确认 |
| 关 `fork` 后服务被打满 | 服务不可用扣分 | 比赛期间别关 fork |
| 修补脚本每轮重复执行 | 二次 patch 把字节改乱 | 加幂等判断（`already_patched`） |
| 改 `alarm@plt` 结果 `malloc` 也挂 | 误伤了共用桩/ABI 不匹配 | 只 patch 明确目标的调用点 |
| 改了 `.symtab` 或 section header | IDA 打不开，运行时没事但没法分析 | 只改 `PT_LOAD` 覆盖的内容 |
| 修改后文件权限/属主变了 | `ctf` 用户跑不了 | `chown ctf:ctf` + `chmod 755` |
| 服务起来但逻辑错了 | 自己掉分还打不通自己的 EXP | 改完本地 `nc` 全流程自测，再考虑上生产 |
| 规则禁止替换二进制 | 被判违规 | 先读规则；不确定就只用 `LD_PRELOAD` / 源码重编译 |

---

## 14. 附：一键防守脚本模板

把上面的东西拼成一个能直接跑的"上场脚本"（**只做等长 patch，不做危险结构改动**）：

```python
#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
awd_pwn_guard.py —— AWD Pwn 上场一键防守
用法:
    python3 awd_pwn_guard.py ./pwn                 # 只分析，不写
    python3 awd_pwn_guard.py ./pwn --apply         # 应用默认补丁
    python3 awd_pwn_guard.py ./pwn --apply --out ./pwn.fixed
"""
import argparse, os, shutil, sys
from pwn import ELF, asm, context, log

context.clear(arch='amd64', log_level='info')


def addr_of(elf, name):
    """PLT 优先，其次符号表；找不到返回 None"""
    if name in elf.plt:
        return elf.plt[name]
    if name in elf.sym:
        return elf.sym[name]
    return None


def analyze(path):
    elf = ELF(path, checksec=True)
    log.info('arch=%s bits=%d pie=%s', elf.arch, elf.bits, elf.pie)
    log.info('entry=%#x', elf.entry)
    for name in ('system', 'execve', 'popen', 'alarm', 'fork', 'gets', 'strcpy', 'read'):
        va = addr_of(elf, name)
        if va:
            log.info('  %-8s @ %#x', name, va)
    for needle in (b'/bin/sh\x00', b'/flag\x00', b'/bin/cat'):
        addrs = list(elf.search(needle))
        if addrs:
            log.warning('  %r @ %s', needle, [hex(a) for a in addrs])
    return elf


def apply_fixes(path, out):
    shutil.copy2(path, path + '.orig')
    elf = ELF(path, checksec=False)
    todo = []

    for fn in ('system', 'execve', 'popen'):
        if fn in elf.plt:
            va = elf.plt[fn]
            stub = asm('xor eax, eax; ret')
            elf.write(va, stub)
            todo.append('%s@plt %#x -> return' % (fn, va))

    for va in elf.search(b'/bin/sh\x00'):
        if elf.read(va, 8) == b'/bin/sh\x00':
            elf.write(va, b'/dev/nul\x00')
            todo.append('/bin/sh %#x -> /dev/nul' % va)

    for va in elf.search(b'/flag\x00'):
        if elf.read(va, 6) == b'/flag\x00':
            elf.write(va, b'/nope\x00')
            todo.append('/flag %#x -> /nope' % va)

    elf.save(out)
    os.chmod(out, 0o755)
    for t in todo:
        log.success(t)
    if not todo:
        log.warning('没有匹配到可自动修补的目标，需要人工分析')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('binary')
    ap.add_argument('--apply', action='store_true')
    ap.add_argument('--out', default=None)
    args = ap.parse_args()

    if not os.path.exists(args.binary):
        log.failure('文件不存在: %s', args.binary); sys.exit(1)

    analyze(args.binary)
    if args.apply:
        out = args.out or (args.binary + '.fixed')
        apply_fixes(args.binary, out)
        log.info('输出: %s（记得本地 nc 自测后替换生产文件并重启服务）', out)


if __name__ == '__main__':
    main()
```

**上场前 checklist**
- [ ] 备份 `.orig`
- [ ] 明确要修的漏洞（用 EXP 先打一遍确认）
- [ ] patch 后本地 `nc` 复测：**攻击打不通 + 正常功能可用**
- [ ] `chmod 755` / `chown` 正确
- [ ] 重启服务并确认监听
- [ ] 把修补脚本挂到 `crontab` / `while true` 防重置
- [ ] 确认比赛规则允许这种修改方式

---

## 参考

- pwntools ELF 模块：<https://docs.pwntools.com/en/stable/elf/elf.html>
- LIEF 官方文档：<https://lief.re/doc/stable/index.html>
- capstone：<https://www.capstone-engine.org/lang_python.html>
- keystone：<https://www.keystone-engine.org/docs/tutorial.html>
- radare2 r2pipe：<https://github.com/radareorg/radare2-r2pipe>
- patchelf：<https://github.com/NixOS/patchelf>
- System V ABI / ELF 格式：<https://refspecs.linuxfoundation.org/elf/gabi4+/contents.html>

---

*本文档面向 AWD 攻防场景，请在获得授权的比赛/靶场环境中使用。*
