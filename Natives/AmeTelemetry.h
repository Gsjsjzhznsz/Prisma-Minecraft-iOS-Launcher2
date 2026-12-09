#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

//  ★Task503：匿名信息收集系统（IndieFeedback 通道；用户钦定「默认开启，
//  欢迎界面和设置要搞个关闭选项」）。
//
//  设计输入（用户原话拆解）：
//    ① 匿名收集四类面：设置项（开关/数值档位白名单）、环境（机型/系统/内存）、
//       语言（应用语言 + 系统语言前 3）、各种崩溃记录（JVM hs_err 信号级死亡 +
//       ObjC fatal_trace NSException/abort 取证段）；
//    ② 默认开启 = general.telemetry_enabled 注册默认 @YES（Task428 家法：
//       新键必注册，Setter 静默丢弃判例家族）；关闭入口双面 = 欢迎⑥完成页
//       开关（WelcomeViewController done 步）+ 设置→通用→隐私与诊断组行
//       （ZL2SettingPages）；两处读写同键、互为镜像；
//    ③ 匿名红线：随机 UUID（NSUserDefaults 本地自持，与账号零关联）+ 白名单
//       采集（无枚举无泛扫 = API 密钥/账号/路径结构性不入表）+ 路径消毒
//       （POJAV_HOME 前缀打码）+ hs_err 只出站 CrashAnalyzer 结构化摘要
//       （原文不出站）；
//    ④ 失败面：端点不可达/离线 → 载荷落 POJAV_HOME/telemetry_queue/（≤20 份，
//       先进先出，下轮启动重发）；用户中途关闭 → 队列当场清空（回溯尊重
//       opt-out）；发送全程 @try 吞咽 + NSLog [Task503] 锚，永不阻塞主线程、
//       永不让启动器因遥测而崩。
//
//  服务契约：IndieFeedback（Task504 接通真实后端：用户 Cloudflare 账户上的
//  Worker「indie-feedback」+ D1 库，自定义域 feedback.mysv.dpdns.org；开发者
//  后台 = /admin?key=<ADMIN_KEY>，密钥仅存 Cloudflare secret_text 绑定不随
//  IPA 分发。Worker 源码随仓存档 scripts/telemetry_worker/worker.js）。
//  端点/令牌仅存 AmeTelemetry.m 单文件（task503_selfcheck A2 令牌 containment
//  门执法：令牌字面量全仓唯一文件——本头文件注释亦不携带令牌前缀字面量）；载荷 = 自描述 JSON（type 字段区分
//  session/crash），Authorization: Bearer + X-IndieFeedback-Token 双头兼容。
//
//  消费时机：main() 启动链 loadPreferences 之后一次性 ame503_bootstrap
//  （异步 utility 队列：崩溃回填 ≤3 份/轮 → 会话 ping → 队列重发）；设置
//  开关只写偏好，本轮不发补充包（下轮启动生效）。

@interface AmeTelemetry : NSObject

/// 启动链一次性入口（main.m 调用；内部全部异步 + 吞咽，调用点零阻塞）。
+ (void)ame503_bootstrap;

/// 总开关读侧（general.telemetry_enabled；未注册/读失败回落 YES = 默认开）。
/// 欢迎页/设置页开关行同款读法，运行时发送闸门同款。
+ (BOOL)ame503_isEnabled;

/// ★Task507：崩溃分析报告实时收集（用户钦定双通道：致命崩溃二次启动弹窗
/// kind=@"ame273_popup"（SceneDelegate）+ 启动器存活的崩溃页 kind=@"plcrashview"
/// （PLCrashView））。analysis = 结构化分析字典（分类/标题/建议/细节行/信号/
/// 归因渲染器等，字符串钳制后出站；原文日志永不【出站】）。内部异步
/// utility 队列 + @try 吞咽，调用点零阻塞；总闸门 = general.telemetry_enabled
/// （发送前执法），离线走 telemetry_queue（≤20 份 FIFO）。
+ (void)ame503_postCrashAnalysisKind:(NSString *)kind
                            analysis:(NSDictionary *)analysis;

@end

NS_ASSUME_NONNULL_END
