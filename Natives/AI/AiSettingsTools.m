//
//  AiSettingsTools.m
//  Amethyst
//

#import "AiSettingsTools.h"
#import "LauncherPreferences.h"
#import "PLProfiles.h"
#import "utils.h"

@interface AiSettingsTools ()
@property (nonatomic, copy) NSString *internalName;
@end

@implementation AiSettingsTools

- (instancetype)initWithName:(NSString *)name {
    self = [super init];
    if (self) {
        _internalName = [name copy] ?: @"";
    }
    return self;
}

- (NSString *)name {
    return self.internalName;
}

- (AiToolPermission)permission {
    if ([self.internalName isEqualToString:@"set_setting"]) {
        return AiToolPermissionControlledWrite;
    }
    return AiToolPermissionReadOnly;
}

- (NSString *)summary {
    if ([self.internalName isEqualToString:@"list_settings"]) {
        return @"List the setting keys the launcher supports and what values they take. "
               "\nNo parameters. "
               "\nReturns a table of keys: video.renderer (renderer, per instance: auto/GL4ES/ANGLE/MobileGlues/Zink/MoltenVK/LTW), "
               "video.graphics_api (graphics API, per instance, for MC 26.2+: default/prefer_vulkan/prefer_opengl), "
               "java.allocated_memory (game memory in MB, global), java.auto_ram (allocate memory automatically, global, true/false), "
               "java.java_args (JVM arguments, global, can be overridden per instance), general.download_source (download source, global: official/bmclapi), "
               "general.game_directory (current game directory name, global), control.default_ctrl (default control layout, global).";
    }
    if ([self.internalName isEqualToString:@"get_setting"]) {
        return @"Read the current value of a setting. "
               "\nParameters: key (string, required, see list_settings), instance (string, optional, instance/profile name, defaults to the selected instance). "
               "\nReturns the global value and the value in effect for the instance (the instance's own value wins; otherwise the global one is used).";
    }
    // set_setting
    return @"Change a launcher setting. "
           "\nParameters: key (string, required), value (string/number/boolean, required), instance (string, optional, defaults to the selected instance or global). "
           "\nNotes: video.renderer and video.graphics_api are set per instance (written to that instance's profile); "
           "all other keys are global. Renderers can be given by name (MoltenVK/Zink/MobileGlues/GL4ES/ANGLE/auto) and are mapped to the stored key. "
           "\nReturns the new value and refreshes the settings. Asks the user first, except in YOLO mode.";
}

#pragma mark - 键元数据

/// 实例级键 → profile 字段名
+ (NSDictionary<NSString *, NSString *> *)profileKeyMap {
    return @{
        @"video.renderer": @"renderer",
        @"video.graphics_api": @"graphicsApi",
        @"java.java_args": @"javaArgs",
    };
}

/// 渲染器友好名 → 存储键（getRendererKeys 的实际值）
+ (NSString *)rendererStorageKeyForValue:(NSString *)value {
    if (value.length == 0) return nil;
    NSString *lower = [value lowercaseString];
    // 传入的已是存储键（libxxx.dylib / auto）则原样返回
    NSArray *keys = getRendererKeys(NO);
    for (NSString *key in keys) {
        if ([key.lowercaseString isEqualToString:lower]) return key;
    }
    if ([lower isEqualToString:@"auto"] || [lower containsString:@"自动"]) return @"auto";
    if ([lower containsString:@"moltenvk"] || [lower containsString:@"vulkan"]) return @(RENDERER_NAME_VULKAN);
    if ([lower containsString:@"zink"] || [lower containsString:@"mesa"] || [lower containsString:@"osmesa"]) return @(RENDERER_NAME_VK_ZINK);
    if ([lower containsString:@"mobileglues"] || [lower isEqualToString:@"mg"]) return @(RENDERER_NAME_MOBILEGLUES);
    if ([lower containsString:@"angle"] || [lower containsString:@"tinygl4"]) return @(RENDERER_NAME_MTL_ANGLE);
    // 必须排在 angle 之后："MetalANGLE" 同样含 "metal" 子串
    if ([lower containsString:@"metallum"] || [lower containsString:@"metal"]) return @(RENDERER_NAME_METAL);
    if ([lower containsString:@"gl4es"]) return @(RENDERER_NAME_GL4ES);
    if ([lower containsString:@"ltw"]) return @(RENDERER_NAME_LTW);
    return nil;
}

/// 渲染器存储键 → 友好名（输出给 AI 看）
+ (NSString *)rendererFriendlyName:(NSString *)storageKey {
    if ([storageKey isEqualToString:@"auto"]) return @"auto";
    if ([storageKey isEqualToString:@(RENDERER_NAME_VULKAN)]) return @"MoltenVK (libMoltenVK.dylib)";
    if ([storageKey isEqualToString:@(RENDERER_NAME_VK_ZINK)]) return @"Zink (libOSMesa.8.dylib)";
    if ([storageKey isEqualToString:@(RENDERER_NAME_MOBILEGLUES)]) return @"MobileGlues (libmobileglues.dylib)";
    if ([storageKey isEqualToString:@(RENDERER_NAME_MTL_ANGLE)]) return @"ANGLE/MetalANGLE (libtinygl4angle.dylib)";
    if ([storageKey isEqualToString:@(RENDERER_NAME_GL4ES)]) return @"GL4ES (libgl4es_114.dylib)";
    if ([storageKey isEqualToString:@(RENDERER_NAME_METAL)]) return @"Metal (libmetallum.dylib)";
    if ([storageKey isEqualToString:@(RENDERER_NAME_LTW)]) return @"LTW (libltw.dylib)";
    return storageKey;
}

+ (NSString *)graphicsApiStorageKeyForValue:(NSString *)value {
    if (value.length == 0) return nil;
    NSString *lower = [value lowercaseString];
    if ([lower isEqualToString:@"default"] || [lower containsString:@"默认"]) return @"default";
    if ([lower containsString:@"vulkan"]) return @"prefer_vulkan";
    if ([lower containsString:@"opengl"] || [lower containsString:@"gl"]) return @"prefer_opengl";
    return nil;
}

/// 解析目标 profile 名（instance 参数优先，缺省当前选中）
+ (NSString *)profileNameForParams:(NSDictionary *)params {
    NSString *instance = [params[@"instance"] isKindOfClass:[NSString class]] ? params[@"instance"] : @"";
    if (instance.length > 0) return instance;
    NSString *name = [PLProfiles current].selectedProfileName;
    return name.length > 0 ? name : @"(Default)";
}

/// 目标 profile 字典（不存在时返回 nil）
+ (NSMutableDictionary *)profileDictionaryForName:(NSString *)profileName {
    NSDictionary *profiles = [PLProfiles current].profiles;
    if (![profiles isKindOfClass:[NSDictionary class]]) return nil;
    id prof = profiles[profileName];
    return [prof isKindOfClass:[NSMutableDictionary class]] ? prof : nil;
}

+ (NSString *)stringFromValue:(id)value {
    if (!value || [value isKindOfClass:[NSNull class]]) return @"(Not set)";
    if ([value isKindOfClass:[NSString class]]) return value;
    return [value description];
}

#pragma mark - 执行分发

- (void)execute:(NSDictionary<NSString *, id> *)params
     completion:(void (^)(NSString * _Nullable result, NSError * _Nullable error))completion {
    if (!completion) return;

    if ([self.internalName isEqualToString:@"list_settings"]) {
        [self performListSettings:completion];
        return;
    }
    if ([self.internalName isEqualToString:@"get_setting"]) {
        [self performGetSetting:params completion:completion];
        return;
    }
    if ([self.internalName isEqualToString:@"set_setting"]) {
        [self performSetSetting:params completion:completion];
        return;
    }

    NSError *err = [NSError errorWithDomain:@"AiTool" code:404
                                   userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"Unknown tool %@", self.internalName]}];
    completion(nil, err);
}

#pragma mark - list_settings

- (void)performListSettings:(void (^)(NSString *, NSError *))completion {
    NSDictionary *table = @{
        @"video.renderer": @{
            @"scope": @"Per instance",
            @"values": @"auto / GL4ES / ANGLE(MetalANGLE) / MobileGlues / Zink / MoltenVK / LTW",
            @"note": @"Renderer. Switch to MoltenVK for OpenGL syntax errors in MC 26.2; Zink is recommended for Iris shaders",
        },
        @"video.graphics_api": @{
            @"scope": @"Per instance",
            @"values": @"default / prefer_vulkan / prefer_opengl",
            @"note": @"In-game graphics API for MC 26.2+ (also 1.21.8+)",
        },
        @"java.allocated_memory": @{
            @"scope": @"Global",
            @"values": @"Whole number (MB), e.g. 2048",
            @"note": @"Memory allocated to the game; chosen by the launcher when java.auto_ram is on",
        },
        @"java.auto_ram": @{
            @"scope": @"Global",
            @"values": @"true / false",
            @"note": @"Allocate memory automatically",
        },
        @"java.java_args": @{
            @"scope": @"Global (instances can override)",
            @"values": @"JVM arguments, e.g. -XX:+UseG1GC",
            @"note": @"Can be overridden by javaArgs in the instance's profile",
        },
        @"general.download_source": @{
            @"scope": @"Global",
            @"values": @"official / bmclapi",
            @"note": @"Download source for Minecraft itself (other content uses Modrinth with automatic fallback)",
        },
        @"general.game_directory": @{
            @"scope": @"Global",
            @"values": @"Instance directory name",
            @"note": @"Current game directory. Use the create_instance tool to add one; changing this key directly isn't recommended",
        },
        @"control.default_ctrl": @{
            @"scope": @"Global",
            @"values": @"Control layout file name (without extension)",
            @"note": @"Default touch control layout",
        },
    };

    NSError *jsonError = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:table options:NSJSONWritingPrettyPrinted error:&jsonError];
    if (!data || jsonError) {
        completion(@"Failed to serialize the settings", nil);
        return;
    }
    completion([[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding], nil);
}

#pragma mark - get_setting

- (void)performGetSetting:(NSDictionary *)params
              completion:(void (^)(NSString *, NSError *))completion {
    NSString *key = [params[@"key"] isKindOfClass:[NSString class]] ? params[@"key"] : @"";
    if (key.length == 0) {
        completion(nil, [NSError errorWithDomain:@"AiTool" code:400
                                     userInfo:@{NSLocalizedDescriptionKey: @"Parameter key is required"}]);
        return;
    }

    NSString *profileName = [AiSettingsTools profileNameForParams:params];
    NSString *profileField = [AiSettingsTools profileKeyMap][key];

    // 实例生效值：resolveKey 语义（实例值优先，回退全局）
    id effective = nil;
    if (profileField) {
        NSMutableDictionary *prof = [AiSettingsTools profileDictionaryForName:profileName];
        effective = [PLProfiles profile:prof resolveKey:profileField];
    }
    // 全局值
    id global = getPrefObject(key);

    NSString *globalDesc = [AiSettingsTools stringFromValue:global];
    if ([key isEqualToString:@"video.renderer"]) {
        globalDesc = [AiSettingsTools rendererFriendlyName:[AiSettingsTools stringFromValue:global]];
    }

    NSString *effectiveDesc = profileField ? [AiSettingsTools stringFromValue:effective] : globalDesc;
    if (profileField && [key isEqualToString:@"video.renderer"]) {
        effectiveDesc = [AiSettingsTools rendererFriendlyName:[AiSettingsTools stringFromValue:effective]];
    }

    completion([NSString stringWithFormat:
                @"key: %@\nGlobal value: %@\nInstance value (%@): %@\nCurrent game directory: %@",
                key, globalDesc, profileName, effectiveDesc,
                [AiSettingsTools stringFromValue:getPrefObject(@"general.game_directory")]], nil);
}

#pragma mark - set_setting

- (void)performSetSetting:(NSDictionary *)params
              completion:(void (^)(NSString *, NSError *))completion {
    NSString *key = [params[@"key"] isKindOfClass:[NSString class]] ? params[@"key"] : @"";
    id value = params[@"value"];
    if (key.length == 0 || value == nil || [value isKindOfClass:[NSNull class]]) {
        completion(nil, [NSError errorWithDomain:@"AiTool" code:400
                                     userInfo:@{NSLocalizedDescriptionKey: @"Parameters key and value are required"}]);
        return;
    }

    // ---- 实例级键：写入 profile ----
    NSString *profileField = [AiSettingsTools profileKeyMap][key];
    if (profileField) {
        NSString *storageValue = nil;
        if ([key isEqualToString:@"video.renderer"]) {
            storageValue = [AiSettingsTools rendererStorageKeyForValue:[AiSettingsTools stringFromValue:value]];
            if (!storageValue) {
                completion(nil, [NSError errorWithDomain:@"AiTool" code:400
                                             userInfo:@{NSLocalizedDescriptionKey:
                                                 @"Invalid renderer. Choose auto/GL4ES/ANGLE/MobileGlues/Zink/MoltenVK/LTW"}]);
                return;
            }
        } else if ([key isEqualToString:@"video.graphics_api"]) {
            storageValue = [AiSettingsTools graphicsApiStorageKeyForValue:[AiSettingsTools stringFromValue:value]];
            if (!storageValue) {
                completion(nil, [NSError errorWithDomain:@"AiTool" code:400
                                             userInfo:@{NSLocalizedDescriptionKey:
                                                 @"Invalid graphics API. Choose default/prefer_vulkan/prefer_opengl"}]);
                return;
            }
        } else {
            storageValue = [AiSettingsTools stringFromValue:value];
        }

        NSString *profileName = [AiSettingsTools profileNameForParams:params];
        NSMutableDictionary *prof = [AiSettingsTools profileDictionaryForName:profileName];
        if (!prof) {
            completion(nil, [NSError errorWithDomain:@"AiTool" code:404
                                         userInfo:@{NSLocalizedDescriptionKey:
                                             [NSString stringWithFormat:@"Instance %@ doesn't exist", profileName]}]);
            return;
        }

        // 深拷贝后写回并保存（避免直接改动共享字典引发竞态）
        NSMutableDictionary *mutable = [prof mutableCopy];
        mutable[profileField] = storageValue;
        [PLProfiles.current.profiles setObject:mutable forKey:profileName];
        [PLProfiles.current save];
        [[NSNotificationCenter defaultCenter] postNotificationName:@"ReloadProfileList" object:nil];

        NSString *display = storageValue;
        if ([key isEqualToString:@"video.renderer"]) {
            display = [AiSettingsTools rendererFriendlyName:storageValue];
        }
        completion([NSString stringWithFormat:@"For instance \"%@\", set %@ to %@.",
                    profileName, key, display], nil);
        return;
    }

    // ---- 全局键：写入 LauncherPreferences ----
    if ([key isEqualToString:@"java.allocated_memory"]) {
        setPrefObject(@"java.allocated_memory", @([value integerValue]));
    } else if ([key isEqualToString:@"java.auto_ram"]) {
        NSString *desc = [value isKindOfClass:[NSString class]] ? (NSString *)value : [value description];
        BOOL on = [desc.lowercaseString hasPrefix:@"t"] || [desc isEqualToString:@"1"] || [desc isEqualToString:@"yes"];
        setPrefObject(@"java.auto_ram", @(on));
    } else if ([key isEqualToString:@"general.game_directory"]) {
        completion(nil, [NSError errorWithDomain:@"AiTool" code:400
                                     userInfo:@{NSLocalizedDescriptionKey:
                                         @"Changing the game directory key directly isn't recommended (its symlink has to be recreated). Use the create_instance tool to add an instance"}]);
        return;
    } else if ([key isEqualToString:@"general.download_source"] ||
               [key isEqualToString:@"java.java_args"] ||
               [key isEqualToString:@"control.default_ctrl"]) {
        setPrefObject(key, [AiSettingsTools stringFromValue:value]);
    } else {
        completion(nil, [NSError errorWithDomain:@"AiTool" code:400
                                     userInfo:@{NSLocalizedDescriptionKey:
                                         [NSString stringWithFormat:@"Unsupported setting key: %@ (see list_settings)", key]}]);
        return;
    }

    [[NSNotificationCenter defaultCenter] postNotificationName:@"ReloadProfileList" object:nil];
    completion([NSString stringWithFormat:@"Set global %@ to %@.", key, [AiSettingsTools stringFromValue:value]], nil);
}

@end
