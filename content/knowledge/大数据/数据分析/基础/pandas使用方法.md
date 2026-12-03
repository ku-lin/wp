---
aliases:
  - "/knowledge/03-knowledge/pandas%E4%BD%BF%E7%94%A8%E6%96%B9%E6%B3%95/"
---
# Pandas 使用方法速查

## 1. 安装

```bash
pip install pandas openpyxl
```

如果你要处理 Excel，通常还需要 `openpyxl`。

## 2. 导入

```python
import pandas as pd
```

## 3. 创建 DataFrame

### 3.1 用字典创建

```python
import pandas as pd

data = {
    "name": ["alice", "bob", "charlie"],
    "age": [18, 20, 22],
    "score": [90, 85, 95]
}

df = pd.DataFrame(data)
print(df)
```

### 3.2 用列表创建

```python
rows = [
    ["alice", 18, 90],
    ["bob", 20, 85]
]

df = pd.DataFrame(rows, columns=["name", "age", "score"])
print(df)
```

## 4. 读取文件

### 4.1 读取 CSV

```python
df = pd.read_csv("data.csv")
print(df.head())
```

### 4.2 读取 Excel

```python
df = pd.read_excel("data.xlsx")
print(df.head())
```

### 4.3 指定 sheet

```python
df = pd.read_excel("data.xlsx", sheet_name="Sheet1")
print(df.head())
```

## 5. 查看数据

```python
print(df.head())      # 前5行
print(df.tail())      # 后5行
print(df.shape)       # 行列数
print(df.columns)     # 列名
print(df.dtypes)      # 每列类型
print(df.info())      # 整体信息
print(df.describe())  # 数值统计
```

## 6. 选取数据

### 6.1 选某一列

```python
print(df["name"])
```

### 6.2 选多列

```python
print(df[["name", "score"]])
```

### 6.3 按位置取值

```python
print(df.iloc[0])        # 第1行
print(df.iloc[0, 1])     # 第1行第2列
print(df.iloc[0:3, 0:2]) # 切片
```

### 6.4 按标签取值

```python
print(df.loc[0])
print(df.loc[0, "name"])
```

## 7. 条件筛选

```python
print(df[df["age"] > 18])
print(df[df["score"] >= 90])
print(df[(df["age"] > 18) & (df["score"] > 85)])
```

## 8. 新增和修改列

### 8.1 新增列

```python
df["passed"] = df["score"] >= 60
print(df)
```

### 8.2 修改列

```python
df["score"] = df["score"] + 5
print(df)
```

### 8.3 重命名列

```python
df = df.rename(columns={"name": "username", "score": "points"})
print(df)
```

## 9. 删除数据

### 9.1 删除列

```python
df = df.drop(columns=["passed"])
print(df)
```

### 9.2 删除行

```python
df = df.drop(index=[0])
print(df)
```

## 10. 缺失值处理

```python
print(df.isnull().sum())     # 看每列空值数量
df = df.dropna()             # 删除空值行
df = df.fillna(0)            # 用0填充
df["score"] = df["score"].fillna(df["score"].mean())  # 用均值填充
```

## 11. 排序

```python
df = df.sort_values(by="score", ascending=False)
print(df)
```

## 12. 去重

```python
df = df.drop_duplicates()
print(df)
```

## 13. 分组统计

```python
result = df.groupby("age")["score"].mean()
print(result)
```

多个聚合：

```python
result = df.groupby("age").agg({
    "score": ["mean", "max", "min"],
    "name": "count"
})
print(result)
```

## 14. 合并数据

### 14.1 按列拼接

```python
df1 = pd.DataFrame({"id": [1, 2], "name": ["alice", "bob"]})
df2 = pd.DataFrame({"id": [1, 2], "score": [90, 85]})

df3 = pd.merge(df1, df2, on="id")
print(df3)
```

### 14.2 按行拼接

```python
df3 = pd.concat([df1, df2], axis=0)
print(df3)
```

## 15. 导出文件

### 15.1 导出 CSV

```python
df.to_csv("output.csv", index=False, encoding="utf-8-sig")
```

### 15.2 导出 Excel

```python
df.to_excel("output.xlsx", index=False)
```

## 16. 常见清洗操作

### 16.1 去掉前后空格

```python
df["name"] = df["name"].astype(str).str.strip()
```

### 16.2 字符串转数字

```python
df["score"] = pd.to_numeric(df["score"], errors="coerce")
```

### 16.3 时间转换

```python
df["created_at"] = pd.to_datetime(df["created_at"], errors="coerce")
print(df["created_at"].dt.year)
```

## 17. 遍历数据

一般不推荐大量遍历，优先向量化处理。

```python
for index, row in df.iterrows():
    print(index, row["name"], row["score"])
```

## 18. 实战示例

读取 Excel，筛选成绩大于 90 的数据并导出：

```python
import pandas as pd

df = pd.read_excel("students.xlsx")
df["score"] = pd.to_numeric(df["score"], errors="coerce")
result = df[df["score"] > 90]
result.to_excel("good_students.xlsx", index=False)
print(result)
```

## 19. 学习建议

建议按这个顺序学：

1. `DataFrame` 和 `Series`
2. 读取 CSV / Excel
3. 行列选择
4. 条件筛选
5. 缺失值处理
6. 分组统计
7. 合并数据
8. 导入导出

## 20. 常用一行代码

```python
df.head()
df.info()
df.describe()
df["col"]
df[["a", "b"]]
df[df["col"] > 0]
df.dropna()
df.fillna(0)
df.groupby("type").sum()
df.to_excel("result.xlsx", index=False)
```

---

如果你后面需要，我还可以继续给你补一份：

- `pandas 练习题`
- `pandas + Excel 实战`
- `pandas + mysql 联动`
