#import <UIKit/UIKit.h>

NSMutableArray<NSDictionary *> *localVersionList, *remoteVersionList;

@interface LauncherNavigationController : UINavigationController

- (void)enterModInstallerWithPath:(NSString *)path hitEnterAfterWindowShown:(BOOL)hitEnter;

- (void)fetchLocalVersionList;
- (void)fetchRemoteVersionListForce:(BOOL)force;
- (void)reloadProfileList;
- (void)openDownloadCenter;
- (void)launchMinecraft:(id)sender;
- (void)setInteractionEnabled:(BOOL)enable forDownloading:(BOOL)downloading;

@end
