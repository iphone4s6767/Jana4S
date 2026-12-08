#import "JPUI.h"

// Home: branch, balance, Warehouse card (your ID / phone / China address, Copy all),
// shops shelf, invite banner (owner's mock-up).
@interface JPHomeController : JPScreen
@end

// Profile: ID + masked phone, wallet / bonuses, personal data, menu, developer's links.
@interface JPProfileController : JPScreen
@end

@interface JPSettingsController : JPScreen
@end

@interface JPContactsController : JPScreen
@end

// Message tab: 24/7 support (AI chat) + categories.
@interface JPMessageController : JPScreen
@end

@interface JPMessageListController : JPScreen
- (instancetype)initWithTitle:(NSString *)title type:(NSString *)type;
@end

// Pickup tab / "My address": MapKit pins + bottom card (address, hours, call, route, Select).
@interface JPPickupController : JPScreen
- (instancetype)initWithMyBranch;          // centres on the user's branch
@end

@interface JPInviteController : JPScreen
@end

@interface JPLessonsController : JPScreen
@end

// Titles from the server; a tap plays the video / opens the link / shows the text.
@interface JPItemListController : JPScreen
- (instancetype)initWithTitle:(NSString *)title items:(NSArray *)items empty:(NSString *)empty;
@end

@interface JPFAQController : JPScreen
@end

@interface JPProhibitedController : JPScreen
@end

@interface JPPasswordController : JPScreen
@end

@interface JPApiLogController : JPScreen
@end

// 4S AI Chat (Google Gemini with the user's own free key), history kept on the phone.
@interface JPChatController : JPScreen <UITextFieldDelegate, UITableViewDataSource, UITableViewDelegate>
@end

UIView *JPDeveloperSocialView(UIViewController *host, CGFloat width);
