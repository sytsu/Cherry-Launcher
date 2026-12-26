#import "authenticator/BaseAuthenticator.h"
#import "AI/AISessionListViewController.h"
#import "AccountListViewController.h"
#import "AFNetworking.h"
#import "ALTServerConnection.h"
#import "AvatarManager.h"
#import "DownloadViewController.h"
#import "LauncherNavigationController.h"
#import "LauncherMenuViewController.h"
#import "LauncherNewsViewController.h"
#import "LauncherPreferences.h"
#import "LauncherPreferencesViewController.h"
#import "LauncherProfilesViewController.h"
#import "MultiplayerViewController.h"
#import "PLProfiles.h"
#import "TerracottaBridge.h"
#import "TerracottaManager.h"
#import "TerracottaViewController.h"
#import "UIButton+AFNetworking.h"
#import "UIImageView+AFNetworking.h"
#import "UIKit+hook.h"
#import "VersionManagerViewController.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

#include <dlfcn.h>

@implementation LauncherMenuCustomItem

+ (LauncherMenuCustomItem *)title:(NSString *)title imageName:(NSString *)imageName action:(id)action {
    LauncherMenuCustomItem *item = [[LauncherMenuCustomItem alloc] init];
    item.title = title;
    item.imageName = imageName;
    item.action = action;
    return item;
}

+ (LauncherMenuCustomItem *)title:(NSString *)title imageName:(NSString *)imageName viewController:(UIViewController *)vc {
    LauncherMenuCustomItem *item = [[LauncherMenuCustomItem alloc] init];
    item.title = title;
    item.imageName = imageName;
    // View controllers are put into an array to keep its state
    item.vcArray = @[vc];
    return item;
}

@end

@interface LauncherMenuViewController()
@property(nonatomic) NSMutableArray<LauncherMenuCustomItem*> *options;
@property(nonatomic) UILabel *statusLabel;
@property(nonatomic) int lastSelectedIndex;
@end

@implementation LauncherMenuViewController

#define contentNavigationController ((LauncherNavigationController *)self.splitViewController.viewControllers[1])

- (void)viewDidLoad {
    [super viewDidLoad];
    
    self.isInitialVc = YES;
    
    UIImageView *titleView = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"AppLogo"]];
    [titleView setContentMode:UIViewContentModeScaleAspectFit];
    self.navigationItem.titleView = titleView;
    [titleView sizeToFit];
    
    // Terracotta is the main multiplayer screen; builds without it only have ZeroTier
    UIViewController *multiplayerVC = [TerracottaBridge isAvailable] ?
        [TerracottaViewController new] :
        [[MultiplayerViewController alloc] initWithMode:MultiplayerVCModeLauncher];
    self.options = @[
        [LauncherMenuCustomItem title:localize(@"News", nil) imageName:@"MenuNews" viewController:[LauncherNewsViewController new]],
        [LauncherMenuCustomItem title:localize(@"Profiles", nil) imageName:@"MenuProfiles" viewController:[LauncherProfilesViewController new]],
        [LauncherMenuCustomItem title:localize(@"tab.instances", nil) imageName:@"square.stack.3d.up" viewController:[VersionManagerViewController new]],
        [LauncherMenuCustomItem title:localize(@"tab.download", nil) imageName:@"arrow.down.circle" viewController:[DownloadViewController new]],
        [LauncherMenuCustomItem title:localize(@"game.menu.multiplayer", nil) imageName:@"person.2" viewController:multiplayerVC],
        [LauncherMenuCustomItem title:localize(@"tab.ai", nil) imageName:@"text.bubble" viewController:[AISessionListViewController new]],
        [LauncherMenuCustomItem title:localize(@"Settings", nil) imageName:@"MenuSettings" viewController:[LauncherPreferencesViewController new]],
    ].mutableCopy;
    if (realUIIdiom != UIUserInterfaceIdiomTV) {
        [self.options addObject:(id)[LauncherMenuCustomItem
                                     title:localize(@"launcher.menu.custom_controls", nil)
                                     imageName:@"MenuCustomControls" action:^{
            [contentNavigationController performSelector:@selector(enterCustomControls)];
        }]];
    }
    [self.options addObject:
     (id)[LauncherMenuCustomItem
          title:localize(@"launcher.menu.execute_jar", nil)
          imageName:@"MenuInstallJar" action:^{
        [contentNavigationController performSelector:@selector(enterModInstaller)];
    }]];
    
    // TODO: Finish log-uploading service integration
    [self.options addObject:
     (id)[LauncherMenuCustomItem
          title:localize(@"login.menu.sendlogs", nil)
          imageName:@"square.and.arrow.up" action:^{
        NSString *latestlogPath = [NSString stringWithFormat:@"file://%s/latestlog.old.txt", getenv("POJAV_HOME")];
        NSLog(@"Path is %@", latestlogPath);
        UIActivityViewController *activityVC;
        if (realUIIdiom != UIUserInterfaceIdiomTV) {
            activityVC = [[UIActivityViewController alloc]
                          initWithActivityItems:@[[NSURL URLWithString:latestlogPath]]
                          applicationActivities:nil];
        } else {
            dlopen("/System/Library/PrivateFrameworks/SharingUI.framework/SharingUI", RTLD_GLOBAL);
            activityVC =
            [[NSClassFromString(@"SFAirDropSharingViewControllerTV") alloc]
             performSelector:@selector(initWithSharingItems:)
             withObject:@[[NSURL URLWithString:latestlogPath]]];
        }
        activityVC.popoverPresentationController.sourceView = titleView;
        activityVC.popoverPresentationController.sourceRect = titleView.bounds;
        [self presentViewController:activityVC animated:YES completion:nil];
    }]];
    
    NSDateFormatter *dateFormatter = [[NSDateFormatter alloc] init];
    dateFormatter.dateFormat = @"MM-dd";
    NSString* date = [dateFormatter stringFromDate:NSDate.date];
    if([date isEqualToString:@"06-29"] || [date isEqualToString:@"06-30"] || [date isEqualToString:@"07-01"]) {
        [self.options addObject:(id)[LauncherMenuCustomItem
                                     title:@"Technoblade never dies!"
                                     imageName:@"" action:^{
            openLink(self, [NSURL URLWithString:@"https://youtu.be/DPMluEVUqS0"]);
        }]];
    }
    
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    
    self.navigationController.toolbarHidden = NO;
    UIActivityIndicatorViewStyle indicatorStyle = UIActivityIndicatorViewStyleMedium;
    UIActivityIndicatorView *toolbarIndicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:indicatorStyle];
    [toolbarIndicator startAnimating];
    self.toolbarItems = @[
        [[UIBarButtonItem alloc] initWithCustomView:toolbarIndicator],
        [[UIBarButtonItem alloc] init]
    ];
    self.toolbarItems[1].tintColor = UIColor.labelColor;
    
    // Setup the account button
    self.accountBtnItem = [self drawAccountButton];
    
    [self updateAccountInfo];
    
    NSIndexPath *indexPath = [NSIndexPath indexPathForRow:1 inSection:0];
    [self.tableView selectRowAtIndexPath:indexPath animated:YES scrollPosition:UITableViewScrollPositionNone];
    [self tableView:self.tableView didSelectRowAtIndexPath:indexPath];
    self.lastSelectedIndex = 1;
    
    [self displayProgress:localize(@"login.jit.checking", nil)];
    if (isJITEnabled(false) || (AMEJailbreakNativeJITPathApplies() && AMEJailbreakNativeJITReady())) {
        [self displayProgress:localize(@"login.jit.enabled", nil)];
        [self displayProgress:nil];
    } else if (@available(iOS 17.0, *)) {
        // enabling JIT for 17.0+ is done when we actually launch the game
        [self displayProgress:localize(@"i18n_str_422", nil)];
        [self displayProgress:nil];
    } else {
        [self enableJITWithAltKit];
    }

    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(showDownloadPage)
        name:@"ShowDownloadPage" object:nil];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)showDownloadPage {
    [self openViewControllerOfClass:DownloadViewController.class];
}

- (void)openViewControllerOfClass:(Class)vcClass {
    for (NSUInteger i = 0; i < self.options.count; i++) {
        if (![self.options[i].vcArray.firstObject isKindOfClass:vcClass]) continue;
        NSIndexPath *indexPath = [NSIndexPath indexPathForRow:i inSection:0];
        [self.tableView selectRowAtIndexPath:indexPath animated:NO scrollPosition:UITableViewScrollPositionNone];
        [self tableView:self.tableView didSelectRowAtIndexPath:indexPath];
        return;
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self restoreHighlightedSelection];
}

- (UIBarButtonItem *)drawAccountButton {
    if (!self.accountBtnItem) {
        self.accountButton = [UIButton buttonWithType:UIButtonTypeCustom];
        [self.accountButton addTarget:self action:@selector(selectAccount:) forControlEvents:UIControlEventPrimaryActionTriggered];
        self.accountButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;

        self.accountButton.titleEdgeInsets = UIEdgeInsetsMake(0, 4, 0, -4);
        self.accountButton.contentEdgeInsets = UIEdgeInsetsMake(0, 0, 0, 12);
        self.accountButton.imageView.contentMode = UIViewContentModeScaleAspectFit;
        self.accountButton.titleLabel.lineBreakMode = NSLineBreakByWordWrapping;
        self.accountBtnItem = [[UIBarButtonItem alloc] initWithCustomView:self.accountButton];
    }

    [self updateAccountInfo];
    
    return self.accountBtnItem;
}

- (void)restoreHighlightedSelection {
    // Restore the selected row when the view appears again
    NSIndexPath *indexPath = [NSIndexPath indexPathForRow:self.lastSelectedIndex inSection:0];
    [self.tableView selectRowAtIndexPath:indexPath animated:NO scrollPosition:UITableViewScrollPositionNone];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return self.options.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"cell"];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"cell"];
    }

    cell.textLabel.text = [self.options[indexPath.row] title];
    
    UIImage *origImage = [UIImage systemImageNamed:[self.options[indexPath.row]
        performSelector:@selector(imageName)]];
    if (origImage) {
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(40, 40)];
        UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext*_Nonnull myContext) {
            CGFloat scaleFactor = MIN(40/origImage.size.width, 40/origImage.size.height);
            CGSize size = CGSizeMake(origImage.size.width*scaleFactor, origImage.size.height*scaleFactor);
            [origImage drawInRect:CGRectMake(20 - size.width/2, 20 - size.height/2, size.width, size.height)];
        }];
        cell.imageView.image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    
    if (origImage == nil) {
        cell.imageView.layer.magnificationFilter = kCAFilterNearest;
        cell.imageView.layer.minificationFilter = kCAFilterNearest;
        cell.imageView.image = [UIImage imageNamed:[self.options[indexPath.row]
            performSelector:@selector(imageName)]];
        cell.imageView.image = [cell.imageView.image _imageWithSize:CGSizeMake(40, 40)];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    LauncherMenuCustomItem *selected = self.options[indexPath.row];
    
    if (selected.action != nil) {
        [self restoreHighlightedSelection];
        ((LauncherMenuCustomItem *)selected).action();
    } else {
        if(self.isInitialVc) {
            // The split view already shows this screen, so use that one
            self.isInitialVc = NO;
            selected.vcArray = contentNavigationController.viewControllers;
        } else {
            self.options[self.lastSelectedIndex].vcArray = contentNavigationController.viewControllers;
            [contentNavigationController setViewControllers:selected.vcArray animated:NO];
            self.lastSelectedIndex = indexPath.row;
        }
        [self addSharedBarButtonsTo:selected.vcArray[0]];
    }
}

// Puts the sidebar and account buttons next to the ones the screen already has
- (void)addSharedBarButtonsTo:(UIViewController *)vc {
    [vc loadViewIfNeeded];
    UINavigationItem *item = vc.navigationItem;

    // The launcher version of this screen is a sidebar page here, so there is nothing to close
    if ([vc isKindOfClass:MultiplayerViewController.class]) {
        item.leftBarButtonItems = nil;
    }
    // The split view adds its sidebar button by itself, next to these
    item.leftItemsSupplementBackButton = YES;

    NSArray *right = item.rightBarButtonItems ?: @[];
    if (right.count == 0 && [vc isKindOfClass:TerracottaViewController.class]) {
        right = @[[[UIBarButtonItem alloc] initWithTitle:@"ZeroTier" style:UIBarButtonItemStylePlain
            target:self action:@selector(openZeroTier)]];
    } else if (right.count == 0 && [vc isKindOfClass:DownloadViewController.class]) {
        UIBarButtonItem *tasksItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"list.bullet"]
            style:UIBarButtonItemStylePlain target:contentNavigationController action:@selector(openDownloadCenter)];
        tasksItem.accessibilityLabel = localize(@"Details", nil);
        right = @[tasksItem];
    }
    if (![right containsObject:self.accountBtnItem]) {
        right = [@[self.accountBtnItem] arrayByAddingObjectsFromArray:right];
    }
    item.rightBarButtonItems = right;
}

- (void)openZeroTier {
    // Both use the same ports
    if ([TerracottaManager shared].status != TerracottaStatusDisconnected) {
        [[TerracottaManager shared] stopSession];
    }
    [contentNavigationController pushViewController:
        [[MultiplayerViewController alloc] initWithMode:MultiplayerVCModeLauncher] animated:YES];
}

- (void)selectAccount:(id)sender {
    AccountListViewController *vc = [[AccountListViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    __weak LauncherMenuViewController *weakSelf = self;
    // The list keeps internal.selected_account up to date by itself
    vc.whenDelete = ^void(NSString* accountId) {
        [weakSelf updateAccountInfo];
    };
    vc.whenItemSelected = ^void() {
        [weakSelf updateAccountInfo];
        [weakSelf dismissViewControllerAnimated:YES completion:^{
            if (sender != weakSelf.accountButton) {
                // Called from the play button, so call back to continue
                [weakSelf continueLaunchWithSender:sender];
            }
        }];
    };
    vc.whenAvatarChanged = ^void() {
        [weakSelf updateAccountInfo];
    };
    nav.modalPresentationStyle = UIModalPresentationPopover;
    nav.preferredContentSize = CGSizeMake(375, 420);

    UIPopoverPresentationController *popoverController = nav.popoverPresentationController;
    if ([sender isKindOfClass:UIBarButtonItem.class]) {
        popoverController.barButtonItem = sender;
    } else {
        popoverController.sourceView = sender;
        popoverController.sourceRect = [sender bounds];
    }
    popoverController.permittedArrowDirections = UIPopoverArrowDirectionAny;
    popoverController.delegate = vc;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)continueLaunchWithSender:(id)sender {
    [contentNavigationController launchMinecraft:sender];
}

- (void)updateAccountInfo {
    NSDictionary *selected = [BaseAuthenticator.current authData];
    CGSize size = CGSizeMake(contentNavigationController.view.frame.size.width, contentNavigationController.view.frame.size.height);
    
    if (selected == nil) {
        if((size.width / 3) > 200) {
            [self.accountButton setAttributedTitle:[[NSAttributedString alloc] initWithString:localize(@"login.option.select", nil)] forState:UIControlStateNormal];
        } else {
            [self.accountButton setAttributedTitle:(NSAttributedString *)@"" forState:UIControlStateNormal];
        }
        [self.accountButton setImage:[UIImage imageNamed:@"DefaultAccount"] forState:UIControlStateNormal];
        [self.accountButton sizeToFit];
        return;
    }

    // Remove the prefix "Demo." if there is
    BOOL isDemo = [selected[@"username"] hasPrefix:@"Demo."];
    NSMutableAttributedString *title = [[NSMutableAttributedString alloc] initWithString:[selected[@"username"] substringFromIndex:(isDemo?5:0)]];

    // Check if we're switching between demo and full mode
    BOOL shouldUpdateProfiles = (getenv("DEMO_LOCK")!=NULL) != isDemo;

    // Reset states
    unsetenv("DEMO_LOCK");
    setenv("POJAV_GAME_DIR", [NSString stringWithFormat:@"%s/Library/Application Support/minecraft", getenv("POJAV_HOME")].UTF8String, 1);

    id subtitle;
    if (isDemo) {
        subtitle = localize(@"login.option.demo", nil);
        setenv("DEMO_LOCK", "1", 1);
        setenv("POJAV_GAME_DIR", [NSString stringWithFormat:@"%s/.demo", getenv("POJAV_HOME")].UTF8String, 1);
    } else if (selected[@"xboxGamertag"] == nil) {
        subtitle = localize(@"login.option.local", nil);
    } else {
        // Display the Xbox gamertag for online accounts
        subtitle = selected[@"xboxGamertag"];
    }

    subtitle = [[NSAttributedString alloc] initWithString:subtitle attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:12]}];
    [title appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n" attributes:nil]];
    [title appendAttributedString:subtitle];
    
    if((size.width / 3) > 200) {
        [self.accountButton setAttributedTitle:title forState:UIControlStateNormal];
    } else {
        [self.accountButton setAttributedTitle:(NSAttributedString *)@"" forState:UIControlStateNormal];
    }
    
    // A picture picked by the user goes first
    UIImage *customAvatar = [[AvatarManager sharedManager] avatarForAccount:selected[@"accountId"]];
    NSURL *url = [NSURL URLWithString:[selected[@"profilePicURL"] stringByReplacingOccurrencesOfString:@"\\/" withString:@"/"]];
    UIImage *placeholder = [UIImage imageNamed:@"DefaultAccount"];
    [self.accountButton cancelImageDownloadTaskForState:UIControlStateNormal];
    if (customAvatar) {
        [self.accountButton setImage:[customAvatar _imageWithSize:CGSizeMake(40, 40)] forState:UIControlStateNormal];
    } else if (url) {
        [self.accountButton setImageForState:UIControlStateNormal withURL:url placeholderImage:placeholder];
    } else {
        [self.accountButton setImage:placeholder forState:UIControlStateNormal];
    }
    [self.accountButton sizeToFit];

    // Update profiles and local version list if needed
    if (shouldUpdateProfiles) {
        [contentNavigationController fetchLocalVersionList];
        [contentNavigationController performSelector:@selector(reloadProfileList)];
        UITableViewController *tableVC = contentNavigationController.viewControllers.lastObject;
        if ([tableVC isKindOfClass:UITableViewController.class]) {
            [tableVC.tableView reloadData];
        }
    }
}

- (void)displayProgress:(NSString *)status {
    // AltKit may call back on a background thread.
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self displayProgress:status];
        });
        return;
    }
    UIBarButtonItem *statusItem = self.toolbarItems.lastObject;
    if (status != nil) {
        statusItem.title = status;
    } else if (self.toolbarItems.count > 1) {
        // Remove the spinner: a stopped one leaves an empty glass circle on iOS 26+.
        self.toolbarItems = @[statusItem];
    }
}

- (void)enableJITWithAltKit {
    [ALTServerManager.sharedManager startDiscovering];
    [ALTServerManager.sharedManager autoconnectWithCompletionHandler:^(ALTServerConnection *connection, NSError *error) {
        if (error) {
            NSLog(@"[AltKit] Could not auto-connect to server. %@", error.localizedRecoverySuggestion);
            [self displayProgress:localize(@"login.jit.fail", nil)];
            [self displayProgress:nil];
        }
        [connection enableUnsignedCodeExecutionWithCompletionHandler:^(BOOL success, NSError *error) {
            if (success) {
                NSLog(@"[AltKit] Successfully enabled JIT compilation!");
                [ALTServerManager.sharedManager stopDiscovering];
                [self displayProgress:localize(@"login.jit.enabled", nil)];
                [self displayProgress:nil];
            } else {
                NSLog(@"[AltKit] Error enabling JIT: %@", error.localizedRecoverySuggestion);
                [self displayProgress:localize(@"login.jit.fail", nil)];
                [self displayProgress:nil];
            }
            [connection disconnect];
        }];
    }];
}

@end
