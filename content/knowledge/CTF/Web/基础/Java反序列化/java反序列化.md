---
aliases:
  - "/knowledge/01-competition/practice/web/java%E5%8F%8D%E5%BA%8F%E5%88%97%E5%8C%96/java%E5%8F%8D%E5%BA%8F%E5%88%97%E5%8C%96/"
---
学习网址：https://www.bilibili.com/video/BV1k1421U7pG
# 语法
java主要由类构成，每一个类可以定义相应的构造器和函数，在使用类的时候可以使用不同的构造器和函数
## 构造器
构造器必须和类名完全一样
构造器不能写返回值
构造器可以写异常声明
## static
加在类的中间，表示这个方法属于类，没有对象也能执行
而不加说明这个方法属于对象，需要有对象才能执行
## 字段
`Field`是字段，相当于Class里面定义的变量
# 反射
```java
public class dog{
    private String name;
    dog(){
    }
    dog(String name){
        this.name = name;
    }
}
```
这种用法是重载，可以多次以不同的参数定义同一个函数，最终的运行是匹配到一个函数里面然后运行这个函数
## 反射操作
## 获取类（相关类：Class.forName）
无参构造类：
```java
public class main{  
    public static void main(String[] args) throws ClassNotFoundException{  
        Class c = Class.forName("dog"); //获取dog的类
        Object o = c.newInstance(); //创建对象 
        System.out.println(0); //输出o
    }  
}
```
注意一下其中 `throws ClassNotFoundException`的意思是可能找不到相应的类，将其交给调用者处理。
而且这个newInstance的函数其实是被弃用的，不使用这种方法获取函数
如果你想要输出o的类型，必须要写成`(dog)o.say()`
因为现在o是一个Object类型的对象，而不是dog类型的对象，没有相应的函数，只能转换为dog类型然后输出。
## 构造器
可以使用获取构造器的方法来获取对象的构造器
如之前dog的样例，里面的dog(String name){}就是一个构造器
因为存在重载，所以可能存在多个构造器，所以这里使用构造器的时候就需要指定传入的参数来匹配构造器
代码如下：
```java
import java.lang.reflect.Constructor;  
  
public class main {  
    public static void main(String[] args) throws Exception {  
        Class<?> c = Class.forName("dog");  
        Constructor<?> cs = c.getConstructor(String.class);  
        Object o = cs.newInstance("旺财");  
        System.out.println(o);  
    }  
}
```
这里String.class表示的是选择的构造器的参数标准，用法是直接选择的类型加上.class就能匹配
注意一下这个必须匹配的是public类型的构造器，其他的构造器不能获取
这个里面在定义class和cs的时候必须加上`<?>`，这个`<?>`代表着类型，说明我们并不知道这个类和构造器的类型是什么，需要告诉编译器这个是类型
而Object不用是因为Object是父类，用object引用创造了dog的对象，只有一种。而class和constructor有好几种类型，需要指定类型
最后要求我们引用java.lang.reflect.Constructor，这个的作用是使用构造器。
如果在dog类里面定义了dog的时候选择了private或者是没有定义共有还是私有，我们可以更更换函数使用`getDeclareConsturctor`这个来获取这个类
## 获取变量列表
需要更改所有的变量的时候，可以通过`getFields()`来获取所有的公开变量的列表
注意，只能获取public
```java
for(Field f : c.getFields()){  
    System.out.println(f);  
}
```
同样的，可以通过`getDeclaredFields()`来获取所有的包括私有的属性
## 获取方法列表
和获取变量列表差不多，区别是通过Method来获取所有公开的方法的列表
```java
for(Method m:c.getDeclaredMethods()){  
    System.out.println(m);  
}
```
## 修改属性值
可以通过
```java
Field f = c.getDeclaredField("name");  
f.setAccessible(true);  
f.set(o,"大黄");
```
来指定后去f为c.name字段
然后通过修改f的修改权限设置为可以修改
最后直接把o的这个字段修改成为大黄
## 使用指定方法
```java
Method a = c.getDeclaredMethod("say",String.class);  
a.invoke(o,"原神启动");
```
通过获取c的say字段来指定获取的方法以及匹配哪一个重载的片段
通过直接传入对象和相应的参数来进行函数的使用
# 序列化
## 反序列化
`implements Serializable`是java的序列化接口，附带在需要序列化的类的定义后面
并不需要实现任何方法，因为这个是一个空的接口
```java
public class Ser {  
    public static void main(String[] args) throws Exception{  
        dog s = new dog("旺财");  
        ObjectOutputStream oos = new ObjectOutputStream(new FileOutputStream("ser.bin"));  
        oos.writeObject(s);  
    }  
}
```
这个里面定义的`ObjectOutputStream`是对象输出流，可以将对象输出到一个指定的接口下
`FileOutputStream`是文件输出流，但是可能报文件不存在的异常，所以需要抛出文件不存在的异常
而是直接让我们自定义写入的东西
## 序列化
```java
public static Object unserializable(String path) throws Exception {  
    ObjectInputStream ois = new ObjectInputStream(new FileInputStream(path));  
    return (dog)ois.readObject();  
}
```
其中通过定义ObjectInputStream来进行获取一个输入的文件，然后通过文件输出流传入ser.bin文件
通过readObject函数读取成为Object，将内容序列化成功
## 漏洞触发方式
```java
private void readObject(ObjectInputStream in) throws IOException, ClassNotFoundException {  
    in.defaultReadObject();  
    Runtime.getRuntime().exec("calc");  
}
```
这一段函数放在定义序列化的函数里面
当一个类的对象反序列化的时候，程序会自动寻找`private readObject`的函数
这个会把你执行的`readObject`函数转换成为他这个函数执行，其中`in.defaultReadObject();`的作用就是恢复正常readObject的执行，然后替换我们自己的触发的命令
`Runtime.getRuntime().exec("calc");`这个是获取java程序的虚拟环境然后更换成程序本体的环境，传输到
# JWM加载器
## 类的生命周期
- xx.class字节码
- 加载
- 验证
- 准备
- 解析
- 初始化
- 使用
- 卸载
### 加载
1. 通过全类名获取此类的二进制字节流 类似com.xxx.Main
2. 将字节流表示的静态存储结构转换成方法区的运行时数据结构
3. 在内存中生成一个代表该类的class对象，作为方法区这些数据的访问入口
家在这一步主要是由类加载器完成的，类加载器有很多种，当我们想要加载一个类的时候，具体是哪一个类加载器是由双亲委派模型决定的。（可以打破双亲委派模型）
### 验证
验证是连接阶段的第一步，目的是确保class文件的字节流中包含的内容信息符合《java虚拟机规范》的全部约束要求
### 准备
正式为类变量分配内存并设置类变量初始值的阶段
### 解析
虚拟机将常量池内的符号引用替换成为直接引用的过程
解析动作主要针对类或接口、字段、类方法、接口方法、方法类型、方法句柄和调用限定符7类符号引用进行
也就是得到类或者字段、方法在内存中的指针或者偏移量。
### 初始化
初始化阶段是执行初始化方法`<clinit>()`方法的过程，是类加载的最后一步，这一步JVM才开始真正执行类中定义的Java程序代码（字节码）。`<clinit>()`方法是编译之后自动生成的。
### 卸载
卸载类需要满足三个要求：
该类的所有的示例对象都已被GC，也就是说堆不存在该类的实际对象
该类没有在其他任何地方被引用
### 类加载器
类加载器是一个负责加载类的对象，用于实现类加载过程中的加载这一步。每个Java类都有一个引用指向加载他的ClassLoader。
简单来说，类加载器的主要作用就是加载Java的字节码(.class文件)到JVM中（在内存中生成一个代表该类的Class对象）。字节码可以是java源程序（.java文件）经过javac编译得来，也可以是通过工具动态生成或者网络下载得来。
查看
```java
public class ClassLoaderTest {  
    public static void main(String argv[]){  
        System.out.println(dog.class.getClassLoader());  
    }  
}
```
### 类加载器的分类
#### BootStrap ClassLoader 启动类加载器
最顶层的加载类，由cpp实现，通常表现为null，并且没有父级，主要是用来加载JDK内部的库（`%JAVA_HOME%`/lib目录下的`rt.jar`、`resources.jar`、`charsets.jar`等jar包和类）以及被`-Xbootclasspath`参数指定的路径下的所有类。
#### Extension ClassLoader 扩展类加载器
主要负责加载`%JRE_HOME/lib/ext`目录下的jar包和类以及被`java.ext.dirs`系统变量所指定的路径下的所有类。
#### App ClassLoader 应用类加载器
面向用户的加载器，负责加载当前应用classpath下的所有jar包和类。
#### 自定义加载器
除了这三种加载器之外，用户还可以加入自定义的类加载器来进行扩展，以满足自己的特殊需求，比如堆Java类的字节码(`.class`文件)进行加密，加载时再利用自定义的类加载器对其解密。
## 双亲委派模型
ClassLoader类使用委托模型来搜索类和资源。每个ClassLoader实例都有一个相关的父类加载器。需要查找类或资源时，ClassLoader实例会视图亲自查找类或资源之前，将搜索类或资源的任务委托给其父类加载器。
虚拟机中被称为“bootstrape class loader”的内置加载器本身没有父类加载器，但是可以作为ClassLoader示例的父类加载器。
当我们想要打破双亲委派模型的时候可以重写LoadClass的类，如果不想打破双亲委派模型可以重写findclass的类
```java
URLClassLoader cl = new URLClassLoader(
	new URL[]{new URL("file:///S:\\share\\study\\java\\test\\")}
);
Class<?> c = cl.loadClass("Person");
Object o = c.newIntence();
```
# cc链
正常生成payload的软件是ysoserial
使用方法是