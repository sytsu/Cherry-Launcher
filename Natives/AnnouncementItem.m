//
//  AnnouncementItem.m
//  Amethyst
//

#import "AnnouncementItem.h"
#import "utils.h"

@implementation AnnouncementItem

+ (instancetype)itemFromDictionary:(NSDictionary *)dict {
    if (![dict isKindOfClass:[NSDictionary class]]) return nil;
    // JSON null arrives as NSNull, which would crash later when used as a string.
    dict = [dict dictionaryWithValuesForKeys:[dict keysOfEntriesPassingTest:^BOOL(id key, id value, BOOL *stop) {
        return value != NSNull.null;
    }].allObjects];
    AnnouncementItem *item = [[AnnouncementItem alloc] init];
    item.announcementId = dict[@"id"] ?: @"";
    item.title = dict[@"title"] ?: @"";
    item.date = dict[@"date"] ?: @"";
    item.summary = dict[@"summary"] ?: @"";
    item.content = dict[@"content"] ?: @"";
    item.priority = dict[@"priority"] ?: @"normal";
    item.actionURL = dict[@"action_url"] ?: @"";
    item.actionTitle = dict[@"action_title"] ?: @"";
    item.imageURL = dict[@"image_url"] ?: @"";
    return item;
}

- (NSString *)formattedDateString {
    if (self.date.length == 0) return @"";
    // 解析 ISO 日期 "2026-07-23"
    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    fmt.dateFormat = @"yyyy-MM-dd";
    NSDate *date = [fmt dateFromString:self.date];
    if (!date) return self.date;

    NSDateFormatter *displayFmt = [[NSDateFormatter alloc] init];
    displayFmt.locale = [NSLocale localeWithLocaleIdentifier:AmeLauncherEffectiveLanguageCode()];
    displayFmt.dateStyle = NSDateFormatterLongStyle;
    displayFmt.timeStyle = NSDateFormatterNoStyle;
    return [displayFmt stringFromDate:date];
}

@end
