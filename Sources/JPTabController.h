#import <UIKit/UIKit.h>

// Dark iOS 6 tab bar with 5 tabs: Home, Order, Pickup (big round green button
// in the middle), Message, Profile. Children are switched with containment.
@interface JPTabController : UIViewController
- (instancetype)initWithControllers:(NSArray *)controllers;
@property (nonatomic, assign) NSUInteger selectedIndex;
- (void)reloadTexts;
@end
