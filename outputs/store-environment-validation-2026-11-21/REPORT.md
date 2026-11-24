# 独立最小App的StoreKit环境读回

为分离JobPal业务服务与原生测试环境，新建独立本地SwiftUI宿主`com.stev.local.StoreRuntimeProbe`，首次安装前确认该bundle无既有容器；仅在自有iOS26.4模拟器AE7F执行。实际5份输入归档在host-source，SHA在minimal-store-v2-source-sha256.json；v2指输入准备版本，实际原生轮次名为minimal-store-v1。

`minimal-store-v1`终态**0通过/1失败/0跳过，退出65**。同一SKTestSession reset后先写disableDialogs=false并读回false，再写true实际仍读false；写storefront=CHN实际读回空串，写locale=zh_CN实际读回en_US；交易数始终0。原生附加JSON见native-readback.json。未查询Product、未进入购买、未写账号或Pro状态。

这在不包含JobPal业务服务的独立宿主中复现了基本配置写入/读回失败，范围限定为本机原生CLI、CODE_SIGNING_ALLOWED=NO及此模拟器。不能据此证明具体签名原因、整个系统损坏或IDE最小宿主同样失败；最小宿主尚未执行IDE路径。原JobPal的三个IDE对照失败另见`../ide-store-validation-2026-11-21/REPORT.md`，不与本轮混为一次执行。

复制的Configuration.storekit与主工程原配置逐字节一致，主工程SKU、价格及读回门禁未改。JobPal偏好文件字节及空Documents保持，产品源码和六份批准Logo未动。没有私有授权注入、真实付款、登录或伪造交易。

Apple的[本地StoreKit测试配置说明](https://developer.apple.com/documentation/xcode/setting-up-storekit-testing-in-xcode)和[SKTestSession接口](https://developer.apple.com/documentation/storekittest/sktestsession)用于核对流程；文档不能解释或消除本机实际读回拒绝。购买、取消、待批准、恢复及付费编辑器仍需有效的SKTestSession环境后再验，不能以普通209项通过代替。
