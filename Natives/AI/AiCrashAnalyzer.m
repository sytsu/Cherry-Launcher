//
//  AiCrashAnalyzer.m
//  Amethyst
//

#import "AiCrashAnalyzer.h"

@implementation AiCrashAnalyzer

- (NSString *)name {
    return @"match_known_errors";
}

- (AiToolPermission)permission {
    return AiToolPermissionReadOnly;
}

- (NSString *)summary {
    return @"Analyze a log or crash report, identify known errors, and give a plain explanation and suggested fixes. "
           "\nParameters (use one form): "
           "\n  - log (string, optional): the full launch log (usually from read_latest_log). "
           "\n  - crashReport (string, optional): the full crash report (usually from read_crash_report). "
           "\nGive at least one. Returns JSON: {matched, category, explanation, suggestions}. "
           "\ncategory is one of: Out of memory / JNI initialization failed / Graphics initialization failed / Wrong Java version / Value out of range / "
           "iOS: Magic Keyboard crash / iOS: MC 26.2 OpenGL syntax error / iOS: MC 26.3-Snapshot4 fails to start (SDL3) / "
           "iOS: launcher crash / iOS: modified LWJGL compatibility / iOS: black screen or crash at launch (JIT) / Unknown. "
           "\nLimits: only matches built-in rules, so it won't recognize everything. When nothing matches, it gives general troubleshooting advice.";
}

/// 单个匹配规则：catgeory + alternatives（每组 alt 的关键词需全部命中才算该 alt 匹配）
- (NSArray<NSDictionary *> *)ruleTable {
    return @[
        @{
            @"category": @"Out of memory",
            @"alternatives": @[
                @[@"OutOfMemoryError"],
            ],
            @"explanation": @"It's like having a fixed salary but paying for rent, bills and snacks at once: the balance hits zero. "
                            "The game ran out of memory. Java asked for more, the system refused, and it crashed.",
            @"suggestions": @[
                @"Raise the game's memory in the launcher settings (-Xmx in the Java arguments), like getting a bigger salary.",
                @"Turn off or remove some mods and shader packs, like lowering your rent.",
                @"If more memory doesn't help, lower the render distance and turn off shaders.",
            ],
        },
        @{
            @"category": @"JNI initialization failed",
            @"alternatives": @[
                @[@"Failed to initialize JNI", @"META-INF"],
                @[@"java.lang.UnsatisfiedLinkError"],
            ],
            @"explanation": @"JNI is like a visa that lets the game (Java) reach the device's native libraries. "
                            "If the visa has expired or papers are missing (a native library is missing or the wrong version), Java can't get through and the launch fails.",
            @"suggestions": @[
                @"Reinstall the game so that its core libraries are complete.",
                @"Make sure you're using a full Java runtime, not a slimmed-down one.",
                @"If a library is damaged, delete this version and install it again.",
            ],
        },
        @{
            @"category": @"Graphics initialization failed",
            @"alternatives": @[
                @[@"OpenGL", @"GLFW error"],
                @[@"GLX"],
            ],
            @"explanation": @"It's like turning up to drive a truck with only a car license. "
                            "The game tried to set up its display through a graphics API (OpenGL/GLFW/GLX), but the current renderer doesn't fully support it or isn't compatible.",
            @"suggestions": @[
                @"Switch to another renderer in the launcher settings (such as MobileGlues / GL4ES / Auto).",
                @"Update the launcher or the game, or choose a version that needs an older OpenGL.",
                @"Reset the renderer settings to their defaults and try again.",
            ],
        },
        @{
            @"category": @"Wrong Java version",
            @"alternatives": @[
                @[@"Unsupported Java version"],
                @[@"Java 8"],
            ],
            @"explanation": @"It's like two people trying to talk in different languages. "
                            "This game version needs a different Java from the one the launcher is using, so it can't start.",
            @"suggestions": @[
                @"Check which Java this game version needs in the launcher's version manager, and use that one (8/17/21 and so on).",
                @"Use the launcher's option to choose the Java version automatically.",
            ],
        },
        @{
            @"category": @"Value out of range",
            @"alternatives": @[
                @[@"Zombie"],
                @[@"invalid range"],
            ],
            @"explanation": @"It's like putting 5 boxes into a cabinet with only 3 drawers: the numbers don't add up. "
                            "A value (version, index or range) is outside what's allowed, usually because of a damaged config file or mismatched versions.",
            @"suggestions": @[
                @"Delete or reset this instance's config files and create them again.",
                @"Reinstall this game version, and don't reuse old damaged config files.",
            ],
        },
        // ===== iOS 环境已知错误（enhance-ai-agent Task 17）=====
        @{
            @"category": @"iOS: Magic Keyboard crash",
            @"alternatives": @[
                @[@"Magic Keyboard", @"crash"],
                @[@"妙控键盘"],
                @[@"Magic Keyboard"],
            ],
            @"explanation": @"This is a known crash on iOS that happens when a Magic Keyboard is clicked.",
            @"suggestions": @[
                @"This is a known problem. Please wait for a fix.",
                @"Until it's fixed, avoid connecting or clicking a Magic Keyboard. Use the touch controls and on-screen keyboard instead.",
            ],
        },
        @{
            @"category": @"iOS: MC 26.2 OpenGL syntax error",
            @"alternatives": @[
                @[@"26.2", @"OpenGL", @"syntax"],
                @[@"GL_INVALID_OPERATION", @"syntax error"],
            ],
            @"explanation": @"Minecraft 26.2 hit an OpenGL syntax error in the iOS rendering layer. The current renderer isn't compatible with this version.",
            @"suggestions": @[
                @"Switch this instance's renderer to MoltenVK (set_setting: key=video.renderer, value=MoltenVK).",
                @"Then start the game again to check.",
            ],
        },
        @{
            @"category": @"iOS: MC 26.3-Snapshot4 fails to start (SDL3)",
            @"alternatives": @[
                @[@"26.3-Snapshot4"],
                @[@"SDL3"],
            ],
            @"explanation": @"Mojang replaced LWJGL's windowing with SDL3 in 26.3-Snapshot4. iOS doesn't support that snapshot, so it can't start.",
            @"suggestions": @[
                @"There is no fix. Use another Minecraft version, such as 26.2 or an earlier release.",
            ],
        },
        @{
            @"category": @"iOS: launcher crash",
            @"alternatives": @[
                @[@"启动器", @"闪退"],
                @[@"launcher", @"SIGKILL"],
            ],
            @"explanation": @"The launcher itself crashed, not the game. The developer needs to look into it.",
            @"suggestions": @[
                @"Report it on GitHub Issues (github.com/sytsu/Cherry-Launcher/issues) and attach latestlog.txt.",
                @"Include your device, iOS version and what you were doing when it crashed.",
            ],
        },
        @{
            @"category": @"iOS: modified LWJGL compatibility",
            @"alternatives": @[
                @[@"LWJGL", @"UnsatisfiedLinkError"],
                @[@"LWJGL", @"no such function"],
                @[@"LWJGL", @"NoSuchMethodError"],
            ],
            @"explanation": @"The launcher uses a modified LWJGL 3.3.3 to support Minecraft 26.2 (with some 3.4.1 features). "
                            "This may stop some older game versions from starting.",
            @"suggestions": @[
                @"Check that the game version works with this LWJGL version. Older versions work best in an instance set up for them.",
                @"Report the exact combination of versions on GitHub Issues (github.com/sytsu/Cherry-Launcher/issues).",
            ],
        },
        @{
            @"category": @"iOS: black screen or crash at launch (JIT)",
            @"alternatives": @[
                @[@"JIT", @"SIGSEGV"],
                @[@"JIT", @"SIGTRAP"],
                @[@"ptrace", @"debugged"],
            ],
            @"explanation": @"JIT (just-in-time compilation) isn't enabled correctly, which causes a black screen or a crash at launch.",
            @"suggestions": @[
                @"Enable JIT with StikDebug or LiveContainer, then start the game again.",
                @"If it still happens, report it on GitHub Issues with your log.",
            ],
        },
    ];
}

- (void)execute:(NSDictionary<NSString *, id> *)params
     completion:(void (^)(NSString * _Nullable result, NSError * _Nullable error))completion {
    if (!completion) return;

    NSString *log = params[@"log"];
    NSString *crash = params[@"crashReport"];
    if (![log isKindOfClass:[NSString class]]) log = nil;
    if (![crash isKindOfClass:[NSString class]]) crash = nil;

    if (log.length == 0 && crash.length == 0) {
        NSError *err = [NSError errorWithDomain:@"AiTool" code:400
                                       userInfo:@{NSLocalizedDescriptionKey: @"Give at least one of log and crashReport"}];
        completion(nil, err);
        return;
    }

    NSString *combined = [NSString stringWithFormat:@"%@\n%@", (log ?: @""), (crash ?: @"")];

    // 内置规则匹配
    NSDictionary *matchedResult = nil;
    for (NSDictionary *rule in [self ruleTable]) {
        BOOL ruleMatched = NO;
        for (NSArray *alternative in rule[@"alternatives"]) {
            BOOL allHit = YES;
            for (NSString *keyword in alternative) {
                if ([combined rangeOfString:keyword options:NSCaseInsensitiveSearch].location == NSNotFound) {
                    allHit = NO;
                    break;
                }
            }
            if (allHit) { ruleMatched = YES; break; }
        }
        if (ruleMatched) {
            matchedResult = @{
                @"matched": @YES,
                @"category": rule[@"category"],
                @"explanation": rule[@"explanation"],
                @"suggestions": rule[@"suggestions"],
            };
            break;
        }
    }

    if (!matchedResult) {
        matchedResult = @{
            @"matched": @NO,
            @"category": @"Unknown",
            @"explanation": @"This doesn't match a known error, so the cause can't be identified directly.",
            @"suggestions": @[
                @"Start the game again and see whether it happens every time.",
                @"Share the full log or exported crash report with the community or the developer.",
                @"Turn off mods and shaders for now, then check them one at a time to find the cause.",
            ],
        };
    }

    NSData *data = [NSJSONSerialization dataWithJSONObject:matchedResult options:0 error:nil];
    NSString *resultJSON = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"{}";
    completion(resultJSON, nil);
}

@end