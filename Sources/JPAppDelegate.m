#import "JPAppDelegate.h"
#import "JPAPI.h"
#import "JPLoginController.h"
#import "JPTabController.h"
#import "JPOrderController.h"
#import "JPScreens.h"

// Root: a navigation controller (bar hidden, every screen draws its own iOS 6
// bar) holding either the login screen or the 5-tab app.
@implementation JPAppDelegate {
	UINavigationController *_nav;
}

- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
	[app setStatusBarStyle:UIStatusBarStyleBlackOpaque animated:NO];
	self.window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
	self.window.backgroundColor = [UIColor blackColor];
	_nav = [[UINavigationController alloc] init];
	_nav.navigationBarHidden = YES;
	self.window.rootViewController = _nav;
	[self.window makeKeyAndVisible];
	[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(showLogin) name:JPAuthExpiredNotification object:nil];
	if ([JPAPI shared].loggedIn) [self showApp];
	else [self showLogin];
	return YES;
}

- (void)showLogin {
	JPLoginController *login = [[JPLoginController alloc] init];
	__weak JPAppDelegate *weakSelf = self;
	login.onLogin = ^{ [weakSelf showApp]; };
	[_nav setViewControllers:[NSArray arrayWithObject:login] animated:NO];
}

- (void)showApp {
	NSArray *tabs = [NSArray arrayWithObjects:[[JPHomeController alloc] init], [[JPOrderController alloc] init],
		[[JPPickupController alloc] init], [[JPMessageController alloc] init], [[JPProfileController alloc] init], nil];
	JPTabController *tc = [[JPTabController alloc] initWithControllers:tabs];
	tc.selectedIndex = 1; // Order: the main feature
	[_nav setViewControllers:[NSArray arrayWithObject:tc] animated:NO];
}

@end
