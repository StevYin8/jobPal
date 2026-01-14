# 数据库连接问题排查指南

## 问题现象
- 错误: `(2013, 'Lost connection to MySQL server during query')`
- 数据库类型: 专有网络（VPC）
- 实例ID: rm-bp1dk0emp38whi3z3

## 可能的原因

### 1. 专有网络（VPC）访问限制 ⚠️ **最可能的问题**
你的数据库是"专有网络"类型，这意味着：
- 如果数据库在VPC内，**从外网可能无法直接连接**
- 需要检查是否有**外网地址**（公网IP）
- 如果没有外网地址，需要通过：
  - VPN连接
  - 跳板机/堡垒机
  - 在同一VPC内的服务器上运行

### 2. IP白名单未配置
即使有外网地址，也需要：
- 在阿里云RDS控制台 → 数据安全性 → 白名单设置
- 添加你的公网IP地址
- 或者添加 `0.0.0.0/0`（不推荐，仅用于测试）

### 3. 外网地址未开启
检查步骤：
1. 登录阿里云RDS控制台
2. 找到实例 `rm-bp1dk0emp38whi3z3`
3. 查看"连接信息"
4. 检查是否有"外网地址"
5. 如果没有，需要：
   - 点击"申请外网地址"
   - 或者使用内网地址（需要VPN/跳板机）

## 解决方案

### 方案1: 检查并开启外网地址（推荐用于开发测试）

1. **登录阿里云RDS控制台**
   ```
   https://rds.console.aliyun.com/
   ```

2. **找到你的实例**
   - 实例ID: `rm-bp1dk0emp38whi3z3`
   - 地域: 华东1（杭州）

3. **检查连接信息**
   - 点击实例 → 连接信息
   - 查看是否有"外网地址"
   - 如果没有，点击"申请外网地址"

4. **配置IP白名单**
   - 数据安全性 → 白名单设置
   - 添加你的公网IP（可以在 https://www.whatismyip.com/ 查看）
   - 或者临时添加 `0.0.0.0/0`（仅测试用，不安全）

5. **更新连接字符串**
   - 如果外网地址不同，更新 `app/config.py` 中的 `db_url`

### 方案2: 使用内网地址（需要VPN或跳板机）

如果你有VPN或跳板机访问VPC：

1. **获取内网地址**
   - RDS控制台 → 连接信息 → 内网地址

2. **通过VPN/跳板机连接**
   - 建立VPN连接
   - 或SSH隧道到跳板机

3. **更新连接字符串**
   ```python
   db_url = "mysql+pymysql://user:pass@内网地址:3306/jobpal-backend"
   ```

### 方案3: 在服务器上运行（推荐用于生产）

如果后端服务部署在阿里云ECS上：

1. **使用内网地址**
   - ECS和RDS在同一VPC内
   - 使用内网地址连接（更快、更安全、免费）

2. **配置安全组**
   - 确保RDS安全组允许ECS访问

## 快速测试

运行以下命令测试连接：

```bash
cd /Volumes/T7/Code/JobPal/JobPal-backend
python3 scripts/diagnose_db.py
```

或者直接测试：

```bash
python3 -c "
import pymysql
try:
    conn = pymysql.connect(
        host='rm-bp1dk0emp38whi3z3.mysql.rds.aliyuncs.com',
        port=3306,
        user='stevyin8',
        password='Stev970425@',
        database='jobpal-backend',
        connect_timeout=10
    )
    print('✅ Connection successful!')
    conn.close()
except Exception as e:
    print(f'❌ Connection failed: {e}')
"
```

## 当前配置

```python
# app/config.py
db_url = "mysql+pymysql://stevyin8:Stev970425%40@rm-bp1dk0emp38whi3z3.mysql.rds.aliyuncs.com:3306/jobpal-backend"
```

**注意**: 这个地址看起来是外网地址（`.mysql.rds.aliyuncs.com`），但如果数据库是VPC且没有开启外网访问，这个地址可能无法连接。

## 下一步

1. **检查RDS控制台**，确认是否有外网地址
2. **检查IP白名单**，确保你的IP被允许
3. **如果API服务能连接**，说明配置是对的，可能是网络不稳定
4. **如果完全连不上**，需要开启外网地址或使用VPN

