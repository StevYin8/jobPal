"""
职位类目系统 - 详尽的职位分类体系

设计原则：
1. 大类划分：按行业/职能大方向划分
2. 小类划分：按具体岗位类型划分
3. 相关性定义：哪些类目之间可以互相推荐
4. 关键词映射：每个类目对应的关键词列表

参考来源：
- 智联招聘职位分类
- 拉勾网技术岗位分类
- Boss直聘职位体系
"""

from typing import Dict, List, Set, Optional, Tuple
from dataclasses import dataclass


@dataclass
class SubCategory:
    """子类目"""
    id: str
    name: str
    keywords: List[str]
    related: List[str]  # 相关的其他子类目ID


@dataclass  
class MainCategory:
    """主类目"""
    id: str
    name: str
    sub_categories: Dict[str, SubCategory]


# ============================================================================
# 职位类目定义 - 详尽版
# ============================================================================

JOB_CATEGORY_TREE: Dict[str, MainCategory] = {
    
    # ========== 技术研发 ==========
    "tech": MainCategory(
        id="tech",
        name="技术研发",
        sub_categories={
            # --- 后端开发 ---
            "backend_java": SubCategory(
                id="backend_java",
                name="Java开发",
                keywords=[
                    "java", "jvm", "spring", "springboot", "spring boot", "spring cloud",
                    "mybatis", "hibernate", "maven", "gradle", "tomcat", "j2ee", "javaee",
                    "java开发", "java工程师", "java后端", "后端java"
                ],
                related=["backend_general", "backend_go", "backend_python", "architect", "fullstack"]
            ),
            "backend_python": SubCategory(
                id="backend_python",
                name="Python开发",
                keywords=[
                    "python", "django", "flask", "fastapi", "tornado", "celery",
                    "python开发", "python工程师", "python后端"
                ],
                related=["backend_general", "backend_java", "data_analysis", "algorithm_ml", "fullstack"]
            ),
            "backend_go": SubCategory(
                id="backend_go",
                name="Go开发",
                keywords=[
                    "go", "golang", "gin", "beego", "grpc", "go开发", "go工程师",
                    "golang开发", "golang工程师"
                ],
                related=["backend_general", "backend_java", "devops", "cloud_native"]
            ),
            "backend_php": SubCategory(
                id="backend_php",
                name="PHP开发",
                keywords=[
                    "php", "laravel", "symfony", "thinkphp", "yii", "wordpress",
                    "php开发", "php工程师"
                ],
                related=["backend_general", "fullstack", "frontend_web"]
            ),
            "backend_nodejs": SubCategory(
                id="backend_nodejs",
                name="Node.js开发",
                keywords=[
                    "node", "nodejs", "node.js", "express", "koa", "nest", "nestjs",
                    "egg", "eggjs", "node开发", "node工程师"
                ],
                related=["backend_general", "frontend_web", "fullstack"]
            ),
            "backend_cpp": SubCategory(
                id="backend_cpp",
                name="C/C++开发",
                keywords=[
                    "c++", "cpp", "c语言", "c/c++", "qt", "stl", "boost",
                    "c++开发", "c++工程师", "系统开发"
                ],
                related=["backend_general", "embedded", "game_dev", "system_dev"]
            ),
            "backend_rust": SubCategory(
                id="backend_rust",
                name="Rust开发",
                keywords=[
                    "rust", "rust开发", "rust工程师", "系统编程"
                ],
                related=["backend_cpp", "backend_go", "system_dev", "blockchain"]
            ),
            "backend_dotnet": SubCategory(
                id="backend_dotnet",
                name=".NET开发",
                keywords=[
                    ".net", "dotnet", "c#", "csharp", "asp.net", "asp", ".net core",
                    ".net开发", ".net工程师"
                ],
                related=["backend_general", "fullstack"]
            ),
            "backend_general": SubCategory(
                id="backend_general",
                name="后端开发（通用）",
                keywords=[
                    "后端", "后端开发", "服务端", "服务端开发", "后台开发",
                    "backend", "server", "api开发", "接口开发"
                ],
                related=["backend_java", "backend_python", "backend_go", "backend_php", "fullstack"]
            ),
            
            # --- 前端开发 ---
            "frontend_web": SubCategory(
                id="frontend_web",
                name="Web前端",
                keywords=[
                    "前端", "前端开发", "web前端", "frontend", "html", "css", "sass", "less",
                    "javascript", "js", "typescript", "ts", "webpack", "vite", "gulp",
                    "前端工程师", "web开发"
                ],
                related=["frontend_vue", "frontend_react", "fullstack", "frontend_h5"]
            ),
            "frontend_vue": SubCategory(
                id="frontend_vue",
                name="Vue开发",
                keywords=[
                    "vue", "vue.js", "vuejs", "vue2", "vue3", "vuex", "pinia",
                    "element", "element-ui", "element-plus", "vant", "nuxt",
                    "vue开发", "vue工程师"
                ],
                related=["frontend_web", "frontend_react", "fullstack", "frontend_h5"]
            ),
            "frontend_react": SubCategory(
                id="frontend_react",
                name="React开发",
                keywords=[
                    "react", "react.js", "reactjs", "redux", "mobx", "hooks",
                    "antd", "ant design", "next", "nextjs", "next.js",
                    "react开发", "react工程师"
                ],
                related=["frontend_web", "frontend_vue", "fullstack", "mobile_rn"]
            ),
            "frontend_h5": SubCategory(
                id="frontend_h5",
                name="H5/小程序开发",
                keywords=[
                    "h5", "h5开发", "小程序", "微信小程序", "支付宝小程序", "抖音小程序",
                    "uniapp", "uni-app", "taro", "mpvue", "wepy",
                    "小程序开发", "移动端h5"
                ],
                related=["frontend_web", "frontend_vue", "frontend_react", "mobile_hybrid"]
            ),
            
            # --- 移动开发 ---
            "mobile_ios": SubCategory(
                id="mobile_ios",
                name="iOS开发",
                keywords=[
                    "ios", "ios开发", "swift", "objective-c", "oc", "xcode",
                    "cocoapods", "苹果开发", "iphone开发", "ipad开发",
                    "ios工程师", "移动端ios"
                ],
                related=["mobile_android", "mobile_flutter", "mobile_rn", "mobile_general"]
            ),
            "mobile_android": SubCategory(
                id="mobile_android",
                name="Android开发",
                keywords=[
                    "android", "安卓", "kotlin", "android studio", "gradle",
                    "android开发", "安卓开发", "android工程师", "安卓工程师"
                ],
                related=["mobile_ios", "mobile_flutter", "mobile_rn", "mobile_general"]
            ),
            "mobile_flutter": SubCategory(
                id="mobile_flutter",
                name="Flutter开发",
                keywords=[
                    "flutter", "dart", "flutter开发", "flutter工程师",
                    "跨平台开发", "跨端开发"
                ],
                related=["mobile_ios", "mobile_android", "mobile_rn", "mobile_general"]
            ),
            "mobile_rn": SubCategory(
                id="mobile_rn",
                name="React Native开发",
                keywords=[
                    "react native", "rn", "reactnative", "rn开发",
                    "react native开发", "react native工程师"
                ],
                related=["mobile_ios", "mobile_android", "mobile_flutter", "frontend_react"]
            ),
            "mobile_harmony": SubCategory(
                id="mobile_harmony",
                name="鸿蒙开发",
                keywords=[
                    "鸿蒙", "harmonyos", "arkts", "arkui", "harmony",
                    "鸿蒙开发", "鸿蒙工程师", "华为开发"
                ],
                related=["mobile_android", "mobile_ios", "mobile_general"]
            ),
            "mobile_hybrid": SubCategory(
                id="mobile_hybrid",
                name="混合开发",
                keywords=[
                    "混合开发", "hybrid", "cordova", "ionic", "weex",
                    "移动端", "app开发"
                ],
                related=["mobile_flutter", "mobile_rn", "frontend_h5"]
            ),
            "mobile_general": SubCategory(
                id="mobile_general",
                name="移动开发（通用）",
                keywords=[
                    "移动开发", "客户端开发", "app开发", "移动端开发",
                    "客户端", "移动端", "手机开发"
                ],
                related=["mobile_ios", "mobile_android", "mobile_flutter", "mobile_rn"]
            ),
            
            # --- 全栈开发 ---
            "fullstack": SubCategory(
                id="fullstack",
                name="全栈开发",
                keywords=[
                    "全栈", "fullstack", "full-stack", "full stack",
                    "前后端", "全栈开发", "全栈工程师"
                ],
                related=["backend_general", "frontend_web", "backend_nodejs"]
            ),
            
            # --- 算法/AI ---
            "algorithm_ml": SubCategory(
                id="algorithm_ml",
                name="机器学习算法",
                keywords=[
                    "机器学习", "ml", "machine learning", "深度学习", "deep learning",
                    "tensorflow", "pytorch", "keras", "scikit-learn",
                    "算法工程师", "ml工程师"
                ],
                related=["algorithm_nlp", "algorithm_cv", "algorithm_rec", "data_science"]
            ),
            "algorithm_nlp": SubCategory(
                id="algorithm_nlp",
                name="NLP算法",
                keywords=[
                    "nlp", "自然语言处理", "文本处理", "bert", "gpt", "transformer",
                    "llm", "大模型", "大语言模型", "chatgpt", "对话系统",
                    "nlp工程师", "nlp算法"
                ],
                related=["algorithm_ml", "algorithm_rec", "ai_general"]
            ),
            "algorithm_cv": SubCategory(
                id="algorithm_cv",
                name="计算机视觉算法",
                keywords=[
                    "cv", "计算机视觉", "图像处理", "视觉算法", "opencv",
                    "目标检测", "图像识别", "人脸识别", "ocr",
                    "cv工程师", "视觉工程师"
                ],
                related=["algorithm_ml", "ai_general"]
            ),
            "algorithm_rec": SubCategory(
                id="algorithm_rec",
                name="推荐算法",
                keywords=[
                    "推荐算法", "推荐系统", "搜索算法", "排序算法",
                    "个性化推荐", "协同过滤", "embedding",
                    "推荐工程师"
                ],
                related=["algorithm_ml", "algorithm_nlp", "data_science"]
            ),
            "ai_general": SubCategory(
                id="ai_general",
                name="AI/人工智能（通用）",
                keywords=[
                    "ai", "人工智能", "artificial intelligence",
                    "ai工程师", "人工智能工程师"
                ],
                related=["algorithm_ml", "algorithm_nlp", "algorithm_cv"]
            ),
            
            # --- 数据 ---
            "data_analysis": SubCategory(
                id="data_analysis",
                name="数据分析",
                keywords=[
                    "数据分析", "数据分析师", "data analyst", "bi", "商业分析",
                    "sql", "excel", "tableau", "powerbi", "数据运营"
                ],
                related=["data_science", "data_warehouse", "product_data"]
            ),
            "data_science": SubCategory(
                id="data_science",
                name="数据科学",
                keywords=[
                    "数据科学", "data scientist", "数据科学家", "统计分析",
                    "数据挖掘", "data mining"
                ],
                related=["data_analysis", "algorithm_ml", "data_warehouse"]
            ),
            "data_warehouse": SubCategory(
                id="data_warehouse",
                name="数据仓库/大数据",
                keywords=[
                    "数据仓库", "数仓", "etl", "大数据", "big data",
                    "hadoop", "spark", "flink", "hive", "presto", "clickhouse",
                    "数据开发", "数据工程", "大数据开发", "大数据工程师"
                ],
                related=["data_analysis", "data_science", "backend_java"]
            ),
            
            # --- 运维/DevOps ---
            "devops": SubCategory(
                id="devops",
                name="DevOps工程师",
                keywords=[
                    "devops", "cicd", "ci/cd", "jenkins", "gitlab ci",
                    "devops工程师", "持续集成", "持续部署"
                ],
                related=["sre", "ops_linux", "cloud_native"]
            ),
            "sre": SubCategory(
                id="sre",
                name="SRE/稳定性工程",
                keywords=[
                    "sre", "site reliability", "稳定性", "可用性",
                    "sre工程师", "稳定性工程师"
                ],
                related=["devops", "ops_linux", "backend_general"]
            ),
            "ops_linux": SubCategory(
                id="ops_linux",
                name="运维工程师",
                keywords=[
                    "运维", "linux运维", "系统运维", "网络运维",
                    "linux", "shell", "ansible", "puppet",
                    "运维工程师", "ops"
                ],
                related=["devops", "sre", "ops_dba", "cloud_native"]
            ),
            "ops_dba": SubCategory(
                id="ops_dba",
                name="DBA/数据库管理",
                keywords=[
                    "dba", "数据库管理", "mysql", "postgresql", "oracle",
                    "mongodb", "redis", "数据库运维", "dba工程师"
                ],
                related=["ops_linux", "backend_general", "data_warehouse"]
            ),
            "cloud_native": SubCategory(
                id="cloud_native",
                name="云原生/容器",
                keywords=[
                    "云原生", "cloud native", "kubernetes", "k8s", "docker",
                    "容器", "微服务", "service mesh", "istio",
                    "云原生工程师", "容器工程师"
                ],
                related=["devops", "sre", "backend_go", "architect"]
            ),
            
            # --- 测试 ---
            "test_manual": SubCategory(
                id="test_manual",
                name="功能测试",
                keywords=[
                    "测试", "功能测试", "手工测试", "黑盒测试",
                    "测试工程师", "qa", "quality assurance"
                ],
                related=["test_auto", "test_performance"]
            ),
            "test_auto": SubCategory(
                id="test_auto",
                name="自动化测试",
                keywords=[
                    "自动化测试", "测试开发", "selenium", "appium", "pytest",
                    "自动化测试工程师", "测试开发工程师", "sdet"
                ],
                related=["test_manual", "test_performance", "backend_python"]
            ),
            "test_performance": SubCategory(
                id="test_performance",
                name="性能测试",
                keywords=[
                    "性能测试", "压力测试", "负载测试", "jmeter", "locust",
                    "性能测试工程师"
                ],
                related=["test_auto", "test_manual", "sre"]
            ),
            
            # --- 安全 ---
            "security": SubCategory(
                id="security",
                name="安全工程师",
                keywords=[
                    "安全", "信息安全", "网络安全", "渗透测试", "安全测试",
                    "web安全", "应用安全", "安全工程师", "安全专家"
                ],
                related=["ops_linux", "backend_general"]
            ),
            
            # --- 架构/管理 ---
            "architect": SubCategory(
                id="architect",
                name="架构师",
                keywords=[
                    "架构师", "系统架构", "技术架构", "解决方案架构",
                    "architect", "系统设计", "架构设计"
                ],
                related=["backend_general", "tech_lead", "cloud_native"]
            ),
            "tech_lead": SubCategory(
                id="tech_lead",
                name="技术管理",
                keywords=[
                    "技术总监", "cto", "技术经理", "技术负责人", "技术主管",
                    "team lead", "tech lead", "技术leader", "研发经理"
                ],
                related=["architect", "backend_general", "frontend_web"]
            ),
            
            # --- 嵌入式/硬件 ---
            "embedded": SubCategory(
                id="embedded",
                name="嵌入式开发",
                keywords=[
                    "嵌入式", "embedded", "单片机", "mcu", "stm32", "arm",
                    "rtos", "嵌入式开发", "嵌入式工程师", "固件开发"
                ],
                related=["backend_cpp", "iot", "hardware_dev"]
            ),
            "iot": SubCategory(
                id="iot",
                name="物联网开发",
                keywords=[
                    "iot", "物联网", "智能硬件", "智能家居",
                    "iot工程师", "物联网工程师"
                ],
                related=["embedded", "backend_general", "mobile_general"]
            ),
            "hardware_dev": SubCategory(
                id="hardware_dev",
                name="硬件开发",
                keywords=[
                    "硬件", "硬件开发", "硬件工程师", "电路设计", "pcb",
                    "fpga", "asic", "芯片设计"
                ],
                related=["embedded"]
            ),
            
            # --- 游戏开发 ---
            "game_dev": SubCategory(
                id="game_dev",
                name="游戏开发",
                keywords=[
                    "游戏开发", "游戏客户端", "unity", "unreal", "u3d", "ue4", "ue5",
                    "cocos", "cocos2d", "游戏引擎", "游戏程序"
                ],
                related=["backend_cpp", "mobile_general", "frontend_web"]
            ),
            "game_server": SubCategory(
                id="game_server",
                name="游戏服务端",
                keywords=[
                    "游戏服务端", "游戏后端", "游戏服务器",
                    "游戏后台开发"
                ],
                related=["game_dev", "backend_cpp", "backend_go"]
            ),
            
            # --- 区块链 ---
            "blockchain": SubCategory(
                id="blockchain",
                name="区块链开发",
                keywords=[
                    "区块链", "blockchain", "智能合约", "solidity", "web3",
                    "以太坊", "ethereum", "defi", "nft",
                    "区块链开发", "区块链工程师"
                ],
                related=["backend_go", "backend_rust", "backend_nodejs"]
            ),
            
            # --- 系统开发 ---
            "system_dev": SubCategory(
                id="system_dev",
                name="系统开发",
                keywords=[
                    "系统开发", "底层开发", "操作系统", "驱动开发",
                    "内核开发", "系统编程"
                ],
                related=["backend_cpp", "backend_rust", "ops_linux"]
            ),
        }
    ),
    
    # ========== 产品 ==========
    "product": MainCategory(
        id="product",
        name="产品",
        sub_categories={
            "product_manager": SubCategory(
                id="product_manager",
                name="产品经理",
                keywords=[
                    "产品经理", "pm", "product manager", "产品", "需求分析",
                    "产品规划", "产品设计", "prd"
                ],
                related=["product_owner", "product_operation", "product_data"]
            ),
            "product_owner": SubCategory(
                id="product_owner",
                name="产品负责人",
                keywords=[
                    "产品总监", "产品负责人", "产品leader", "po", "product owner",
                    "cpo", "产品VP"
                ],
                related=["product_manager"]
            ),
            "product_operation": SubCategory(
                id="product_operation",
                name="产品运营",
                keywords=[
                    "产品运营", "产品策略", "产品迭代"
                ],
                related=["product_manager", "operation_general"]
            ),
            "product_data": SubCategory(
                id="product_data",
                name="数据产品经理",
                keywords=[
                    "数据产品", "数据产品经理", "数据pm", "bi产品",
                    "数据平台产品"
                ],
                related=["product_manager", "data_analysis"]
            ),
            "product_b": SubCategory(
                id="product_b",
                name="B端产品经理",
                keywords=[
                    "b端产品", "tob产品", "企业产品", "saas产品",
                    "后台产品", "中台产品"
                ],
                related=["product_manager"]
            ),
            "product_c": SubCategory(
                id="product_c",
                name="C端产品经理",
                keywords=[
                    "c端产品", "toc产品", "用户产品", "消费者产品",
                    "app产品"
                ],
                related=["product_manager"]
            ),
            "product_ai": SubCategory(
                id="product_ai",
                name="AI产品经理",
                keywords=[
                    "ai产品", "ai产品经理", "人工智能产品", "算法产品",
                    "智能产品"
                ],
                related=["product_manager", "algorithm_ml"]
            ),
            "product_growth": SubCategory(
                id="product_growth",
                name="增长产品经理",
                keywords=[
                    "增长产品", "增长pm", "growth pm", "用户增长产品"
                ],
                related=["product_manager", "operation_growth"]
            ),
            "product_hardware": SubCategory(
                id="product_hardware",
                name="硬件产品经理",
                keywords=[
                    "硬件产品", "硬件pm", "智能硬件产品", "iot产品"
                ],
                related=["product_manager", "iot"]
            ),
        }
    ),
    
    # ========== 设计 ==========
    "design": MainCategory(
        id="design",
        name="设计",
        sub_categories={
            "design_ui": SubCategory(
                id="design_ui",
                name="UI设计师",
                keywords=[
                    "ui", "ui设计", "界面设计", "视觉设计", "gui",
                    "ui设计师", "视觉设计师", "界面设计师"
                ],
                related=["design_ux", "design_visual", "design_product"]
            ),
            "design_ux": SubCategory(
                id="design_ux",
                name="UX设计师",
                keywords=[
                    "ux", "ux设计", "用户体验", "交互设计", "用户研究",
                    "ux设计师", "交互设计师", "用户体验设计师"
                ],
                related=["design_ui", "design_product", "product_manager"]
            ),
            "design_product": SubCategory(
                id="design_product",
                name="产品设计师",
                keywords=[
                    "产品设计", "产品设计师", "ui/ux", "uiux"
                ],
                related=["design_ui", "design_ux", "product_manager"]
            ),
            "design_visual": SubCategory(
                id="design_visual",
                name="平面/视觉设计",
                keywords=[
                    "平面设计", "视觉设计师", "品牌设计", "海报设计",
                    "平面设计师", "美工"
                ],
                related=["design_ui", "design_brand"]
            ),
            "design_brand": SubCategory(
                id="design_brand",
                name="品牌设计",
                keywords=[
                    "品牌设计", "品牌设计师", "vi设计", "logo设计",
                    "品牌视觉"
                ],
                related=["design_visual"]
            ),
            "design_motion": SubCategory(
                id="design_motion",
                name="动效设计",
                keywords=[
                    "动效设计", "动画设计", "ae", "motion", "lottie",
                    "动效设计师", "动画设计师"
                ],
                related=["design_ui", "design_visual", "content_video"]
            ),
            "design_3d": SubCategory(
                id="design_3d",
                name="3D设计",
                keywords=[
                    "3d设计", "三维设计", "c4d", "blender", "maya", "3dmax",
                    "3d设计师", "三维设计师"
                ],
                related=["design_visual", "game_dev"]
            ),
            "design_illustration": SubCategory(
                id="design_illustration",
                name="插画设计",
                keywords=[
                    "插画", "插画师", "原画", "概念设计", "手绘"
                ],
                related=["design_visual", "game_dev"]
            ),
            "design_game": SubCategory(
                id="design_game",
                name="游戏美术",
                keywords=[
                    "游戏美术", "游戏ui", "游戏原画", "场景设计", "角色设计"
                ],
                related=["game_dev", "design_3d", "design_illustration"]
            ),
            "design_leader": SubCategory(
                id="design_leader",
                name="设计管理",
                keywords=[
                    "设计总监", "设计经理", "设计负责人", "设计leader",
                    "创意总监", "art director"
                ],
                related=["design_ui", "design_ux", "design_visual"]
            ),
        }
    ),
    
    # ========== 运营 ==========
    "operation": MainCategory(
        id="operation",
        name="运营",
        sub_categories={
            "operation_general": SubCategory(
                id="operation_general",
                name="运营（通用）",
                keywords=[
                    "运营", "互联网运营", "运营专员", "运营经理"
                ],
                related=["operation_user", "operation_content", "operation_product"]
            ),
            "operation_user": SubCategory(
                id="operation_user",
                name="用户运营",
                keywords=[
                    "用户运营", "会员运营", "社群运营", "私域运营",
                    "用户增长", "用户留存"
                ],
                related=["operation_general", "operation_growth", "operation_community"]
            ),
            "operation_content": SubCategory(
                id="operation_content",
                name="内容运营",
                keywords=[
                    "内容运营", "内容策划", "内容编辑", "内容营销"
                ],
                related=["operation_general", "content_editor", "operation_media"]
            ),
            "operation_product": SubCategory(
                id="operation_product",
                name="产品运营",
                keywords=[
                    "产品运营", "app运营", "平台运营"
                ],
                related=["operation_general", "product_manager"]
            ),
            "operation_activity": SubCategory(
                id="operation_activity",
                name="活动运营",
                keywords=[
                    "活动运营", "活动策划", "活动执行", "线上活动", "营销活动"
                ],
                related=["operation_general", "marketing_general"]
            ),
            "operation_data": SubCategory(
                id="operation_data",
                name="数据运营",
                keywords=[
                    "数据运营", "运营分析", "策略运营"
                ],
                related=["operation_general", "data_analysis"]
            ),
            "operation_growth": SubCategory(
                id="operation_growth",
                name="增长运营",
                keywords=[
                    "增长运营", "用户增长", "growth", "增长黑客",
                    "裂变运营", "拉新"
                ],
                related=["operation_user", "product_growth", "marketing_general"]
            ),
            "operation_community": SubCategory(
                id="operation_community",
                name="社区/社群运营",
                keywords=[
                    "社区运营", "社群运营", "论坛运营", "粉丝运营",
                    "kol运营", "达人运营"
                ],
                related=["operation_user", "operation_content"]
            ),
            "operation_media": SubCategory(
                id="operation_media",
                name="新媒体运营",
                keywords=[
                    "新媒体运营", "自媒体运营", "公众号运营", "微博运营",
                    "抖音运营", "小红书运营", "b站运营"
                ],
                related=["operation_content", "content_editor", "marketing_social"]
            ),
            "operation_ecommerce": SubCategory(
                id="operation_ecommerce",
                name="电商运营",
                keywords=[
                    "电商运营", "淘宝运营", "天猫运营", "京东运营",
                    "店铺运营", "直播运营", "带货"
                ],
                related=["operation_general", "marketing_general"]
            ),
            "operation_game": SubCategory(
                id="operation_game",
                name="游戏运营",
                keywords=[
                    "游戏运营", "游戏策划", "游戏发行", "游戏推广"
                ],
                related=["operation_general", "game_dev"]
            ),
            "operation_leader": SubCategory(
                id="operation_leader",
                name="运营管理",
                keywords=[
                    "运营总监", "运营经理", "运营负责人", "coo"
                ],
                related=["operation_general"]
            ),
        }
    ),
    
    # ========== 市场营销 ==========
    "marketing": MainCategory(
        id="marketing",
        name="市场营销",
        sub_categories={
            "marketing_general": SubCategory(
                id="marketing_general",
                name="市场营销（通用）",
                keywords=[
                    "市场", "营销", "marketing", "市场专员", "市场经理"
                ],
                related=["marketing_brand", "marketing_digital", "operation_general"]
            ),
            "marketing_brand": SubCategory(
                id="marketing_brand",
                name="品牌营销",
                keywords=[
                    "品牌", "品牌营销", "品牌推广", "品牌策划", "公关",
                    "pr", "brand"
                ],
                related=["marketing_general", "design_brand"]
            ),
            "marketing_digital": SubCategory(
                id="marketing_digital",
                name="数字营销",
                keywords=[
                    "数字营销", "digital marketing", "效果营销", "投放",
                    "广告投放", "sem", "信息流"
                ],
                related=["marketing_general", "marketing_seo"]
            ),
            "marketing_seo": SubCategory(
                id="marketing_seo",
                name="SEO/SEM",
                keywords=[
                    "seo", "sem", "搜索引擎优化", "搜索引擎营销",
                    "关键词优化", "竞价"
                ],
                related=["marketing_digital", "marketing_general"]
            ),
            "marketing_social": SubCategory(
                id="marketing_social",
                name="社交媒体营销",
                keywords=[
                    "社交媒体", "社会化营销", "社交营销", "social media",
                    "kol营销", "网红营销", "达人营销"
                ],
                related=["marketing_general", "operation_media"]
            ),
            "marketing_content": SubCategory(
                id="marketing_content",
                name="内容营销",
                keywords=[
                    "内容营销", "content marketing", "营销文案"
                ],
                related=["marketing_general", "content_copywriter"]
            ),
            "marketing_event": SubCategory(
                id="marketing_event",
                name="市场活动",
                keywords=[
                    "市场活动", "活动策划", "会展", "展会", "线下活动"
                ],
                related=["marketing_general", "operation_activity"]
            ),
            "marketing_leader": SubCategory(
                id="marketing_leader",
                name="市场管理",
                keywords=[
                    "市场总监", "营销总监", "cmo", "市场负责人", "vp市场"
                ],
                related=["marketing_general"]
            ),
        }
    ),
    
    # ========== 销售/商务 ==========
    "sales": MainCategory(
        id="sales",
        name="销售/商务",
        sub_categories={
            "sales_general": SubCategory(
                id="sales_general",
                name="销售（通用）",
                keywords=[
                    "销售", "sales", "销售代表", "销售经理", "客户经理"
                ],
                related=["sales_bd", "sales_account"]
            ),
            "sales_bd": SubCategory(
                id="sales_bd",
                name="商务拓展",
                keywords=[
                    "bd", "商务", "商务拓展", "商务合作", "渠道",
                    "business development", "合作"
                ],
                related=["sales_general", "sales_account"]
            ),
            "sales_account": SubCategory(
                id="sales_account",
                name="大客户销售",
                keywords=[
                    "大客户", "kam", "key account", "企业销售", "b2b销售",
                    "政企销售", "大客户经理"
                ],
                related=["sales_general", "sales_bd"]
            ),
            "sales_channel": SubCategory(
                id="sales_channel",
                name="渠道销售",
                keywords=[
                    "渠道销售", "渠道经理", "分销", "代理商"
                ],
                related=["sales_general"]
            ),
            "sales_overseas": SubCategory(
                id="sales_overseas",
                name="海外销售",
                keywords=[
                    "海外销售", "外贸", "国际销售", "出口",
                    "overseas sales"
                ],
                related=["sales_general"]
            ),
            "sales_leader": SubCategory(
                id="sales_leader",
                name="销售管理",
                keywords=[
                    "销售总监", "销售负责人", "销售vp", "商务总监"
                ],
                related=["sales_general"]
            ),
        }
    ),
    
    # ========== 内容创作 ==========
    "content": MainCategory(
        id="content",
        name="内容创作",
        sub_categories={
            "content_editor": SubCategory(
                id="content_editor",
                name="编辑",
                keywords=[
                    "编辑", "内容编辑", "网站编辑", "app编辑", "资讯编辑"
                ],
                related=["content_copywriter", "operation_content"]
            ),
            "content_copywriter": SubCategory(
                id="content_copywriter",
                name="文案策划",
                keywords=[
                    "文案", "文案策划", "创意文案", "品牌文案", "广告文案",
                    "copywriter"
                ],
                related=["content_editor", "marketing_content"]
            ),
            "content_writer": SubCategory(
                id="content_writer",
                name="写作/撰稿",
                keywords=[
                    "写作", "撰稿", "撰稿人", "专栏作家", "作者"
                ],
                related=["content_editor", "content_copywriter"]
            ),
            "content_video": SubCategory(
                id="content_video",
                name="视频创作",
                keywords=[
                    "视频", "视频编辑", "视频剪辑", "剪辑师", "后期",
                    "短视频", "vlog", "pr", "fcpx", "达芬奇"
                ],
                related=["content_photography", "design_motion", "operation_media"]
            ),
            "content_photography": SubCategory(
                id="content_photography",
                name="摄影/摄像",
                keywords=[
                    "摄影", "摄影师", "摄像", "摄像师", "拍摄"
                ],
                related=["content_video"]
            ),
            "content_translation": SubCategory(
                id="content_translation",
                name="翻译",
                keywords=[
                    "翻译", "英语翻译", "日语翻译", "本地化", "localization"
                ],
                related=["content_editor"]
            ),
        }
    ),
    
    # ========== 人力资源 ==========
    "hr": MainCategory(
        id="hr",
        name="人力资源",
        sub_categories={
            "hr_general": SubCategory(
                id="hr_general",
                name="人力资源（通用）",
                keywords=[
                    "人力资源", "hr", "人事", "hrbp"
                ],
                related=["hr_recruit", "hr_training"]
            ),
            "hr_recruit": SubCategory(
                id="hr_recruit",
                name="招聘",
                keywords=[
                    "招聘", "招聘专员", "招聘经理", "猎头", "headhunter",
                    "talent acquisition"
                ],
                related=["hr_general"]
            ),
            "hr_training": SubCategory(
                id="hr_training",
                name="培训发展",
                keywords=[
                    "培训", "培训专员", "培训经理", "人才发展", "组织发展",
                    "od", "ld"
                ],
                related=["hr_general"]
            ),
            "hr_comp": SubCategory(
                id="hr_comp",
                name="薪酬绩效",
                keywords=[
                    "薪酬", "绩效", "c&b", "薪酬福利", "绩效考核"
                ],
                related=["hr_general"]
            ),
            "hr_leader": SubCategory(
                id="hr_leader",
                name="人力资源管理",
                keywords=[
                    "hrd", "hr总监", "人力资源总监", "chro", "人力负责人"
                ],
                related=["hr_general"]
            ),
        }
    ),
    
    # ========== 财务/法务 ==========
    "finance": MainCategory(
        id="finance",
        name="财务/法务/行政",
        sub_categories={
            "finance_accounting": SubCategory(
                id="finance_accounting",
                name="会计",
                keywords=[
                    "会计", "出纳", "总账", "成本会计", "财务会计"
                ],
                related=["finance_general", "finance_tax"]
            ),
            "finance_general": SubCategory(
                id="finance_general",
                name="财务",
                keywords=[
                    "财务", "财务分析", "财务经理", "财务专员", "fp&a"
                ],
                related=["finance_accounting"]
            ),
            "finance_tax": SubCategory(
                id="finance_tax",
                name="税务",
                keywords=[
                    "税务", "税务专员", "税务经理", "税务筹划"
                ],
                related=["finance_accounting"]
            ),
            "finance_audit": SubCategory(
                id="finance_audit",
                name="审计",
                keywords=[
                    "审计", "内审", "外审", "审计师"
                ],
                related=["finance_general"]
            ),
            "legal": SubCategory(
                id="legal",
                name="法务",
                keywords=[
                    "法务", "法律", "律师", "合规", "法务经理",
                    "知识产权", "合同"
                ],
                related=[]
            ),
            "admin": SubCategory(
                id="admin",
                name="行政",
                keywords=[
                    "行政", "行政专员", "行政经理", "前台", "办公室管理"
                ],
                related=["hr_general"]
            ),
            "finance_leader": SubCategory(
                id="finance_leader",
                name="财务管理",
                keywords=[
                    "财务总监", "cfo", "财务负责人", "财务vp"
                ],
                related=["finance_general"]
            ),
        }
    ),
    
    # ========== 客服/支持 ==========
    "support": MainCategory(
        id="support",
        name="客服/支持",
        sub_categories={
            "customer_service": SubCategory(
                id="customer_service",
                name="客服",
                keywords=[
                    "客服", "客户服务", "在线客服", "电话客服", "售后"
                ],
                related=["tech_support"]
            ),
            "tech_support": SubCategory(
                id="tech_support",
                name="技术支持",
                keywords=[
                    "技术支持", "售前", "售后技术", "实施", "交付",
                    "解决方案", "it支持"
                ],
                related=["customer_service", "backend_general"]
            ),
        }
    ),
    
    # ========== 教育培训 ==========
    "education": MainCategory(
        id="education",
        name="教育培训",
        sub_categories={
            "edu_teacher": SubCategory(
                id="edu_teacher",
                name="教师/讲师",
                keywords=[
                    "教师", "讲师", "老师", "培训师", "教学"
                ],
                related=["edu_course"]
            ),
            "edu_course": SubCategory(
                id="edu_course",
                name="课程设计",
                keywords=[
                    "课程设计", "教研", "课程开发", "内容研发"
                ],
                related=["edu_teacher", "content_editor"]
            ),
        }
    ),
}


# ============================================================================
# 地区/城市分类
# ============================================================================

# 中国城市分组
CHINA_CITIES = {
    # 一线城市
    "tier1": ["北京", "上海", "广州", "深圳"],
    
    # 新一线城市
    "new_tier1": [
        "杭州", "成都", "重庆", "武汉", "西安", "苏州", "南京", "天津",
        "郑州", "长沙", "东莞", "佛山", "宁波", "青岛", "沈阳"
    ],
    
    # 二线城市
    "tier2": [
        "合肥", "昆明", "厦门", "大连", "福州", "无锡", "济南", "哈尔滨",
        "温州", "石家庄", "南宁", "长春", "泉州", "南昌", "贵阳", "太原",
        "金华", "常州", "珠海", "惠州", "嘉兴", "南通", "中山", "烟台"
    ],
    
    # 其他城市
    "other": [],  # 动态添加
}

# 所有中国城市（扁平化）
ALL_CHINA_CITIES = set(
    CHINA_CITIES["tier1"] + 
    CHINA_CITIES["new_tier1"] + 
    CHINA_CITIES["tier2"]
)

# 海外地区
OVERSEAS_REGIONS = {
    "美国": ["硅谷", "旧金山", "纽约", "洛杉矶", "西雅图", "波士顿", "芝加哥", "美国"],
    "欧洲": ["伦敦", "柏林", "巴黎", "阿姆斯特丹", "都柏林", "欧洲", "英国", "德国", "法国"],
    "亚洲": ["东京", "新加坡", "香港", "台北", "首尔", "日本", "韩国", "台湾"],
    "东南亚": ["曼谷", "胡志明", "雅加达", "马尼拉", "吉隆坡"],
    "澳洲": ["悉尼", "墨尔本", "澳大利亚"],
}

# 远程工作关键词
REMOTE_KEYWORDS = ["远程", "remote", "在家办公", "居家办公", "wfh", "全球远程", "全球"]


# ============================================================================
# 工具函数
# ============================================================================

class JobCategoryMatcher:
    """职位类目匹配器"""
    
    def __init__(self):
        # 构建关键词到类目的映射（加速查找）
        self.keyword_to_category: Dict[str, Tuple[str, str]] = {}
        self._build_keyword_index()
    
    def _build_keyword_index(self):
        """构建关键词索引"""
        for main_id, main_cat in JOB_CATEGORY_TREE.items():
            for sub_id, sub_cat in main_cat.sub_categories.items():
                for keyword in sub_cat.keywords:
                    self.keyword_to_category[keyword.lower()] = (main_id, sub_id)
    
    def detect_category(self, text: str) -> Optional[Tuple[str, str]]:
        """
        检测文本属于哪个类目
        
        Returns:
            (main_category_id, sub_category_id) 或 None
        """
        if not text:
            return None
        
        text_lower = text.lower()
        
        # 优先精确匹配
        for keyword, category in self.keyword_to_category.items():
            if keyword in text_lower:
                return category
        
        return None
    
    def get_related_categories(self, sub_category_id: str) -> Set[str]:
        """获取相关的子类目ID列表"""
        for main_cat in JOB_CATEGORY_TREE.values():
            if sub_category_id in main_cat.sub_categories:
                sub_cat = main_cat.sub_categories[sub_category_id]
                return set(sub_cat.related)
        return set()
    
    def is_category_related(self, cat1: Tuple[str, str], cat2: Tuple[str, str]) -> bool:
        """
        判断两个类目是否相关
        
        Args:
            cat1: (main_id, sub_id)
            cat2: (main_id, sub_id)
        
        Returns:
            True 如果相关，False 如果不相关
        """
        if cat1 is None or cat2 is None:
            return True  # 无法判断时默认相关
        
        main1, sub1 = cat1
        main2, sub2 = cat2
        
        # 同一子类目
        if sub1 == sub2:
            return True
        
        # 同一大类
        if main1 == main2:
            return True
        
        # 检查是否在相关列表中
        related1 = self.get_related_categories(sub1)
        related2 = self.get_related_categories(sub2)
        
        return sub2 in related1 or sub1 in related2
    
    def get_category_keywords(self, sub_category_id: str) -> List[str]:
        """获取类目的所有关键词"""
        for main_cat in JOB_CATEGORY_TREE.values():
            if sub_category_id in main_cat.sub_categories:
                return main_cat.sub_categories[sub_category_id].keywords
        return []
    
    def expand_keywords(self, keyword: str) -> List[str]:
        """扩展关键词（获取同义词）"""
        if not keyword:
            return []
        
        keyword_lower = keyword.lower()
        result = {keyword_lower}
        
        # 查找该关键词所属的类目
        category = self.detect_category(keyword)
        if category:
            _, sub_id = category
            # 获取该类目的所有关键词
            all_keywords = self.get_category_keywords(sub_id)
            # 只添加相似的关键词（避免过度扩展）
            for kw in all_keywords:
                if keyword_lower in kw.lower() or kw.lower() in keyword_lower:
                    result.add(kw.lower())
        
        return list(result)


class CityMatcher:
    """城市匹配器"""
    
    @staticmethod
    def is_china_city(city: str) -> bool:
        """判断是否是中国城市"""
        if not city:
            return False
        
        # 检查是否在已知城市列表
        if city in ALL_CHINA_CITIES:
            return True
        
        # 检查是否包含省份后缀
        china_suffixes = ["省", "市", "区", "县"]
        for suffix in china_suffixes:
            if city.endswith(suffix):
                return True
        
        # 检查是否在海外地区
        for region, cities in OVERSEAS_REGIONS.items():
            if city in cities:
                return False
        
        # 默认认为是中国城市
        return True
    
    @staticmethod
    def is_overseas_city(city: str) -> bool:
        """判断是否是海外城市"""
        if not city:
            return False
        
        for region, cities in OVERSEAS_REGIONS.items():
            if city in cities:
                return True
        
        return False
    
    @staticmethod
    def is_remote(city: str) -> bool:
        """判断是否是远程工作"""
        if not city:
            return False
        
        city_lower = city.lower()
        for keyword in REMOTE_KEYWORDS:
            if keyword in city_lower:
                return True
        return False
    
    @staticmethod
    def get_city_region(city: str) -> Optional[str]:
        """获取城市所属地区（用于跨国判断）"""
        if not city:
            return None
        
        if CityMatcher.is_remote(city):
            return "remote"
        
        if CityMatcher.is_china_city(city):
            return "china"
        
        for region, cities in OVERSEAS_REGIONS.items():
            if city in cities:
                return region
        
        return "unknown"
    
    @staticmethod
    def is_same_region(city1: str, city2: str) -> bool:
        """
        判断两个城市是否在同一地区（不跨国）
        
        远程工作与任何地区都兼容
        """
        if CityMatcher.is_remote(city1) or CityMatcher.is_remote(city2):
            return True
        
        region1 = CityMatcher.get_city_region(city1)
        region2 = CityMatcher.get_city_region(city2)
        
        # 如果都是中国城市
        if region1 == "china" and region2 == "china":
            return True
        
        # 如果都是海外同一地区
        if region1 == region2:
            return True
        
        return False
    
    @staticmethod
    def calculate_city_priority(job_city: str, user_cities: List[str]) -> int:
        """
        计算城市优先级
        
        Returns:
            0: 完全匹配（优先级最高）
            1: 远程工作
            2: 同一地区其他城市
            99: 跨国（不推荐）
        """
        if not job_city:
            return 50  # 无城市信息
        
        # 检查远程
        if CityMatcher.is_remote(job_city):
            return 1  # 远程优先级高
        
        if not user_cities:
            return 50  # 用户无城市偏好
        
        # 检查完全匹配
        for user_city in user_cities:
            if user_city in job_city or job_city in user_city:
                return 0  # 完全匹配
        
        # 检查是否同一地区（不跨国）
        for user_city in user_cities:
            if CityMatcher.is_same_region(job_city, user_city):
                return 2  # 同地区
        
        return 99  # 跨国


# 创建单例
category_matcher = JobCategoryMatcher()
city_matcher = CityMatcher()

