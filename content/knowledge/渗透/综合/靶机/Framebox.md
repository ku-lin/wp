靶机：Framebox
作者：Sublarge (QQ: 1469196548)
靶机ID: 800
系统：Linux
难度：Easy

# user
扫描发现80端口，直接进入这个端口发现是一个登录界面，但是登录抓不到包，好像是前端直接登录的
查看一下注释，存在混淆
```js
(function () {
  var _0x3a4 = [
    "\x35\x61",
    "\x33\x33\x36\x33\x33\x32\x33\x38\x33\x33\x36\x32\x33\x33\x33\x37\x33\x33\x36\x36\x33\x33\x33\x38\x33\x33\x33\x35\x33\x32\x33\x32\x33\x37\x33\x37\x33\x33\x36\x32\x33\x33\x36\x35\x33\x33\x33\x37\x33\x33\x33\x33\x33\x33\x33\x34\x33\x37\x33\x37\x33\x36\x33\x38\x33\x36\x36\x31\x33\x36\x33\x38\x33\x36\x36\x35",
    "\x33\x33\x36\x33\x33\x32\x33\x38\x33\x33\x36\x32\x33\x33\x33\x37\x33\x33\x36\x36\x33\x33\x33\x38\x33\x33\x33\x35\x33\x32\x33\x32\x33\x37\x33\x37\x33\x33\x33\x33\x33\x33\x33\x34\x33\x32\x36\x35\x33\x33\x36\x36\x33\x32\x33\x38\x33\x33\x33\x34\x33\x33\x36\x32\x33\x33\x33\x36\x33\x37\x33\x37\x33\x36\x33\x38\x33\x36\x36\x31\x33\x36\x33\x38\x33\x36\x36\x35"
  ];
  function _0x1f(_0x2a, _0x1b) {
    var _0x4c = "", _0x5f = 0;
    for (; _0x5f < _0x2a.length; _0x5f += 2) {
      _0x4c += String.fromCharCode(parseInt(_0x2a.substr(_0x5f, 2), 16) ^ _0x1b);
    }
    return _0x4c;
  }
  function _0x7b(_0x2a) {
    return _0x1f(_0x1f(_0x2a, 0x0), parseInt(_0x3a4[0], 16));
  }
  window.__authCheck = function (_0x2c) {
    if (typeof _0x2c !== "string") return false;
    return _0x7b(_0x3a4[1]) === _0x2c.trim();
  };
  window.__apiKey = _0x7b(_0x3a4[2]);
})();
```
直接给ai接一下混淆
```python
a1 = "3363323833623337333638333833353232373733623336333733333333343737363836613866383636383665"
a2 = "33633238336233373336383338333532323737333333333432653336363238333433336233363337373336383336363133363338363635"

def dec(s):
    b = bytes.fromhex(s)
    return bytes(x ^ 0x5a for x in b)

print(dec(a1))
print(dec(a2))
```
解出来结果是kali
其实可以直接从控制台打印__apiKey
结果出来了，是framebox-internal-2024

题解给错了，不是这个原因
```js
window.__authCheck = function (c) { return _0x7b(_0x3a4[1]) === c.trim(); };  // 登录密码
window.__apiKey = _0x7b(_0x3a4[2]);                                          // 请求头用的 key
```
他对比的是发的请求头的key
或者直接使用framebox-admin-2024这个作为密码也行
