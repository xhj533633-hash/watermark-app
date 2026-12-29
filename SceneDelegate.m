#import "SceneDelegate.h"
#import "RootViewController.h"

@implementation SceneDelegate

- (void)scene:(UIScene *)scene
    willConnectToSession:(UISceneSession *)session
                 options:(UISceneConnectionOptions *)connectionOptions {
    if (![scene isKindOfClass:[UIWindowScene class]]) return;
    UIWindow *window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    // 白色界面（用户偏好），不随系统深色模式变
    window.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
    window.tintColor = [UIColor labelColor];
    RootViewController *root = [[RootViewController alloc] init];
    UINavigationController *nav = [[UINavigationController alloc]
        initWithRootViewController:root];
    window.rootViewController = nav;
    window.backgroundColor = [UIColor whiteColor];
    self.window = window;
    [window makeKeyAndVisible];
}

@end
