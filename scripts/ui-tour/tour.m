// Injected into the app in the Simulator: opens every screen and asks the host for a screenshot of each
#import <UIKit/UIKit.h>
#import <objc/message.h>

@interface NSObject (Tour)
- (void)openViewControllerOfClass:(Class)c;
- (void)selectAccount:(id)sender;
- (void)launchMinecraft:(id)sender;
- (void)openDownloadCenter;
- (void)openMinecraftNews;
- (void)openAnnouncements;
- (void)versionClosePicker;
- (id)initWithInput:(NSString *)input;
- (void)loginWithCallback:(void(^)(id, BOOL))callback;
- (void)actionEditProfile:(id)profile;
@end

static NSString *dir;
static UIWindow *win(void) {
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class])
            for (UIWindow *w in ((UIWindowScene *)s).windows) if ([w.rootViewController isKindOfClass:UISplitViewController.class]) return w;
    return nil;
}
static UISplitViewController *split(void) { return (id)win().rootViewController; }
static UINavigationController *nav(void) { return (id)split().viewControllers.lastObject; }
static UIViewController *menu(void) { return ((UINavigationController *)split().viewControllers.firstObject).viewControllers.firstObject; }
static void say(NSString *s) {
    NSString *p = [dir stringByAppendingPathComponent:@"tour.log"];
    NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:p];
    if (!h) { [@"" writeToFile:p atomically:NO encoding:4 error:nil]; h = [NSFileHandle fileHandleForWritingAtPath:p]; }
    [h seekToEndOfFile]; [h writeData:[[s stringByAppendingString:@"\n"] dataUsingEncoding:4]]; [h closeFile];
}
static NSMutableArray *steps;
static int n;
static void add(NSString *name, void (^block)(void)) { [steps addObject:@[name, [block copy]]]; }
static void shoot(NSString *name, void (^then)(void)) {
    NSString *want = [NSString stringWithFormat:@"%@/%02d-%@.want", dir, n++, name];
    [@"" writeToFile:want atomically:NO encoding:4 error:nil];
    [NSTimer scheduledTimerWithTimeInterval:0.2 repeats:YES block:^(NSTimer *t) {
        if ([NSFileManager.defaultManager fileExistsAtPath:want]) return;   // the host removes it
        [t invalidate]; then();
    }];
}
static void next(void) {
    if (!steps.count) { say(@"END"); [@"" writeToFile:[dir stringByAppendingPathComponent:@"finished"] atomically:NO encoding:4 error:nil]; return; }
    NSArray *s = steps.firstObject; [steps removeObjectAtIndex:0];
    @try { ((void(^)(void))s[1])(); } @catch (NSException *e) { say([NSString stringWithFormat:@"EXCEPTION in %@: %@", s[0], e]); }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        UIViewController *top = win().rootViewController; while (top.presentedViewController) top = top.presentedViewController;
        UIViewController *t = nav().topViewController;
        say([NSString stringWithFormat:@"%02d %@ | detail=%@ barHidden=%d toolbarHidden=%d toolbarItems=%lu left=%lu right=%lu | top=%@%@", n, s[0], t.class, nav().navigationBarHidden, nav().toolbarHidden,
            (unsigned long)t.toolbarItems.count, (unsigned long)t.navigationItem.leftBarButtonItems.count, (unsigned long)t.navigationItem.rightBarButtonItems.count, top.class,
            [top isKindOfClass:UIAlertController.class] ? [NSString stringWithFormat:@" \"%@\" / \"%@\"", top.title, ((UIAlertController *)top).message] : @""]);
        shoot(s[0], ^{ next(); });
    });
}
static void dismiss(void) { [win().rootViewController dismissViewControllerAnimated:NO completion:nil]; }
static void start(void) {
    steps = [NSMutableArray new];
    add(@"start", ^{});
    add(@"dismiss", ^{ dismiss(); if (split().displayMode == UISplitViewControllerDisplayModeOneOverSecondary) [split() hideColumn:UISplitViewControllerColumnPrimary]; });
    add(@"sidebar", ^{ [split() showColumn:UISplitViewControllerColumnPrimary]; });
    for (NSString *c in @[@"VersionManagerViewController", @"DownloadViewController", @"TerracottaViewController",
                          @"AISessionListViewController", @"LauncherPreferencesViewController", @"LauncherProfilesViewController"])
        add(c, ^{ dismiss(); [menu() openViewControllerOfClass:NSClassFromString(c)]; if (split().displayMode == UISplitViewControllerDisplayModeOneOverSecondary) [split() hideColumn:UISplitViewControllerColumnPrimary]; });
    add(@"news-again", ^{ [menu() openViewControllerOfClass:NSClassFromString(@"LauncherNewsViewController")]; });
    for (int i = 0; i < 3; i++) add(@"news-later", ^{});
    add(@"profiles-again", ^{ [menu() openViewControllerOfClass:NSClassFromString(@"LauncherProfilesViewController")]; });
    add(@"editor", ^{
        id p = [NSClassFromString(@"PLProfiles") valueForKey:@"current"];
        [(id)nav().topViewController actionEditProfile:[[p valueForKey:@"profiles"] allValues].firstObject];
    });
    for (NSString *c in @[@"ModsManagerViewController", @"ShadersManagerViewController", @"ResourcePacksManagerViewController", @"DataPacksManagerViewController", @"WorldsManagerViewController"])
        add(c, ^{
            UINavigationController *e = (id)win().rootViewController.presentedViewController;
            [e popToRootViewControllerAnimated:NO];
            UITableViewController *ed = (id)e.viewControllers.firstObject;
            NSArray *rows = [ed valueForKey:@"prefContents"][0]; NSString *key = [[[c lowercaseString] componentsSeparatedByString:@"manager"] firstObject];
            for (NSUInteger i = 0; i < rows.count; i++) if ([rows[i][@"key"] isEqual:key]) {
                [ed tableView:ed.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:i inSection:0]]; return; }
            say([@"ROW NOT FOUND " stringByAppendingString:key]);
        });
    add(@"picker", ^{ dismiss(); [[nav() valueForKey:@"versionTextField"] becomeFirstResponder]; });
    add(@"play-no-account", ^{ [[nav() valueForKey:@"versionTextField"] resignFirstResponder]; [(id)nav() launchMinecraft:[nav() valueForKey:@"buttonInstall"] ?: [nav() valueForKey:@"buttonInstallItem"]]; });
    add(@"local-login", ^{ dismiss(); [[[NSClassFromString(@"LocalAuthenticator") alloc] initWithInput:@"Tester"] loginWithCallback:^(id s, BOOL ok) { say([NSString stringWithFormat:@"login %@ %d", s, ok]); }]; [(id)menu() performSelector:@selector(updateAccountInfo)]; });
    add(@"accounts", ^{ [(id)menu() selectAccount:nav().topViewController.navigationItem.rightBarButtonItems.firstObject]; });
    add(@"play-local-account", ^{ dismiss(); [(id)nav() launchMinecraft:nil]; });
    add(@"play-local-account-later", ^{});
    add(@"download-center", ^{ dismiss(); [(id)nav() openDownloadCenter]; });
    add(@"mc-news", ^{ dismiss(); [menu() openViewControllerOfClass:NSClassFromString(@"LauncherNewsViewController")]; [(id)nav().topViewController openMinecraftNews]; });
    next();
}
__attribute__((constructor)) static void load(void) {
    dir = @(getenv("TOUR_DIR") ?: "/tmp/tour");
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil queue:nil usingBlock:^(NSNotification *x) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 6 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ start(); });
    }];
}
