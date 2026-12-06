#import "JPUI.h"

// Home: branch, balance, Warehouse card (your ID / phone / China address, Copy all),
// shops row, invite banner, tutorials.
@interface JPHomeController : JPScreen
@end

// Profile: ID + masked phone, wallet / bonuses, menu, developer's social links.
@interface JPProfileController : JPScreen
@end

@interface JPSettingsController : JPScreen
@property (nonatomic, copy) void (^onLogout)(void);
@end

@interface JPContactsController : JPScreen
@end

// Message tab: support + categories; each opens a server list.
@interface JPMessageController : JPScreen
@end

// Pickup tab: MapKit with branch pins and a bottom card (address, hours, call, route).
@interface JPPickupController : JPScreen
@end

// Generic server list (news, FAQ, tariffs...): titles from `rows`, else the raw reply.
@interface JPServerListController : JPScreen
- (instancetype)initWithTitle:(NSString *)title path:(NSString *)path body:(NSDictionary *)body;
@end

// The developer's social links (TikTok / YouTube / Telegram) with the "Developer" card.
UIView *JPDeveloperSocialView(UIViewController *host, CGFloat width);
