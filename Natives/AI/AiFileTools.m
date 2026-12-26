//
//  AiFileTools.m
//  Amethyst
//

#import "AiFileTools.h"
#import "LauncherPreferences.h"

static NSString * const kAiToolDomain = @"AiTool";

@interface AiFileTools ()
@property (nonatomic, copy) NSString *internalName;
@end

@implementation AiFileTools

- (instancetype)initWithName:(NSString *)name {
    self = [super init];
    if (self) {
        _internalName = name ?: @"";
    }
    return self;
}

- (NSString *)name {
    return self.internalName;
}

- (AiToolPermission)permission {
    if ([self.internalName isEqualToString:@"write_file"] || [self.internalName isEqualToString:@"edit_file"]) {
        return AiToolPermissionControlledWrite;
    }
    if ([self.internalName isEqualToString:@"delete_file"]) {
        return AiToolPermissionDangerousWrite;
    }
    return AiToolPermissionReadOnly;
}

- (NSString *)summary {
    if ([self.internalName isEqualToString:@"list_files"]) {
        return @"List the files and subfolders of a folder (not recursive). "
               "\nParameters: path (string, optional, defaults to the current instance's folder). "
               "\nReturns a JSON array of items with name, type (file/dir), size (bytes) and modifiedUnixTS (modification time), sorted by name.";
    }
    if ([self.internalName isEqualToString:@"read_file"]) {
        return @"Read a text file. "
               "\nParameters: path (string, required), maxChars (number, optional, default 8000, longer files are cut). "
               "\nReturns the file's text, or \"Can't read a binary file\" for binary files.";
    }
    if ([self.internalName isEqualToString:@"grep_files"]) {
        return @"Search a file for lines that match a regular expression. "
               "\nParameters: path (string, optional, defaults to the current instance's folder), pattern (string, required, regular expression), "
               "recursive (boolean, optional, default NO), maxResults (number, optional, default 50). "
               "\nReturns a JSON array {path, lineNumber, line}.";
    }
    if ([self.internalName isEqualToString:@"write_file"]) {
        return @"Write a text file (atomic, creates parent folders). "
               "\nParameters: path (string, required), content (string, required). "
               "\nReturns \"Wrote N characters\". Overwrites existing content.";
    }
    if ([self.internalName isEqualToString:@"edit_file"]) {
        return @"Replace an exact piece of text in a file. "
               "\nParameters: path (string, required), oldText (string, required), newText (string, required). "
               "\nOnly replaces when oldText appears exactly once in the file; otherwise returns an error with the number of matches.";
    }
    if ([self.internalName isEqualToString:@"delete_file"]) {
        return @"Delete a file (dangerous). "
               "\nParameters: path (string, required). "
               "\nFor safety, only text files can be deleted (.txt/.log/.json/.properties/.toml/.md/.cfg/.yml/.yaml/.xml/.xaml/.lang and similar), not folders. "
               "\nReturns \"Deleted\".";
    }
    return @"File tools";
}

#pragma mark - 沙盒路径安全

/// 当前实例根目录（POJAV_GAME_DIR 或其回退）
+ (NSString *)currentGameRoot {
    const char *root = getenv("POJAV_GAME_DIR");
    if (root && strlen(root) > 0) return @(root);
    const char *home = getenv("POJAV_HOME");
    if (home && strlen(home) > 0) {
        NSString *name = getPrefObject(@"general.game_directory");
        if (name.length == 0) name = @"default";
        return [NSString stringWithFormat:@"%s/instances/%@", home, name];
    }
    return [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
}

/// 文件工具合法根目录：启动器目录（POJAV_HOME；未设置时回退 Documents 下的启动器目录，
/// 与 main.m 初始化逻辑一致——沙盒内即 Documents 本身，非沙盒为 Documents/AngelAuraAmethyst）。
/// instances/*（mods/saves/resourcepacks 等）均位于其下；
/// 经 realpath 归一化以匹配 POJAV_GAME_DIR 符号链接解析后的真实前缀，避免误判越界。
/// enhance-ai-agent Task 16：从「整个 App 沙盒」收紧为启动器目录，杜绝读写容器外文件。
+ (NSString *)sandboxRoot {
    NSString *root = nil;
    const char *homeEnv = getenv("POJAV_HOME");
    if (homeEnv && strlen(homeEnv) > 0) {
        root = @(homeEnv);
    } else {
        NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
        BOOL isNotSandboxed = [NSHomeDirectory().lastPathComponent isEqualToString:NSUserName()];
        root = isNotSandboxed ? [docs stringByAppendingPathComponent:@"AngelAuraAmethyst"] : docs;
    }
    if (root.length == 0) root = NSHomeDirectory();
    const char *rootStart = [root UTF8String];
    if (rootStart) {
        char *real = realpath(rootStart, NULL);
        if (real) {
            NSString *realRoot = @(real);
            free(real);
            return realRoot;
        }
    }
    return [root stringByStandardizingPath];
}

+ (nullable NSString *)resolveSafely:(NSString *)path {
    if (path.length == 0) return nil;
    NSString *stdRoot = [self sandboxRoot];

    BOOL usedGameDir = ([path rangeOfString:@"$GAMEDIR"].location != NSNotFound);
    NSString *worked = path;
    if (usedGameDir) {
        NSString *gameRoot = [self currentGameRoot];
        worked = [worked stringByReplacingOccurrencesOfString:@"$GAMEDIR" withString:(gameRoot.length ? gameRoot : stdRoot)];
    }

    NSString *joined;
    if (usedGameDir) {
        joined = worked; // 已被替换为物理绝对路径（在沙盒内）
    } else if ([worked hasPrefix:@"/"]) {
        // 绝对物理路径（可能是 getenv("POJAV_GAME_DIR") 直接返回的实例根，
        // 也可能是 /var/.../Documents/... 等沙盒内文件）。
        // 关键修复（list_files 越界）：此前把一切 "以 / 开头的路径" 都当作
        // "相对 Documents 拼接"，导致传入实例根的绝对路径被拼成 Documents/<容器绝对路径>，
        // 必然越界；也导致不给 path（默认取 currentGameRoot 绝对路径）时报越界。
        // 现在绝对路径原样使用，是否越界由下方基于容器根的检查统一裁决。
        joined = worked;
    } else {
        // 相对路径：相对当前实例根
        joined = [[self currentGameRoot] stringByAppendingPathComponent:worked];
    }

    // 标准化（去 ./ ..、解析符号链接），随后做沙盒越界检查
    NSString *std = [joined stringByResolvingSymlinksInPath];
    stdRoot = [stdRoot stringByResolvingSymlinksInPath];
    NSString *prefix = [stdRoot hasSuffix:@"/"] ? stdRoot : [stdRoot stringByAppendingString:@"/"];
    if (![std isEqualToString:stdRoot] && ![std hasPrefix:prefix]) {
        return nil; // 越界
    }
    return std;
}

#pragma mark - 执行分发

- (void)execute:(NSDictionary<NSString *, id> *)params
     completion:(void (^)(NSString * _Nullable result, NSError * _Nullable error))completion {
    if (!completion) return;

    if ([self.internalName isEqualToString:@"list_files"]) { [self performListFiles:params completion:completion]; return; }
    if ([self.internalName isEqualToString:@"read_file"])   { [self performReadFile:params completion:completion]; return; }
    if ([self.internalName isEqualToString:@"grep_files"])  { [self performGrepFiles:params completion:completion]; return; }
    if ([self.internalName isEqualToString:@"write_file"])  { [self performWriteFile:params completion:completion]; return; }
    if ([self.internalName isEqualToString:@"edit_file"])   { [self performEditFile:params completion:completion]; return; }
    if ([self.internalName isEqualToString:@"delete_file"]) { [self performDeleteFile:params completion:completion]; return; }

    NSError *err = [NSError errorWithDomain:kAiToolDomain code:404
                                   userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"Unknown tool %@", self.internalName]}];
    completion(nil, err);
}

- (NSError *)errorWithCode:(NSInteger)code message:(NSString *)message {
    return [NSError errorWithDomain:kAiToolDomain code:code
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

#pragma mark - list_files

- (void)performListFiles:(NSDictionary *)params completion:(void(^)(NSString *, NSError *))completion {
    NSString *path = [params[@"path"] isKindOfClass:[NSString class]] ? params[@"path"] : nil;
    if (path.length == 0) path = [[self class] currentGameRoot];
    NSString *resolved = [[self class] resolveSafely:path];
    if (!resolved) { completion(nil, [self errorWithCode:403 message:@"The path is invalid or outside the allowed folder"]); return; }

    NSArray *items = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:resolved error:nil];
    if (!items) { completion(nil, [self errorWithCode:404 message:@"The folder doesn't exist"]); return; }

    NSMutableArray *entries = [NSMutableArray array];
    for (NSString *name in items) {
        if ([name hasPrefix:@"."]) continue;
        NSString *full = [resolved stringByAppendingPathComponent:name];
        BOOL isDir = NO;
        if (![[NSFileManager defaultManager] fileExistsAtPath:full isDirectory:&isDir]) continue;
        NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:full error:nil];
        long long size = isDir ? 0 : [attrs[NSFileSize] longLongValue];
        double ts = [attrs[NSFileModificationDate] timeIntervalSince1970];
        [entries addObject:@{
            @"name": name,
            @"type": isDir ? @"dir" : @"file",
            @"size": @(size),
            @"modifiedUnixTS": @(ts),
        }];
    }
    [entries sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"name"] localizedCaseInsensitiveCompare:b[@"name"]];
    }];
    completion([self jsonStringFromObject:entries], nil);
}

#pragma mark - read_file

- (void)performReadFile:(NSDictionary *)params completion:(void(^)(NSString *, NSError *))completion {
    NSString *path = [params[@"path"] isKindOfClass:[NSString class]] ? params[@"path"] : nil;
    if (path.length == 0) { completion(nil, [self errorWithCode:400 message:@"Parameter path is required"]); return; }
    NSString *resolved = [[self class] resolveSafely:path];
    if (!resolved) { completion(nil, [self errorWithCode:403 message:@"The path is invalid or outside the allowed folder"]); return; }

    NSUInteger maxChars = 8000;
    NSNumber *maxNum = params[@"maxChars"];
    if ([maxNum isKindOfClass:[NSNumber class]]) {
        NSInteger v = maxNum.integerValue;
        if (v > 0) maxChars = (NSUInteger)v;
    }

    NSData *data = [NSData dataWithContentsOfFile:resolved];
    if (!data) { completion(nil, [self errorWithCode:404 message:@"The file doesn't exist or can't be read"]); return; }

    // 二进制检测：包含 NUL 字节，或无法按 UTF-8 解码
    BOOL hasNull = [data rangeOfData:[NSData dataWithBytes:"\0" length:1] options:0 range:NSMakeRange(0, data.length)].location != NSNotFound;
    if (hasNull) { completion(@"Can't read a binary file", nil); return; }
    NSString *content = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (!content) {
        content = [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
    }
    if (!content) { completion(@"Can't read a binary file", nil); return; }
    if (content.length > maxChars) {
        content = [NSString stringWithFormat:@"(Too long, showing the first %lu characters)\n%@", (unsigned long)maxChars,
                   [content substringToIndex:maxChars]];
    }
    completion(content, nil);
}

#pragma mark - grep_files

- (void)performGrepFiles:(NSDictionary *)params completion:(void(^)(NSString *, NSError *))completion {
    NSString *path = [params[@"path"] isKindOfClass:[NSString class]] ? params[@"path"] : nil;
    if (path.length == 0) path = [[self class] currentGameRoot];
    NSString *pattern = [params[@"pattern"] isKindOfClass:[NSString class]] ? params[@"pattern"] : nil;
    if (pattern.length == 0) { completion(nil, [self errorWithCode:400 message:@"Parameter pattern (regular expression) is required"]); return; }
    NSString *resolved = [[self class] resolveSafely:path];
    if (!resolved) { completion(nil, [self errorWithCode:403 message:@"The path is invalid or outside the allowed folder"]); return; }

    BOOL recursive = NO;
    NSNumber *recNum = params[@"recursive"];
    if ([recNum isKindOfClass:[NSNumber class]]) recursive = recNum.boolValue;

    NSUInteger maxResults = 50;
    NSNumber *maxNum = params[@"maxResults"];
    if ([maxNum isKindOfClass:[NSNumber class]] && maxNum.integerValue >= 0) maxResults = (NSUInteger)maxNum.integerValue;
    if (maxResults == 0) maxResults = 50;

    NSError *regexError = nil;
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:&regexError];
    if (!regex) {
        completion(nil, [self errorWithCode:400 message:[NSString stringWithFormat:@"Invalid regular expression: %@", regexError.localizedDescription]]);
        return;
    }

    NSMutableArray *results = [NSMutableArray array];
    NSMutableArray *pendingDirs = [NSMutableArray arrayWithObject:resolved];
    NSFileManager *fm = [NSFileManager defaultManager];

    while (pendingDirs.count > 0 && results.count < maxResults) {
        NSString *dir = [pendingDirs lastObject];
        [pendingDirs removeLastObject];
        NSArray *items = [fm contentsOfDirectoryAtPath:dir error:nil];
        for (NSString *name in items) {
            if ([name hasPrefix:@"."]) continue;
            if (results.count >= maxResults) break;
            NSString *full = [dir stringByAppendingPathComponent:name];
            BOOL isDir = NO;
            if (![fm fileExistsAtPath:full isDirectory:&isDir]) continue;
            if (isDir) {
                if (recursive) [pendingDirs addObject:full];
                continue;
            }
            NSData *data = [fm contentsAtPath:full];
            if (!data) continue;
            NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            if (!text) continue;
            NSArray<NSString *> *lines = [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
            NSUInteger lineNumber = 1;
            for (NSString *line in lines) {
                if (results.count >= maxResults) break;
                if ([regex numberOfMatchesInString:line options:0 range:NSMakeRange(0, line.length)] > 0) {
                    [results addObject:@{
                        @"path": name,
                        @"lineNumber": @(lineNumber),
                        @"line": line,
                    }];
                }
                lineNumber++;
            }
        }
    }
    completion([self jsonStringFromObject:results], nil);
}

#pragma mark - write_file

- (void)performWriteFile:(NSDictionary *)params completion:(void(^)(NSString *, NSError *))completion {
    NSString *path = [params[@"path"] isKindOfClass:[NSString class]] ? params[@"path"] : nil;
    NSString *content = [params[@"content"] isKindOfClass:[NSString class]] ? params[@"content"] : @"";
    if (path.length == 0) { completion(nil, [self errorWithCode:400 message:@"Parameter path is required"]); return; }
    if (![params[@"content"] isKindOfClass:[NSString class]]) {
        completion(nil, [self errorWithCode:400 message:@"Parameter content is required"]); return;
    }
    NSString *resolved = [[self class] resolveSafely:path];
    if (!resolved) { completion(nil, [self errorWithCode:403 message:@"The path is invalid or outside the allowed folder"]); return; }

    NSString *parentDir = [resolved stringByDeletingLastPathComponent];
    NSError *dirError = nil;
    [[NSFileManager defaultManager] createDirectoryAtPath:parentDir withIntermediateDirectories:YES attributes:nil error:&dirError];
    if (dirError) { completion(nil, [self errorWithCode:500 message:[NSString stringWithFormat:@"Failed to create the folder: %@", dirError.localizedDescription]]); return; }

    NSData *data = [content dataUsingEncoding:NSUTF8StringEncoding];
    NSError *writeError = nil;
    BOOL ok = [data writeToURL:[NSURL fileURLWithPath:resolved] options:NSDataWritingAtomic error:&writeError];
    if (!ok) {
        completion(nil, [self errorWithCode:500 message:[NSString stringWithFormat:@"Write failed: %@", writeError.localizedDescription]]);
        return;
    }
    completion([NSString stringWithFormat:@"Wrote %lu characters", (unsigned long)content.length], nil);
}

#pragma mark - edit_file

- (void)performEditFile:(NSDictionary *)params completion:(void(^)(NSString *, NSError *))completion {
    NSString *path = [params[@"path"] isKindOfClass:[NSString class]] ? params[@"path"] : nil;
    NSString *oldText = [params[@"oldText"] isKindOfClass:[NSString class]] ? params[@"oldText"] : nil;
    NSString *newText = [params[@"newText"] isKindOfClass:[NSString class]] ? params[@"newText"] : @"";
    if (path.length == 0) { completion(nil, [self errorWithCode:400 message:@"Parameter path is required"]); return; }
    if (oldText.length == 0) { completion(nil, [self errorWithCode:400 message:@"Parameter oldText is required"]); return; }
    if (![params[@"newText"] isKindOfClass:[NSString class]]) { completion(nil, [self errorWithCode:400 message:@"Parameter newText is required"]); return; }
    NSString *resolved = [[self class] resolveSafely:path];
    if (!resolved) { completion(nil, [self errorWithCode:403 message:@"The path is invalid or outside the allowed folder"]); return; }

    NSError *readError = nil;
    NSString *content = [NSString stringWithContentsOfFile:resolved encoding:NSUTF8StringEncoding error:&readError];
    if (!content) { completion(nil, [self errorWithCode:404 message:@"The file can't be read or doesn't exist"]); return; }

    // 统计 oldText 出现次数
    NSUInteger occurrences = 0;
    NSRange searchRange = NSMakeRange(0, content.length);
    while (searchRange.location < content.length) {
        NSRange found = [content rangeOfString:oldText options:0 range:searchRange];
        if (found.location == NSNotFound) break;
        occurrences++;
        NSUInteger next = found.location + found.length;
        searchRange.location = next;
        searchRange.length = content.length - next;
    }
    if (occurrences != 1) {
        completion(nil, [self errorWithCode:422 message:[NSString stringWithFormat:@"oldText is missing or not unique (found %lu times)", (unsigned long)occurrences]]);
        return;
    }

    NSString *newContent = [content stringByReplacingOccurrencesOfString:oldText withString:newText
                                                                 options:0 range:NSMakeRange(0, content.length)];
    NSData *data = [newContent dataUsingEncoding:NSUTF8StringEncoding];
    NSError *writeError = nil;
    if (![data writeToURL:[NSURL fileURLWithPath:resolved] options:NSDataWritingAtomic error:&writeError]) {
        completion(nil, [self errorWithCode:500 message:[NSString stringWithFormat:@"Failed to write the file: %@", writeError.localizedDescription]]);
        return;
    }
    completion(@"Changed", nil);
}

#pragma mark - delete_file

/// 允许删除的文件扩展名白名单（文本类）
+ (NSSet<NSString *> *)deletableExtensions {
    static NSSet *set = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        set = [NSSet setWithArray:@[@"txt", @"log", @"json", @"properties", @"toml", @"md", @"cfg",
                                     @"yml", @"yaml", @"xml", @"xaml", @"lang", @"ini", @"export",
                                     @"conf", @"gradle", @"fnf", @"more"]];
    });
    return set;
}

- (void)performDeleteFile:(NSDictionary *)params completion:(void(^)(NSString *, NSError *))completion {
    NSString *path = [params[@"path"] isKindOfClass:[NSString class]] ? params[@"path"] : nil;
    if (path.length == 0) { completion(nil, [self errorWithCode:400 message:@"Parameter path is required"]); return; }
    NSString *resolved = [[self class] resolveSafely:path];
    if (!resolved) { completion(nil, [self errorWithCode:403 message:@"The path is invalid or outside the allowed folder"]); return; }

    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:resolved isDirectory:&isDir]) {
        completion(nil, [self errorWithCode:404 message:@"The file doesn't exist"]); return;
    }
    if (isDir) {
        completion(nil, [self errorWithCode:403 message:@"For safety, only files can be deleted, not folders"]); return;
    }
    NSString *ext = [[resolved pathExtension] lowercaseString];
    if (![[[self class] deletableExtensions] containsObject:ext]) {
        completion(nil, [self errorWithCode:403 message:[NSString stringWithFormat:@"For safety, only text files can be deleted (.%@ isn't supported)", ext]]);
        return;
    }
    NSError *removeError = nil;
    if (![fm removeItemAtPath:resolved error:&removeError]) {
        completion(nil, [self errorWithCode:500 message:[NSString stringWithFormat:@"Delete failed: %@", removeError.localizedDescription]]);
        return;
    }
    completion(@"Deleted", nil);
}

#pragma mark - 工具

- (NSString *)jsonStringFromObject:(id)object {
    if (![NSJSONSerialization isValidJSONObject:object]) return @"[]";
    NSData *data = [NSJSONSerialization dataWithJSONObject:object options:0 error:nil];
    if (!data) return @"[]";
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

@end