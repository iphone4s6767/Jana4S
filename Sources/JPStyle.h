#import <UIKit/UIKit.h>

// iOS 6 skeuomorphic look drawn with Core Graphics (no image assets needed):
// linen backgrounds, glossy gradient buttons, raised cards, pills, nav bars.
// Identical on iOS 6-10.

#define JPHex(h) [UIColor colorWithRed:((((h) >> 16) & 0xFF) / 255.0) green:((((h) >> 8) & 0xFF) / 255.0) blue:(((h) & 0xFF) / 255.0) alpha:1.0]

extern NSString *const JPStyleDidChangeNotification;   // night mode toggled

BOOL JPIsIOS7(void);
CGFloat JPTopInset(void);            // 20 on iOS 7+ (status bar over content), 0 on iOS 6

UIColor *JPGreen(void);              // brand green from the icon
UIColor *JPTextColor(void);
UIColor *JPSubTextColor(void);
UIColor *JPLinenLight(void);         // login screen
UIColor *JPLinenBlue(void);          // inner screens
UIColor *JPLinenDark(void);          // dark (night mode / tutorials)

UIFont *JPFont(CGFloat size);
UIFont *JPBold(CGFloat size);

BOOL JPNightMode(void);
void JPSetNightMode(BOOL on);

typedef NS_ENUM(NSInteger, JPGloss) {
	JPGlossGreen,
	JPGlossBlue,
	JPGlossRed,
	JPGlossSilver,
	JPGlossOrange,
	JPGlossDark,
	JPGlossPurple,
};

@interface JPStyle : NSObject
// Stretchable glossy capsule/rounded button background.
+ (UIImage *)glossImage:(JPGloss)gloss height:(CGFloat)height radius:(CGFloat)radius pressed:(BOOL)pressed;
// Raised white card (gradient, border, shadow) — stretchable.
+ (UIImage *)cardImage;
// Pill badge with text, sized to fit.
+ (UIImage *)pill:(NSString *)text gloss:(JPGloss)gloss font:(UIFont *)font;
// Small colourful vector icons used in menus / status rows.
+ (UIImage *)icon:(NSString *)name size:(CGFloat)size;
@end

// Glossy button with white shadowed title.
UIButton *JPButton(NSString *title, JPGloss gloss, CGFloat height, id target, SEL action);

// iOS 6 style navigation bar (gradient, white embossed title, optional back chevron).
@interface JPNavBar : UIView
- (instancetype)initWithTitle:(NSString *)title;
@property (nonatomic, readonly) UILabel *titleLabel;
@property (nonatomic, strong) UIView *leftView;
@property (nonatomic, strong) UIView *rightView;
+ (CGFloat)height;                    // 44 + status bar inset
@end

UIButton *JPBackButton(NSString *title, id target, SEL action);

// Raised card container used for grouped menus (rows separated by hairlines).
@interface JPCardView : UIView
@end

// Centered transient message (also used for the developer social card).
void JPToast(UIView *host, NSString *title, NSString *text, void (^tapped)(void));
