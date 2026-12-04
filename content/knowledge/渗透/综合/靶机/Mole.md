靶机：Mole
作者：S1mpl3 (QQ: 1013945971)
靶机ID: 779
系统：Linux
难度：Medium
测试人员：111 
# user
nmap只能扫描出一个80端口
访问是一个nginx显示部署成功的页面，但是多了一句话
```
Thank you for using nginx, admin@mole.dsz.
```
之后扫描不出来任何东西，只有可能是vhost
尝试登录mole.dsz
成功，说明这个是主域名
然后使用gobuster爆破子域名
```
gobuster vhost -u http://192.168.0.10 -w /home/kali/Desktop/share/爆破/subdomains-top1million-5000.txt --domain mole.dsz --append-domain
```
注意gpbuster的版本，可能各种不同的命令不能使用、
扫描结果如下
```
www.mole.dsz Status: 200 [Size: 7818]
admin.mole.dsz Status: 403 [Size: 151]
snap.mole.dsz Status: 200 [Size: 3009]
#www.mole.dsz Status: 400 [Size: 150]
#mail.mole.dsz Status: 400 [Size: 150]
#smtp.mole.dsz Status: 400 [Size: 150]
#pop3.mole.dsz Status: 400 [Size: 150]
```
检查到snap的工作方式是页面内截图
所以可以通过snap来获取admin的内部截图，然后查看这个项目是干什么
然后可见左边的几个选项
直接通过admin.mole.dsz/key等域名可以直接访问到这几个页面中
![[Pasted image 20261103232309.png]]
在staff的页面中，可以看见访问了内网10.10.20.1
然后测试一下，确定了内网的ip应该是10.10.20.11
