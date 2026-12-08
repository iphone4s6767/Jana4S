#import <UIKit/UIKit.h>
#import "JPStyle.h"
#import <QuartzCore/QuartzCore.h>

// Base screen: linen background, iOS 6 nav bar on top, `body` below it.
@interface JPScreen : UIViewController
@property (nonatomic, readonly) JPNavBar *navBar;
@property (nonatomic, readonly) UIView *body;
@property (nonatomic, assign) BOOL hidesNavBar;      // set before the view loads
- (UIColor *)backgroundColor;                        // linen by default
- (void)reloadTexts;                                 // language / night mode changed
@end

void JPPush(UIViewController *vc);
void JPAlert(NSString *title, NSString *message);
// Shows nothing itself: attaches a button handler to an alert you then -show.
void JPAlertBlock(UIAlertView *alert, void (^handler)(NSInteger index));

// One row of a grouped card menu.
@interface JPRow : NSObject
@property (nonatomic, copy) NSString *icon;          // JPStyle icon name
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *value;         // grey, right
@property (nonatomic, copy) NSString *badge;         // green pill, right
@property (nonatomic, assign) BOOL destructive;
@property (nonatomic, assign) BOOL chevron;
@property (nonatomic, strong) UIView *accessory;     // e.g. a switch
@property (nonatomic, copy) void (^action)(void);
+ (instancetype)icon:(NSString *)icon title:(NSString *)title action:(void (^)(void))action;
@end

// Vertical stack of raised cards; each section = NSArray of JPRow (or a UIView).
@interface JPMenuView : UIScrollView
@property (nonatomic, copy) NSArray *sections;
@property (nonatomic, strong) UIView *headerView;    // above the first card
@property (nonatomic, strong) UIView *footerView;    // below the last card
@end

// Bottom sheet list (language / country picker) as on the login mock-ups.
void JPShowPicker(UIView *host, NSString *title, NSArray *titles, NSArray *icons, NSInteger selected, void (^picked)(NSInteger index));
