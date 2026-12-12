#import "AmeTelemetry.h"
#import "BuildTag.h"
#import "CrashAnalyzer.h"
#import "LauncherPreferences.h"

#include <sys/utsname.h>
#include <sys/sysctl.h>

//  ★Task503：匿名信息收集系统实现（IndieFeedback 通道）。
//  头文件有全景设计输入；本文件只补实现级注记。
//
//  服务契约位（Task504 已接通真实后端；服务端路径如有出入只改这一行）：
//  后端 = 用户 Cloudflare 账户上的 Worker「indie-feedback」（源码随仓存档
//  scripts/telemetry_worker/worker.js；D1 库 indie-feedback-db 存 events 表），
//  自定义域 feedback.mysv.dpdns.org（Zone Workers Route 挂载）。
//  开发者后台 = https://feedback.mysv.dpdns.org/admin?key=<ADMIN_KEY>
//  （ADMIN_KEY 仅存 Cloudflare secret_text 绑定，不随 IPA 分发、不入仓库）。
static NSString * const kAme503Endpoint = @"https://feedback.mysv.dpdns.org/ingest";
//  客户端匿名上报令牌（随 IPA 分发非机密；服务端 INGEST_TOKEN 同值校验）。
//  Task504 换发：原 cfat_ 令牌是 Cloudflare Account API Token（账户级部署
//  凭证），不应随 IPA 分发——上报通道改用专用 ift_ 令牌（非 Cloudflare
//  格式不触发 Push Protection，单段字面量无需分段装配；task503_selfcheck
//  A2 门锚 ift_f77e 8 字符前缀段 = 防第三方源码 4 字符子串撞车判例）。
static NSString * const kAme503Token    = @"ift_f77e964eb0a93b85ed84c3c88a295f3fcf8bc66fe88c0fd8";
//  偏好键（PLPreferences 注册默认 @YES = 默认开启，Task428 家法）：
static NSString * const kAme503PrefKey  = @"general.telemetry_enabled";
//  本地自持面（NSUserDefaults，非 launcher_preferences 键空间 = 免注册且不进
//  数据导出/导入面——遥测簿记不污染用户数据备份语义）：
static NSString * const kAme503AnonUD   = @"ame503.anon_id";
static NSString * const kAme503HsErrUD  = @"ame503.reported_hserr";
static NSString * const kAme503FatalUD  = @"ame503.fatal_offset";
//  离线队列目录（POJAV_HOME 相对）：
static NSString * const kAme503QueueDir = @"telemetry_queue";

//  ── 白名单采集（匿名红线 T8 门执法锚）：仅布尔/数值档位 + 两枚明确安全的
//     语言档字符串。禁面 = API 密钥/账号/路径/URL/用户名——无枚举无泛扫，
//     泄漏面结构性为零。键域与 PLPreferences defaults 注册面同源对齐。──
static NSString * const kAme503NumKeys = @"general.versionIsolation|general.check_sha|general.download_threads|general.gesture_tap_action|general.gesture_longpress_action|general.gesture_longpress_delay|general.gyro_enable|general.gyro_invert_x|general.gyro_invert_y|general.gyro_sensitivity|general.gyro_sample_rate|general.gyro_smoothing|general.gyro_smooth_enable|general.gyro_smooth_window|general.mod_update_keep_old|general.legacy_compatibility|general.debug_logging|general.welcome_completed|video.silence_other_audio|video.silence_with_switch|video.allow_microphone";
static NSString * const kAme503StrKeys = @"general.app_language|general.mod_mirror";

@implementation AmeTelemetry

+ (BOOL)ame503_isEnabled {
    @try {
        id v = getPrefObject(kAme503PrefKey);
        return v ? [v boolValue] : YES;   // 默认开（用户钦定；关闭入口 = 欢迎页 + 设置页双面）
    } @catch (NSException *e) {
        NSLog(@"[Task503] telemetry isEnabled read swallowed: %@", e.name);
        return YES;
    }
}

+ (void)ame503_bootstrap {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        @try {
            if (![AmeTelemetry ame503_isEnabled]) {
                // 用户关闭 = 停发 + 清空离线队列（回溯尊重 opt-out；队列里的
                // 旧匿名载荷不违背关闭意图的最好方式就是不发也不留）。
                [AmeTelemetry ame503_purgeQueue];
                NSLog(@"[Task503] telemetry disabled by user -- idle (queue purged)");
                return;
            }
            NSInteger ame503_crashes = [AmeTelemetry ame503_backfillCrashes];
            BOOL ame503_session = [AmeTelemetry ame503_postJSON:[AmeTelemetry ame503_sessionPayload]
                                                 queueOnFailure:YES];
            [AmeTelemetry ame503_flushQueue];
            NSLog(@"[Task503] telemetry bootstrap done (crashes=%ld, session=%@)",
                  (long)ame503_crashes, ame503_session ? @"sent" : @"queued");
        } @catch (NSException *e) {
            NSLog(@"[Task503] telemetry bootstrap swallowed: %@", e.name);
        }
    });
}

#pragma mark - 载荷装配

+ (NSString *)ame503_isoNow {
    static NSISO8601DateFormatter *ame503_fmt;
    static dispatch_once_t ame503_once;
    dispatch_once(&ame503_once, ^{
        ame503_fmt = [[NSISO8601DateFormatter alloc] init];
    });
    return [ame503_fmt stringFromDate:[NSDate date]] ?: @"";
}

+ (NSString *)ame503_anonId {
    @try {
        NSString *s = [NSUserDefaults.standardUserDefaults stringForKey:kAme503AnonUD];
        if (!s.length) {
            s = [NSUUID UUID].UUIDString;
            [NSUserDefaults.standardUserDefaults setObject:s forKey:kAme503AnonUD];
        }
        return s;
    } @catch (NSException *e) {
        return @"anon-unavailable";
    }
}

+ (NSString *)ame503_sanitize:(NSString *)s {
    // 路径消毒：POJAV_HOME 前缀打码（文件路径/用户名不出站）。
    NSString *out = s ?: @"";
    const char *ame503_home = getenv("POJAV_HOME");
    if (ame503_home && ame503_home[0]) {
        NSString *ame503_h = [NSString stringWithUTF8String:ame503_home];
        if (ame503_h.length) out = [out stringByReplacingOccurrencesOfString:ame503_h withString:@"~"];
    }
    return out;
}

+ (NSDictionary *)ame503_environment {
    struct utsname ame503_u;
    uname(&ame503_u);
    NSString *ame503_device = [NSString stringWithUTF8String:ame503_u.machine] ?: @"unknown";
    NSOperatingSystemVersion ame503_osv = [NSProcessInfo processInfo].operatingSystemVersion;
    uint64_t ame503_ram = [NSProcessInfo processInfo].physicalMemory;
    return @{
        @"device": ame503_device,
        @"os": [NSString stringWithFormat:@"iOS %ld.%ld",
                (long)ame503_osv.majorVersion, (long)ame503_osv.minorVersion],
        @"ramMB": @((uint32_t)(ame503_ram >> 20)),
    };
}

+ (NSDictionary *)ame503_language {
    id ame503_override = getPrefObject(@"general.app_language");
    NSArray *ame503_sys = NSLocale.preferredLanguages ?: @[];
    NSUInteger ame503_n = MIN(3, ame503_sys.count);
    return @{
        @"app": ([ame503_override isKindOfClass:[NSString class]]
                 && ![ame503_override isEqualToString:@"system"]) ? ame503_override : @"system",
        @"system": ame503_n ? [ame503_sys subarrayWithRange:NSMakeRange(0, ame503_n)] : @[],
    };
}

+ (NSDictionary *)ame503_settings {
    // 白名单采集（kAme503NumKeys/kAme503StrKeys 管道分隔 → 数组，dispatch_once）。
    static NSArray *ame503_numKeys;
    static NSArray *ame503_strKeys;
    static dispatch_once_t ame503_once;
    dispatch_once(&ame503_once, ^{
        ame503_numKeys = [kAme503NumKeys componentsSeparatedByString:@"|"];
        ame503_strKeys = [kAme503StrKeys componentsSeparatedByString:@"|"];
    });
    NSMutableDictionary *ame503_out = [NSMutableDictionary dictionary];
    for (NSString *ame503_k in ame503_numKeys) {
        id ame503_v = getPrefObject(ame503_k);
        if ([ame503_v isKindOfClass:[NSNumber class]]) ame503_out[ame503_k] = ame503_v;
    }
    for (NSString *ame503_k in ame503_strKeys) {
        id ame503_v = getPrefObject(ame503_k);
        if ([ame503_v isKindOfClass:[NSString class]]
            && ((NSString *)ame503_v).length <= 16) ame503_out[ame503_k] = ame503_v;
    }
    return ame503_out;
}

+ (NSString *)ame503_appVersion {
    return ([NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?");
}

+ (NSString *)ame503_appBuild {
    return ([NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleVersion"] ?: @"?");
}

+ (NSDictionary *)ame503_commonFields {
    return @{
        @"app": @"prisma2",
        @"appVersion": [AmeTelemetry ame503_appVersion],
        @"appBuild": [AmeTelemetry ame503_appBuild],
        @"buildTag": ame415_buildTag,
        @"ts": [AmeTelemetry ame503_isoNow],
        @"anonId": [AmeTelemetry ame503_anonId],
    };
}

+ (NSDictionary *)ame503_sessionPayload {
    NSMutableDictionary *ame503_p = [[AmeTelemetry ame503_commonFields] mutableCopy];
    ame503_p[@"type"] = @"session";
    ame503_p[@"environment"] = [AmeTelemetry ame503_environment];
    ame503_p[@"language"] = [AmeTelemetry ame503_language];
    ame503_p[@"settings"] = [AmeTelemetry ame503_settings];
    return ame503_p;
}

#pragma mark - 崩溃回填

+ (NSString *)ame503_home {
    const char *ame503_home = getenv("POJAV_HOME");
    if (!ame503_home || !ame503_home[0]) return nil;
    return [NSString stringWithUTF8String:ame503_home];
}

+ (NSInteger)ame503_backfillCrashes {
    NSInteger ame503_sent = 0;
    NSString *ame503_home = [AmeTelemetry ame503_home];
    if (!ame503_home) return 0;
    NSFileManager *ame503_fm = [NSFileManager defaultManager];

    // ① JVM hs_err（信号级死亡，Task218 判读链）：只出站 CrashAnalyzer 结构化
    //    摘要（signal/isOOM/blamedRenderer/problematicFrame），原文不出站 =
    //    路径/用户名零泄漏。已报台账 = NSUserDefaults 文件名数组（≤50 尾裁），
    //    原文件零触碰（CrashAnalyzer 自学链/诊断页消费面保形）。
    NSMutableArray *ame503_done = [NSMutableArray arrayWithArray:
        ([NSUserDefaults.standardUserDefaults stringArrayForKey:kAme503HsErrUD] ?: @[])];
    NSArray *ame503_files = [ame503_fm contentsOfDirectoryAtPath:ame503_home error:nil] ?: @[];
    for (NSString *ame503_f in ame503_files) {
        if (ame503_sent >= 3) break;
        if (![ame503_f hasPrefix:@"hs_err_pid"] || ![ame503_f hasSuffix:@".log"]) continue;
        if ([ame503_done containsObject:ame503_f]) continue;
        NSString *ame503_path = [ame503_home stringByAppendingPathComponent:ame503_f];
        NSDictionary *ame503_a = [CrashAnalyzer analyzeHsErrFile:ame503_path];
        [ame503_done addObject:ame503_f];   // 解析失败也标记 = 防重扫
        if (!ame503_a) continue;
        NSMutableDictionary *ame503_p = [[AmeTelemetry ame503_commonFields] mutableCopy];
        ame503_p[@"type"] = @"crash";
        ame503_p[@"kind"] = @"hs_err";
        // ★Task509：crash 信封补 environment（device/os/ramMB）——后台崩溃清单
        //   按设备/系统聚类的前提（判例：全量扫描 1336 条 crash 行 environment
        //   100% null，session 行有值 = 客户端四路 crash 载荷漏挂）。worker 端
        //   rec.environment 透传早已就绪（str(body.environment, MAX.environment)）。
        ame503_p[@"environment"] = [AmeTelemetry ame503_environment];
        ame503_p[@"file"] = [ame503_f stringByReplacingOccurrencesOfString:@"hs_err_pid"
                                                                withString:@"hs_err"];
        // ★Task509：signal 键对齐——CrashAnalyzer ame218_out 的信号键是 @"n"
        //   （头部 # SIGxxx 行提取），旧读 @"signal" 恒落 "(unknown)" 兜底
        //   （后台全量 hs_err.signal = 225/225 (unknown) 实锤）。回退链
        //   n → signal → (unknown) 保形双兼容。
        NSString *ame509_sig = ([ame503_a[@"n"] isKindOfClass:[NSString class]]
                                ? ame503_a[@"n"] : nil)
            ?: ([ame503_a[@"signal"] isKindOfClass:[NSString class]]
                ? ame503_a[@"signal"] : nil);
        ame503_p[@"signal"] = (ame509_sig.length > 0 ? ame509_sig : @"(unknown)");
        ame503_p[@"isOOM"] = @([ame503_a[@"isOOM"] boolValue]);
        ame503_p[@"blamedRenderer"] = ([ame503_a[@"blamedRenderer"] isKindOfClass:[NSString class]]
                                       ? ame503_a[@"blamedRenderer"] : @"");
        ame503_p[@"problematicFrame"] = [AmeTelemetry ame503_sanitize:
            ([ame503_a[@"problematicFrame"] isKindOfClass:[NSString class]]
             ? ame503_a[@"problematicFrame"] : @"")];
        if ([AmeTelemetry ame503_postJSON:ame503_p queueOnFailure:YES]) ame503_sent++;
        else break;   // 离线早停：文件留待下轮（队列已挂首份）
    }
    if (ame503_done.count > 50) {
        [ame503_done removeObjectsInRange:NSMakeRange(0, ame503_done.count - 50)];
    }
    [NSUserDefaults.standardUserDefaults setObject:ame503_done forKey:kAme503HsErrUD];

    // ② ObjC fatal_trace（NSException/abort/exit 取证段，main_hook.m Task27 链）：
    //    增量偏移读取（≤64KB 尾窗），每段只出站 header 时间戳 + reason 行（消毒）。
    ame503_sent += [AmeTelemetry ame503_backfillFatalTrace:ame503_home];
    return ame503_sent;
}

+ (NSInteger)ame503_backfillFatalTrace:(NSString *)home {
    NSString *ame503_path = [home stringByAppendingPathComponent:@"fatal_trace.txt"];
    if (![[NSFileManager defaultManager] fileExistsAtPath:ame503_path]) return 0;
    NSFileHandle *ame503_fh = [NSFileHandle fileHandleForReadingAtPath:ame503_path];
    if (!ame503_fh) return 0;
    unsigned long long ame503_len = [ame503_fh seekToEndOfFile];
    unsigned long long ame503_last = (unsigned long long)
        [NSUserDefaults.standardUserDefaults doubleForKey:kAme503FatalUD];
    if (ame503_len <= ame503_last) { [ame503_fh closeFile]; return 0; }
    unsigned long long ame503_start = ame503_last;
    if (ame503_len - ame503_last > 65536) ame503_start = ame503_len - 65536;  // 尾窗钳制
    [ame503_fh seekToFileOffset:ame503_start];
    NSData *ame503_chunk = [ame503_fh readDataToEndOfFile];
    [ame503_fh closeFile];
    NSString *ame503_text = [[NSString alloc] initWithData:ame503_chunk
                                                  encoding:NSUTF8StringEncoding] ?: @"";
    [NSUserDefaults.standardUserDefaults setObject:@((double)ame503_len)
                                            forKey:kAme503FatalUD];

    // 段式解析：header 行 "===== [Amethyst fatal trace] <ts> =====" + 后随 reason 行。
    NSInteger ame503_sent = 0;
    NSArray *ame503_lines = [ame503_text componentsSeparatedByCharactersInSet:
        [NSCharacterSet newlineCharacterSet]];
    NSString *ame503_hdr = nil;
    for (NSString *ame503_line in ame503_lines) {
        NSString *ame503_l = [ame503_line stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceCharacterSet]];
        if (!ame503_l.length) continue;
        if ([ame503_l hasPrefix:@"====="]) { ame503_hdr = ame503_l; continue; }
        if (!ame503_hdr) continue;   // 尾窗中段残缺 header = 跳过
        if (ame503_sent >= 3) break;
        NSMutableDictionary *ame503_p = [[AmeTelemetry ame503_commonFields] mutableCopy];
        ame503_p[@"type"] = @"crash";
        ame503_p[@"kind"] = @"fatal_trace";
        ame503_p[@"environment"] = [AmeTelemetry ame503_environment];   // ★Task509
        ame503_p[@"header"] = [AmeTelemetry ame503_sanitize:ame503_hdr];
        ame503_p[@"reason"] = [AmeTelemetry ame503_sanitize:
            (ame503_l.length > 300 ? [ame503_l substringToIndex:300] : ame503_l)];
        if ([AmeTelemetry ame503_postJSON:ame503_p queueOnFailure:YES]) ame503_sent++;
        else break;
        ame503_hdr = nil;   // 一段一报
    }
    return ame503_sent;
}

// ★Task507：崩溃分析报告实时收集（用户钦定 Dec 10：把崩溃分析也收集起来——
//   ① 意外完全崩溃的第二次启动弹窗（ame273_popup，SceneDelegate 通道 A）；
//   ② 游戏崩溃启动器存活时的崩溃页面（plcrashview，PLCrashView 通道 B））。
//   与 bootstrap 回填的差异：回填是【启动时】扫盘补报（hs_err/fatal_trace），
//   本方法是【事件发生时】的实时上报 —— 弹窗/崩溃页刚展示的结构化分析
//   立即出站（离线落队列，下轮补发）。analysis 字典由调用方钳制字符串，
//   服务端再经 MAX.crash 12KB 钳制（双保险）。
+ (void)ame503_postCrashAnalysisKind:(NSString *)kind
                            analysis:(NSDictionary *)analysis {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        @try {
            NSMutableDictionary *ame507_p = [[AmeTelemetry ame503_commonFields] mutableCopy];
            ame507_p[@"type"] = @"crash";
            ame507_p[@"kind"] = (kind.length > 0 ? kind : @"crash_analysis");
            ame507_p[@"environment"] = [AmeTelemetry ame503_environment];   // ★Task509
            if ([analysis isKindOfClass:[NSDictionary class]] && analysis.count > 0) {
                ame507_p[@"analysis"] = analysis;
            }
            BOOL ame507_sent = [AmeTelemetry ame503_postJSON:ame507_p queueOnFailure:YES];
            NSLog(@"[Task507] crash analysis post (%@) -> %@",
                  kind ?: @"?", ame507_sent ? @"OK" : @"disabled/queued");
        } @catch (NSException *ame507_e) {
            NSLog(@"[Task507] crash analysis post swallowed: %@", ame507_e.name);
        }
    });
}

#pragma mark - 发送与队列

+ (NSString *)ame503_queueDir {
    NSString *ame503_home = [AmeTelemetry ame503_home];
    if (!ame503_home) return nil;
    NSString *ame503_dir = [ame503_home stringByAppendingPathComponent:kAme503QueueDir];
    [[NSFileManager defaultManager] createDirectoryAtPath:ame503_dir
                              withIntermediateDirectories:YES attributes:nil error:nil];
    return ame503_dir;
}

+ (void)ame503_enqueue:(NSData *)body {
    NSString *ame503_dir = [AmeTelemetry ame503_queueDir];
    if (!ame503_dir || !body.length) return;
    NSFileManager *ame503_fm = [NSFileManager defaultManager];
    NSString *ame503_file = [ame503_dir stringByAppendingPathComponent:
        [NSString stringWithFormat:@"q-%@.json", [AmeTelemetry ame503_isoNow]]];
    ame503_file = [ame503_file stringByReplacingOccurrencesOfString:@":" withString:@"-"];
    [body writeToFile:ame503_file atomically:YES];
    // 容量帽 20：先进先出，超限删最旧（离线积压有界）。
    NSArray *ame503_files = [([ame503_fm contentsOfDirectoryAtPath:ame503_dir error:nil] ?: @[])
        filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF ENDSWITH '.json'"]];
    NSArray *ame503_sorted = [ame503_files sortedArrayUsingSelector:@selector(compare:)];
    NSInteger ame503_excess = (NSInteger)ame503_sorted.count - 20;
    for (NSInteger ame503_i = 0; ame503_i < ame503_excess; ame503_i++) {
        [ame503_fm removeItemAtPath:[ame503_dir stringByAppendingPathComponent:ame503_sorted[ame503_i]]
                              error:nil];
    }
}

+ (void)ame503_purgeQueue {
    NSString *ame503_dir = [AmeTelemetry ame503_queueDir];
    if (!ame503_dir) return;
    NSFileManager *ame503_fm = [NSFileManager defaultManager];
    NSArray *ame503_files = [ame503_fm contentsOfDirectoryAtPath:ame503_dir error:nil] ?: @[];
    for (NSString *ame503_f in ame503_files) {
        if ([ame503_f hasSuffix:@".json"]) {
            [ame503_fm removeItemAtPath:[ame503_dir stringByAppendingPathComponent:ame503_f]
                                  error:nil];
        }
    }
}

+ (void)ame503_flushQueue {
    NSString *ame503_dir = [AmeTelemetry ame503_queueDir];
    if (!ame503_dir) return;
    NSFileManager *ame503_fm = [NSFileManager defaultManager];
    NSArray *ame503_files = [([ame503_fm contentsOfDirectoryAtPath:ame503_dir error:nil] ?: @[])
        filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF ENDSWITH '.json'"]];
    NSArray *ame503_sorted = [ame503_files sortedArrayUsingSelector:@selector(compare:)];
    NSInteger ame503_sent = 0;
    for (NSString *ame503_f in ame503_sorted) {
        if (ame503_sent >= 20) break;
        NSString *ame503_path = [ame503_dir stringByAppendingPathComponent:ame503_f];
        NSData *ame503_d = [NSData dataWithContentsOfFile:ame503_path];
        id ame503_json = (ame503_d ? [NSJSONSerialization JSONObjectWithData:ame503_d
                                                                     options:0 error:nil] : nil);
        [ame503_fm removeItemAtPath:ame503_path error:nil];   // 读后即删：坏件一并清
        if (![ame503_json isKindOfClass:[NSDictionary class]]) continue;
        if (![AmeTelemetry ame503_postJSON:ame503_json queueOnFailure:NO]) break;  // 离线早停
        ame503_sent++;
    }
}

+ (BOOL)ame503_postJSON:(NSDictionary *)json queueOnFailure:(BOOL)queue {
    if (![AmeTelemetry ame503_isEnabled]) return NO;   // 发送前闸门（用户随时关 = 静默停发）
    NSData *ame503_body = [NSJSONSerialization dataWithJSONObject:json options:0 error:nil];
    if (!ame503_body) return NO;
    NSURL *ame503_url = [NSURL URLWithString:kAme503Endpoint];
    if (!ame503_url) return NO;
    NSMutableURLRequest *ame503_req = [NSMutableURLRequest requestWithURL:ame503_url];
    ame503_req.HTTPMethod = @"POST";
    ame503_req.timeoutInterval = 12;
    [ame503_req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [ame503_req setValue:[@"Bearer " stringByAppendingString:kAme503Token]
              forHTTPHeaderField:@"Authorization"];
    [ame503_req setValue:kAme503Token forHTTPHeaderField:@"X-IndieFeedback-Token"];
    ame503_req.HTTPBody = ame503_body;

    __block BOOL ame503_ok = NO;
    __block NSInteger ame503_code = 0;
    __block NSString *ame503_err = nil;
    dispatch_semaphore_t ame503_sem = dispatch_semaphore_create(0);
    NSURLSessionDataTask *ame503_task = [[NSURLSession sharedSession]
        dataTaskWithRequest:ame503_req
          completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
              NSHTTPURLResponse *ame503_hr = (NSHTTPURLResponse *)r;
              if ([ame503_hr isKindOfClass:[NSHTTPURLResponse class]]) {
                  ame503_code = ame503_hr.statusCode;
                  ame503_ok = (ame503_code >= 200 && ame503_code < 300);
              }
              if (e) ame503_err = e.localizedDescription;
              dispatch_semaphore_signal(ame503_sem);
          }];
    [ame503_task resume];
    dispatch_semaphore_wait(ame503_sem,
        dispatch_time(DISPATCH_TIME_NOW, (int64_t)(15 * NSEC_PER_SEC)));
    NSLog(@"[Task503] telemetry post -> %@",
          ame503_ok ? [NSString stringWithFormat:@"HTTP %ld OK", (long)ame503_code]
                    : [NSString stringWithFormat:@"failed (%@, code=%ld)",
                       ame503_err ?: @"no-connection", (long)ame503_code]);
    if (!ame503_ok && queue) [AmeTelemetry ame503_enqueue:ame503_body];
    return ame503_ok;
}

@end
