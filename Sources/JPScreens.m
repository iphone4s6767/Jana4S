#import "JPScreens.h"
#import <MapKit/MapKit.h>
#import <objc/runtime.h>
#import <CoreImage/CoreImage.h>

@interface JPPickupController () <MKMapViewDelegate>
@end
#import "JPAPI.h"
#import "JPStrings.h"
#import "JPOrderController.h"

#pragma mark - Account data (shared by Home and Profile)

// get_client_info's exact shape isn't documented: values are found by key
// names and patterns (JP ID, Chinese address, Chinese phone next to it).
@interface JPAccount : NSObject
+ (instancetype)shared;
@property (nonatomic, strong) id info;      // get_client_info data
@property (nonatomic, strong) id home;      // v1/home data
- (void)load:(void (^)(void))done;
- (NSString *)clientID;
- (NSString *)phone;
- (NSString *)warehouseAddress;
- (NSString *)warehousePhone;
- (NSString *)branchName;
- (NSString *)wallet;
- (NSString *)bonuses;
- (NSString *)stationCode;
- (NSString *)stringFor:(NSArray *)keys;
@end

static BOOL JPHasCJK(NSString *s) {
	for (NSUInteger i = 0; i < s.length; i++) {
		unichar c = [s characterAtIndex:i];
		if (c >= 0x4E00 && c <= 0x9FFF) return YES;
	}
	return NO;
}

// Walks the JSON: returns the first string for which test() is true, and the dict holding it.
static NSString *JPWalk(id json, BOOL (^test)(NSString *key, NSString *value), NSDictionary **owner) {
	if ([json isKindOfClass:[NSDictionary class]]) {
		for (NSString *k in json) {
			id v = [json objectForKey:k];
			NSString *s = [v isKindOfClass:[NSString class]] ? v : ([v isKindOfClass:[NSNumber class]] ? [v stringValue] : nil);
			if (s && test(k, s)) {
				if (owner) *owner = json;
				return s;
			}
		}
		for (NSString *k in json) {
			NSString *f = JPWalk([json objectForKey:k], test, owner);
			if (f) return f;
		}
	} else if ([json isKindOfClass:[NSArray class]]) {
		for (id v in json) {
			NSString *f = JPWalk(v, test, owner);
			if (f) return f;
		}
	}
	return nil;
}

@implementation JPAccount

+ (instancetype)shared {
	static JPAccount *a;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ a = [[JPAccount alloc] init]; });
	return a;
}

- (void)load:(void (^)(void))done {
	__block int pending = 2;
	void (^finish)(void) = ^{ if (--pending == 0 && done) done(); };
	[[JPAPI shared] post:@"service/client/auth/get_client_info" body:[NSDictionary dictionary] completion:^(JPResponse *r) {
		if (r.ok) self.info = r.data ?: r.json;
		finish();
	}];
	[[JPAPI shared] post:@"service/client/v1/home" body:[NSDictionary dictionary] completion:^(JPResponse *r) {
		if (r.ok) self.home = r.data ?: r.json;
		finish();
	}];
}

- (NSArray *)sources {
	NSMutableArray *a = [NSMutableArray array];
	if (_info) [a addObject:_info];
	if (_home) [a addObject:_home];
	return a;
}

- (NSString *)clientID {
	NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"^JP\\d{3,}$" options:0 error:NULL];
	return JPWalk([self sources], ^BOOL(NSString *k, NSString *v) {
		return [re numberOfMatchesInString:v options:0 range:NSMakeRange(0, v.length)] > 0;
	}, NULL);
}

- (NSString *)phone {
	NSString *p = JPWalk(_info, ^BOOL(NSString *k, NSString *v) {
		NSString *lk = [k lowercaseString];
		return ([lk isEqualToString:@"phone"] || [lk isEqualToString:@"mobile"] || [lk isEqualToString:@"phonenumber"]) && v.length >= 7;
	}, NULL);
	if (p.length > 7) {
		// "+7701***1234" style, as in the official app.
		return [NSString stringWithFormat:@"%@***%@", [p substringToIndex:MIN(5, p.length - 4)], [p substringFromIndex:p.length - 4]];
	}
	return p;
}

- (NSString *)warehouseAddress {
	return JPWalk([self sources], ^BOOL(NSString *k, NSString *v) { return JPHasCJK(v) && v.length > 8; }, NULL);
}

- (NSString *)warehousePhone {
	NSDictionary *owner = nil;
	JPWalk([self sources], ^BOOL(NSString *k, NSString *v) { return JPHasCJK(v) && v.length > 8; }, &owner);
	NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"^1\\d{10}$" options:0 error:NULL];
	return JPWalk(owner ?: (id)[self sources], ^BOOL(NSString *k, NSString *v) {
		return [re numberOfMatchesInString:v options:0 range:NSMakeRange(0, v.length)] > 0;
	}, NULL);
}

- (NSString *)branchName {
	id v = JPFind([self sources], [NSArray arrayWithObjects:@"branchName", @"stationName", @"branch_name", @"station_name", nil]);
	return [v isKindOfClass:[NSString class]] ? v : nil;
}

static NSString *JPAmount(id v) {
	if ([v isKindOfClass:[NSNumber class]] || [v isKindOfClass:[NSString class]]) return [NSString stringWithFormat:@"%.1f", [v doubleValue]];
	return @"0,0";
}

- (NSString *)wallet {
	return JPAmount(JPFind([self sources], [NSArray arrayWithObjects:@"balance", @"walletBalance", @"wallet", @"amount", nil]));
}

- (NSString *)stringFor:(NSArray *)keys {
	id v = JPFind([self sources], keys);
	if ([v isKindOfClass:[NSNumber class]]) return [v stringValue];
	return [v isKindOfClass:[NSString class]] && [v length] ? v : nil;
}

- (NSString *)stationCode {
	NSString *mine = [[NSUserDefaults standardUserDefaults] stringForKey:@"jp.branch"];
	return mine ?: [self stringFor:[NSArray arrayWithObjects:@"stationCode", @"branchCode", @"station_code", nil]];
}

- (NSString *)bonuses {
	return JPAmount(JPFind([self sources], [NSArray arrayWithObjects:@"bonus", @"bonusBalance", @"bonuses", @"points", nil]));
}

@end

static void JPOpenURL(NSString *url) {
	[[UIApplication sharedApplication] openURL:[NSURL URLWithString:url]];
}

static UILabel *JPLabel(CGRect f, UIFont *font, UIColor *color) {
	UILabel *l = [[UILabel alloc] initWithFrame:f];
	l.font = font;
	l.textColor = color;
	l.backgroundColor = [UIColor clearColor];
	return l;
}

#pragma mark - Shared pieces

// Custom content in the middle of a nav bar (title label hidden).
static void JPNavCenter(JPNavBar *bar, UIView *v) {
	bar.titleLabel.hidden = YES;
	CGFloat W = bar.bounds.size.width;
	v.frame = CGRectMake(floor((W - v.bounds.size.width) / 2), JPTopInset() + floor((44 - v.bounds.size.height) / 2), v.bounds.size.width, v.bounds.size.height);
	v.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
	[bar addSubview:v];
}

static UIImageView *JPImage(NSString *name, CGRect f) {
	UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage imageNamed:name]];
	iv.frame = f;
	iv.contentMode = UIViewContentModeScaleAspectFit;
	return iv;
}

// Green glossy circle with a white chevron (banner arrows).
static UIImage *JPArrowBall(CGFloat d) {
	UIGraphicsBeginImageContextWithOptions(CGSizeMake(d, d), NO, 0);
	[[JPStyle glossImage:JPGlossGreen height:d radius:d / 2 pressed:NO] drawInRect:CGRectMake(0, 0, d, d)];
	UIBezierPath *p = [UIBezierPath bezierPath];
	[p moveToPoint:CGPointMake(d * 0.42, d * 0.28)];
	[p addLineToPoint:CGPointMake(d * 0.62, d * 0.5)];
	[p addLineToPoint:CGPointMake(d * 0.42, d * 0.72)];
	p.lineWidth = d * 0.11;
	p.lineCapStyle = kCGLineCapRound;
	p.lineJoinStyle = kCGLineJoinRound;
	[[UIColor whiteColor] setStroke];
	[p stroke];
	UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
	UIGraphicsEndImageContext();
	return img;
}

static void JPShowLanguagePicker(UIView *host) {
	NSArray *codes = [JPLanguage codes];
	NSMutableArray *names = [NSMutableArray array], *flags = [NSMutableArray array];
	for (NSString *c in codes) {
		[names addObject:[JPLanguage nameFor:c]];
		[flags addObject:[JPLanguage flagFor:c]];
	}
	JPShowPicker(host, JPT(@"chooseLang"), names, flags, (NSInteger)[codes indexOfObject:[JPLanguage current]], ^(NSInteger i) {
		[JPLanguage setCurrent:[codes objectAtIndex:(NSUInteger)i]];
	});
}

#pragma mark - Home (owner's mock-up: branch, warehouse card, shops, invite)

@implementation JPHomeController {
	UIScrollView *_scroll;
	UIButton *_branchButton;
	UILabel *_branchCaption, *_balance;
}

- (void)loadView {
	[super loadView];
	_scroll = [[UIScrollView alloc] initWithFrame:self.body.bounds];
	_scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	_scroll.alwaysBounceVertical = YES;
	[self.body addSubview:_scroll];
	UIImageView *logo = JPImage(@"logo", CGRectMake(0, 0, 36, 36));
	logo.layer.cornerRadius = 8;
	logo.clipsToBounds = YES;
	self.navBar.leftView = logo;
	UIView *center = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 170, 42)];
	_branchCaption = JPLabel(CGRectMake(0, 0, 170, 14), JPFont(12), [UIColor colorWithWhite:1 alpha:0.85]);
	_branchCaption.textAlignment = NSTextAlignmentCenter;
	[center addSubview:_branchCaption];
	_branchButton = JPButton(@"", JPGlossDark, 26, self, @selector(openBranch));
	_branchButton.frame = CGRectMake(0, 15, 170, 26);
	_branchButton.titleLabel.font = JPBold(14);
	[center addSubview:_branchButton];
	JPNavCenter(self.navBar, center);
	UIImageView *pill = [[UIImageView alloc] initWithImage:[JPStyle glossImage:JPGlossGreen height:30 radius:15 pressed:NO]];
	pill.frame = CGRectMake(0, 0, 64, 30);
	_balance = JPLabel(pill.bounds, JPBold(15), [UIColor whiteColor]);
	_balance.textAlignment = NSTextAlignmentCenter;
	_balance.shadowColor = [UIColor colorWithWhite:0 alpha:0.4];
	_balance.shadowOffset = CGSizeMake(0, -1);
	[pill addSubview:_balance];
	self.navBar.rightView = pill;
	[self rebuild];
}

- (void)viewDidLoad {
	[super viewDidLoad];
	__weak JPHomeController *weakSelf = self;
	[[JPAccount shared] load:^{ [weakSelf rebuild]; }];
}

- (void)reloadTexts {
	[self rebuild];
}

- (void)openBranch {
	JPPush([[JPPickupController alloc] initWithMyBranch]);
}

- (void)rebuild {
	for (UIView *v in [_scroll.subviews copy]) [v removeFromSuperview];
	JPAccount *acc = [JPAccount shared];
	_branchCaption.text = JPT(@"branch");
	[_branchButton setTitle:[NSString stringWithFormat:@"%@  ›", [acc branchName] ?: ([acc stationCode] ?: JPT(@"branch"))] forState:UIControlStateNormal];
	_balance.text = [NSString stringWithFormat:@"%@ $", [acc wallet]];
	CGFloat W = _scroll.bounds.size.width, y = 12;
	BOOL night = JPNightMode();

	[_scroll addSubview:JPImage(@"hm_box", CGRectMake(W - 112, 2, 104, 100))];
	UILabel *t = JPLabel(CGRectMake(14, y, W - 120, 30), JPBold(24), JPTextColor());
	t.text = JPT(@"homeTitle");
	t.adjustsFontSizeToFitWidth = YES;
	t.shadowColor = [UIColor colorWithWhite:1 alpha:night ? 0 : 0.7];
	t.shadowOffset = CGSizeMake(0, 1);
	[_scroll addSubview:t];
	UILabel *s = JPLabel(CGRectMake(14, y + 30, W - 120, 22), JPFont(17), JPTextColor());
	s.text = JPT(@"homeSub");
	s.adjustsFontSizeToFitWidth = YES;
	[_scroll addSubview:s];
	y += 64;
	UIButton *start = JPButton([@"     " stringByAppendingString:JPT(@"howToStart")], JPGlossGreen, 50, self, @selector(lessons));
	start.frame = CGRectMake(14, y + 10, W - 130, 50);
	start.titleLabel.font = JPBold(17);
	start.titleLabel.adjustsFontSizeToFitWidth = YES;
	UIImageView *play = [[UIImageView alloc] initWithImage:[JPStyle glossImage:JPGlossDark height:32 radius:16 pressed:NO]];
	play.frame = CGRectMake(10, 9, 32, 32);
	UILabel *tri = JPLabel(play.bounds, JPBold(15), [UIColor whiteColor]);
	tri.text = @"▶";
	tri.textAlignment = NSTextAlignmentCenter;
	[play addSubview:tri];
	[start addSubview:play];
	[_scroll addSubview:start];
	UIImageView *rec = [[UIImageView alloc] initWithImage:[JPStyle pill:[JPT(@"recommended") stringByAppendingString:@" 🔥"] gloss:JPGlossGreen font:JPBold(12)]];
	rec.frame = CGRectMake(CGRectGetMaxX(start.frame) - rec.image.size.width - 6, y - 2, rec.image.size.width, rec.image.size.height);
	[_scroll addSubview:rec];
	y += 76;

	// Warehouse card.
	NSString *cid = [acc clientID] ?: @"—", *wphone = [acc warehousePhone] ?: @"—", *addr = [acc warehouseAddress] ?: @"—";
	UIFont *af = JPFont(15);
	CGFloat addrH = MAX(22, [addr sizeWithFont:af constrainedToSize:CGSizeMake(W - 160, 200)].height);
	JPCardView *card = [[JPCardView alloc] initWithFrame:CGRectMake(10, y, W - 20, 134 + addrH)];
	UILabel *wh = JPLabel(CGRectMake(14, 14, 150, 26), JPBold(21), JPTextColor());
	wh.text = JPT(@"warehouse");
	[card addSubview:wh];
	UIButton *copyAll = JPButton(JPT(@"copyAll"), JPGlossBlue, 36, self, @selector(copyAll));
	copyAll.titleLabel.font = JPBold(15);
	copyAll.frame = CGRectMake(card.bounds.size.width - 146, 10, 134, 36);
	[card addSubview:copyAll];
	NSArray *labels = [NSArray arrayWithObjects:JPT(@"yourID"), JPT(@"phone"), JPT(@"address"), nil];
	NSArray *values = [NSArray arrayWithObjects:cid, wphone, addr, nil];
	CGFloat ry = 58;
	for (NSUInteger i = 0; i < 3; i++) {
		UILabel *k = JPLabel(CGRectMake(14, ry, 90, 22), JPFont(16), JPSubTextColor());
		k.text = [labels objectAtIndex:i];
		[card addSubview:k];
		CGFloat h = i == 2 ? addrH : 22;
		UILabel *v = JPLabel(CGRectMake(100, ry, card.bounds.size.width - 100 - 44, h), i == 2 ? af : JPFont(17), JPTextColor());
		v.text = [values objectAtIndex:i];
		v.textAlignment = NSTextAlignmentRight;
		v.numberOfLines = 0;
		[card addSubview:v];
		UIButton *cp = [UIButton buttonWithType:UIButtonTypeCustom];
		cp.frame = CGRectMake(card.bounds.size.width - 40, ry - 4, 30, 30);
		[cp setImage:[UIImage imageNamed:@"mp_copy"] forState:UIControlStateNormal];
		cp.tag = (NSInteger)i;
		[cp addTarget:self action:@selector(copyOne:) forControlEvents:UIControlEventTouchUpInside];
		[card addSubview:cp];
		ry += h + 12;
	}
	[_scroll addSubview:card];
	y += card.bounds.size.height + 14;

	// Shops on a glass shelf.
	NSArray *shops = [NSArray arrayWithObjects:
		[NSArray arrayWithObjects:@"hm_pdd", @"https://mobile.yangkeduo.com", nil],
		[NSArray arrayWithObjects:@"hm_temu", @"https://www.temu.com", nil],
		[NSArray arrayWithObjects:@"hm_shein", @"https://www.shein.com", nil],
		[NSArray arrayWithObjects:@"hm_jd", @"https://www.jd.com", nil], nil];
	UIImageView *shelf = [[UIImageView alloc] initWithImage:[JPStyle glossImage:JPGlossSilver height:24 radius:6 pressed:NO]];
	shelf.frame = CGRectMake(6, y + 70, W - 12, 24);
	shelf.alpha = 0.9;
	[_scroll addSubview:shelf];
	CGFloat slot = floor((W - 12) / shops.count);
	for (NSUInteger i = 0; i < shops.count; i++) {
		UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
		b.frame = CGRectMake(6 + i * slot + (slot - 74) / 2, y, 74, 74);
		[b setImage:[UIImage imageNamed:[[shops objectAtIndex:i] objectAtIndex:0]] forState:UIControlStateNormal];
		b.tag = (NSInteger)i;
		[b addTarget:self action:@selector(openShop:) forControlEvents:UIControlEventTouchUpInside];
		[_scroll addSubview:b];
	}
	objc_setAssociatedObject(self, "shops", shops, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	y += 108;

	// Invite banner.
	UIButton *invite = [UIButton buttonWithType:UIButtonTypeCustom];
	invite.frame = CGRectMake(10, y, W - 20, 74);
	[invite setBackgroundImage:[JPStyle glossImage:JPGlossOrange height:74 radius:12 pressed:NO] forState:UIControlStateNormal];
	[invite addTarget:self action:@selector(invite) forControlEvents:UIControlEventTouchUpInside];
	UILabel *il = JPLabel(CGRectMake(16, 6, invite.bounds.size.width - 90, 62), JPBold(20), [UIColor whiteColor]);
	il.numberOfLines = 2;
	il.adjustsFontSizeToFitWidth = YES;
	il.shadowColor = [UIColor colorWithRed:0.55 green:0.22 blue:0 alpha:0.7];
	il.shadowOffset = CGSizeMake(0, 1);
	il.text = JPT(@"invite");
	[invite addSubview:il];
	UIImageView *arrow = [[UIImageView alloc] initWithImage:JPArrowBall(42)];
	arrow.frame = CGRectMake(invite.bounds.size.width - 58, 16, 42, 42);
	[invite addSubview:arrow];
	[_scroll addSubview:invite];
	y += 88;
	_scroll.contentSize = CGSizeMake(W, y + 30);
}

- (void)copyAll {
	JPAccount *a = [JPAccount shared];
	[UIPasteboard generalPasteboard].string = [NSString stringWithFormat:@"%@\n%@\n%@", [a clientID] ?: @"", [a warehousePhone] ?: @"", [a warehouseAddress] ?: @""];
	JPToast(self.view, JPT(@"copied"), [a clientID] ?: @"", nil);
}

- (void)copyOne:(UIButton *)b {
	JPAccount *a = [JPAccount shared];
	NSString *v = b.tag == 0 ? [a clientID] : b.tag == 1 ? [a warehousePhone] : [a warehouseAddress];
	if (!v) return;
	[UIPasteboard generalPasteboard].string = v;
	JPToast(self.view, JPT(@"copied"), v, nil);
}

- (void)openShop:(UIButton *)b {
	NSArray *shops = objc_getAssociatedObject(self, "shops");
	if ((NSUInteger)b.tag < shops.count) JPOpenURL([[shops objectAtIndex:(NSUInteger)b.tag] objectAtIndex:1]);
}

- (void)invite {
	JPPush([[JPInviteController alloc] init]);
}

- (void)lessons {
	JPPush([[JPLessonsController alloc] init]);
}

@end

#pragma mark - Developer socials

@interface JPSocialTarget : NSObject
@property (nonatomic, weak) UIViewController *host;
- (void)tap:(UIButton *)b;
@end

static NSArray *JPDevSocials(void) {
	return [NSArray arrayWithObjects:
		[NSArray arrayWithObjects:@"TikTok", @"@iphone.4s67", @"https://www.tiktok.com/@iphone.4s67", @"so_tiktok", nil],
		[NSArray arrayWithObjects:@"YouTube", @"@iPhone4S.67", @"https://www.youtube.com/@iPhone4S.67", @"so_youtube", nil],
		[NSArray arrayWithObjects:@"Telegram", @"@iphone4s_67", @"https://t.me/iphone4s_67", @"so_telegram", nil], nil];
}

@implementation JPSocialTarget
- (void)tap:(UIButton *)b {
	NSArray *s = [JPDevSocials() objectAtIndex:(NSUInteger)b.tag];
	NSString *url = [s objectAtIndex:2];
	JPToast(self.host.view, JPT(@"developer"), [NSString stringWithFormat:@"%@ %@", [s objectAtIndex:0], [s objectAtIndex:1]], ^{ JPOpenURL(url); });
}
@end

UIView *JPDeveloperSocialView(UIViewController *host, CGFloat width) {
	UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 124)];
	UILabel *t = JPLabel(CGRectMake(16, 0, width - 32, 22), JPBold(14), JPSubTextColor());
	t.text = [JPT(@"devSocial") uppercaseString];
	t.shadowColor = [UIColor colorWithWhite:1 alpha:JPNightMode() ? 0 : 0.6];
	t.shadowOffset = CGSizeMake(0, 1);
	[v addSubview:t];
	JPCardView *card = [[JPCardView alloc] initWithFrame:CGRectMake(10, 26, width - 20, 92)];
	JPSocialTarget *target = [[JPSocialTarget alloc] init];
	target.host = host;
	objc_setAssociatedObject(v, "target", target, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	NSArray *s = JPDevSocials();
	CGFloat slot = (width - 20) / s.count;
	for (NSUInteger i = 0; i < s.count; i++) {
		UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
		b.frame = CGRectMake(i * slot + (slot - 66) / 2, 13, 66, 66);
		[b setImage:[UIImage imageNamed:[[s objectAtIndex:i] objectAtIndex:3]] forState:UIControlStateNormal];
		b.tag = (NSInteger)i;
		[b addTarget:target action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
		[card addSubview:b];
	}
	[v addSubview:card];
	return v;
}

#pragma mark - Profile

@implementation JPProfileController {
	JPMenuView *_menu;
	UIButton *_lang;
	UILabel *_idLabel, *_phoneLabel;
}

- (void)loadView {
	[super loadView];
	_menu = [[JPMenuView alloc] initWithFrame:self.body.bounds];
	_menu.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	_menu.contentInset = UIEdgeInsetsMake(0, 0, 30, 0);
	[self.body addSubview:_menu];
	self.navBar.titleLabel.hidden = YES;
	_idLabel = JPLabel(CGRectMake(12, JPTopInset() + 2, 170, 24), JPBold(21), [UIColor whiteColor]);
	_idLabel.shadowColor = [UIColor colorWithWhite:0 alpha:0.45];
	_idLabel.shadowOffset = CGSizeMake(0, -1);
	_idLabel.adjustsFontSizeToFitWidth = YES;
	[self.navBar addSubview:_idLabel];
	_phoneLabel = JPLabel(CGRectMake(12, JPTopInset() + 25, 170, 17), JPFont(14), [UIColor colorWithWhite:1 alpha:0.85]);
	[self.navBar addSubview:_phoneLabel];
	UIView *right = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 100, 32)];
	_lang = JPButton(@"EN", JPGlossBlue, 32, self, @selector(pickLanguage));
	_lang.titleLabel.font = JPBold(15);
	_lang.frame = CGRectMake(0, 0, 46, 32);
	[right addSubview:_lang];
	UIButton *gear = JPButton(@"⚙", JPGlossBlue, 32, self, @selector(openSettings));
	gear.titleLabel.font = [UIFont systemFontOfSize:20];
	gear.frame = CGRectMake(52, 0, 46, 32);
	[right addSubview:gear];
	self.navBar.rightView = right;
	[self reloadTexts];
}

- (void)viewDidLoad {
	[super viewDidLoad];
	__weak JPProfileController *weakSelf = self;
	[[JPAccount shared] load:^{ [weakSelf reloadTexts]; }];
}

- (void)pickLanguage {
	JPShowLanguagePicker(self.view.window);
}

- (void)openSettings {
	JPPush([[JPSettingsController alloc] init]);
}

- (UIView *)tile:(NSString *)title icon:(NSString *)icon value:(NSString *)value sub:(NSString *)sub gloss:(JPGloss)gloss frame:(CGRect)f {
	UIImageView *bg = [[UIImageView alloc] initWithImage:[JPStyle glossImage:gloss height:f.size.height radius:12 pressed:NO]];
	bg.frame = f;
	[bg addSubview:JPImage(icon, CGRectMake(10, 8, 26, 26))];
	UILabel *a = JPLabel(CGRectMake(40, 8, f.size.width - 46, 26), JPBold(16), [UIColor whiteColor]);
	a.text = title;
	a.adjustsFontSizeToFitWidth = YES;
	[bg addSubview:a];
	UILabel *b = JPLabel(CGRectMake(12, 36, f.size.width - 20, 32), JPBold(27), [UIColor whiteColor]);
	b.text = value;
	b.adjustsFontSizeToFitWidth = YES;
	b.shadowColor = [UIColor colorWithWhite:0 alpha:0.3];
	b.shadowOffset = CGSizeMake(0, -1);
	[bg addSubview:b];
	UILabel *c = JPLabel(CGRectMake(12, 68, f.size.width - 20, 18), JPFont(14), [UIColor colorWithWhite:1 alpha:0.85]);
	c.text = sub;
	[bg addSubview:c];
	return bg;
}

- (void)reloadTexts {
	JPAccount *acc = [JPAccount shared];
	_idLabel.text = [NSString stringWithFormat:@"%@ ▾", [acc clientID] ?: JPT(@"tab.profile")];
	_phoneLabel.text = [acc phone];
	[_lang setTitle:[[JPLanguage current] uppercaseString] forState:UIControlStateNormal];
	CGFloat W = self.body.bounds.size.width;
	CGFloat tw = floor((W - 30) / 2);
	UIView *head = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, 190)];
	[head addSubview:[self tile:JPT(@"wallet") icon:@"ms_wallet" value:[NSString stringWithFormat:@"$%@", [acc wallet]] sub:@"0,0 ₸" gloss:JPGlossBlue frame:CGRectMake(10, 0, tw, 94)]];
	[head addSubview:[self tile:[NSString stringWithFormat:@"%@  1$ = 1Б", JPT(@"bonuses")] icon:@"pr_gift" value:[NSString stringWithFormat:@"%@ Б", [acc bonuses]] sub:@"0,0 ₸" gloss:JPGlossPurple frame:CGRectMake(20 + tw, 0, tw, 94)]];
	UIImageView *pd = [[UIImageView alloc] initWithImage:[JPStyle glossImage:JPGlossGreen height:80 radius:12 pressed:NO]];
	pd.frame = CGRectMake(10, 106, W - 20, 80);
	[pd addSubview:JPImage(@"pr_card", CGRectMake(12, 16, 50, 46))];
	UILabel *pt = JPLabel(CGRectMake(72, 14, W - 160, 26), JPBold(20), [UIColor whiteColor]);
	pt.text = JPT(@"personal");
	pt.shadowColor = [UIColor colorWithWhite:0 alpha:0.3];
	pt.shadowOffset = CGSizeMake(0, -1);
	[pd addSubview:pt];
	UILabel *ps = JPLabel(CGRectMake(72, 40, W - 160, 22), JPFont(15), [UIColor whiteColor]);
	ps.text = JPT(@"personalOK");
	ps.adjustsFontSizeToFitWidth = YES;
	[pd addSubview:ps];
	UILabel *ok = JPLabel(CGRectMake(W - 80, 18, 44, 44), JPBold(26), [UIColor whiteColor]);
	ok.text = @"✓";
	ok.textAlignment = NSTextAlignmentCenter;
	ok.layer.cornerRadius = 22;
	ok.layer.borderWidth = 3;
	ok.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.85].CGColor;
	[pd addSubview:ok];
	[head addSubview:pd];
	_menu.headerView = head;

	__weak JPProfileController *weakSelf = self;
	NSArray *a = [NSArray arrayWithObject:[JPRow icon:@"pr_pin" title:JPT(@"myAddress") action:^{ JPPush([[JPPickupController alloc] initWithMyBranch]); }]];
	NSArray *b = [NSArray arrayWithObjects:
		[JPRow icon:@"pr_friends" title:JPT(@"inviteFriend") action:^{ JPPush([[JPInviteController alloc] init]); }],
		[JPRow icon:@"pr_gift" title:JPT(@"promo") action:^{ [weakSelf enterPromo]; }], nil];
	NSArray *c = [NSArray arrayWithObjects:
		[JPRow icon:@"pr_book" title:JPT(@"lessons") action:^{ JPPush([[JPLessonsController alloc] init]); }],
		[JPRow icon:@"pr_faq" title:JPT(@"faq") action:^{ JPPush([[JPFAQController alloc] init]); }], nil];
	_menu.sections = [NSArray arrayWithObjects:a, b, c, nil];
	_menu.footerView = JPDeveloperSocialView(self, W);
}

- (void)enterPromo {
	UIAlertView *a = [[UIAlertView alloc] initWithTitle:JPT(@"promo") message:nil delegate:nil cancelButtonTitle:JPT(@"cancel") otherButtonTitles:JPT(@"ok"), nil];
	a.alertViewStyle = UIAlertViewStylePlainTextInput;
	[a textFieldAtIndex:0].placeholder = JPT(@"promoPrompt");
	JPAlertBlock(a, ^(NSInteger idx) {
		if (idx == a.cancelButtonIndex) return;
		NSString *code = [[a textFieldAtIndex:0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
		if (!code.length) return;
		NSString *path = @"service/client/referral-bonus/enter-promo";
		NSArray *attempts = [NSArray arrayWithObjects:
			[NSArray arrayWithObjects:path, [NSDictionary dictionaryWithObject:code forKey:@"promoCode"], nil],
			[NSArray arrayWithObjects:path, [NSDictionary dictionaryWithObject:code forKey:@"code"], nil], nil];
		[[JPAPI shared] tryRequests:attempts accept:nil completion:^(JPResponse *r) {
			JPAlert(r.ok ? JPT(@"promoDone") : JPT(@"error"), r.ok ? nil : r.message);
		}];
	});
	[a show];
}

@end

#pragma mark - Settings

@implementation JPSettingsController

- (void)loadView {
	[super loadView];
	JPMenuView *menu = [[JPMenuView alloc] initWithFrame:self.body.bounds];
	menu.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	menu.tag = 9;
	[self.body addSubview:menu];
	[self reloadTexts];
}

- (void)reloadTexts {
	self.title = JPT(@"settings");
	JPMenuView *menu = (JPMenuView *)[self.body viewWithTag:9];
	__weak JPSettingsController *weakSelf = self;
	UISwitch *night = [[UISwitch alloc] init];
	night.on = JPNightMode();
	[night addTarget:self action:@selector(nightChanged:) forControlEvents:UIControlEventValueChanged];
	JPRow *nightRow = [JPRow icon:@"se_moon" title:JPT(@"night") action:nil];
	nightRow.accessory = night;
	JPRow *lang = [JPRow icon:@"se_globe" title:JPT(@"selectLanguage") action:^{ JPShowLanguagePicker(weakSelf.view); }];
	lang.badge = [[JPLanguage current] uppercaseString];
	JPRow *logout = [JPRow icon:@"se_logout" title:JPT(@"logout") action:^{ [weakSelf askLogout]; }];
	logout.destructive = YES;
	menu.sections = [NSArray arrayWithObjects:
		[NSArray arrayWithObjects:
			[JPRow icon:@"se_user" title:JPT(@"changeAccount") action:^{ [weakSelf askLogout]; }],
			[JPRow icon:@"se_branch" title:JPT(@"openBranch") action:^{ JPPush([[JPPickupController alloc] initWithMyBranch]); }],
			[JPRow icon:@"se_prohibited" title:JPT(@"prohibited") action:^{ JPPush([[JPProhibitedController alloc] init]); }], nil],
		[NSArray arrayWithObjects:
			[JPRow icon:@"se_phone" title:JPT(@"contacts") action:^{ JPPush([[JPContactsController alloc] init]); }],
			[JPRow icon:@"se_key" title:JPT(@"changePassword") action:^{ JPPush([[JPPasswordController alloc] init]); }],
			[JPRow icon:@"se_info" title:JPT(@"about") action:^{ [weakSelf about]; }],
			nightRow, lang,
			[JPRow icon:@"st_lost" title:JPT(@"apiLog") action:^{ JPPush([[JPApiLogController alloc] init]); }], nil],
		[NSArray arrayWithObject:logout], nil];
}

- (void)nightChanged:(UISwitch *)s {
	JPSetNightMode(s.on);
}

- (void)about {
	NSDate *exp = [[JPAPI shared] tokenExpiry];
	NSString *text = JPT(@"aboutText");
	if (exp) {
		NSDateFormatter *f = [[NSDateFormatter alloc] init];
		f.dateFormat = @"dd.MM.yyyy HH:mm";
		text = [text stringByAppendingFormat:@"\n\n%@: %@", JPT(@"tokenExp"), [f stringFromDate:exp]];
	}
	JPAlert(@"Jana 4S 0.2.0", text);
}

- (void)askLogout {
	UIAlertView *a = [[UIAlertView alloc] initWithTitle:nil message:JPT(@"logoutConfirm") delegate:nil cancelButtonTitle:JPT(@"cancel") otherButtonTitles:JPT(@"logout"), nil];
	JPAlertBlock(a, ^(NSInteger idx) {
		if (idx == a.cancelButtonIndex) return;
		[[JPAPI shared] post:@"service/client/v1/auth/logout" body:[NSDictionary dictionary] completion:nil];
		[[JPAPI shared] logout];
		[[NSNotificationCenter defaultCenter] postNotificationName:JPAuthExpiredNotification object:nil];
	});
	[a show];
}

@end

#pragma mark - Contacts (mock-up: big green card, rows, developer's socials)

@implementation JPContactsController

- (void)loadView {
	[super loadView];
	JPMenuView *menu = [[JPMenuView alloc] initWithFrame:self.body.bounds];
	menu.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	menu.tag = 9;
	[self.body addSubview:menu];
	[self reloadTexts];
}

- (void)reloadTexts {
	self.title = JPT(@"contacts");
	JPMenuView *menu = (JPMenuView *)[self.body viewWithTag:9];
	CGFloat W = self.body.bounds.size.width;
	UIView *head = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, 150)];
	UIImageView *green = [[UIImageView alloc] initWithImage:[JPStyle glossImage:JPGlossGreen height:150 radius:16 pressed:NO]];
	green.frame = CGRectMake(14, 0, W - 28, 150);
	UIImageView *logo = JPImage(@"logo", CGRectMake((W - 28 - 110) / 2, 20, 110, 110));
	logo.layer.cornerRadius = 20;
	logo.clipsToBounds = YES;
	[green addSubview:logo];
	[head addSubview:green];
	menu.headerView = head;
	JPRow *addr = [JPRow icon:@"ct_pin" title:@"Қалқаман-2, Қарақұлова көш., 40, 4 этаж" action:nil];
	addr.subtitle = JPT(@"address");
	JPRow *mail = [JPRow icon:@"ct_mail" title:@"info@janapost.kz" action:^{ JPOpenURL(@"mailto:info@janapost.kz"); }];
	mail.subtitle = JPT(@"email");
	mail.chevron = NO;
	JPRow *fb = [JPRow icon:@"ct_mail" title:@"feedback@janapost.kz" action:^{ JPOpenURL(@"mailto:feedback@janapost.kz"); }];
	fb.subtitle = JPT(@"feedback");
	fb.chevron = NO;
	JPRow *call = [JPRow icon:@"ct_phone" title:@"+7 777 027 53 40" action:^{ JPOpenURL(@"tel:+77770275340"); }];
	call.subtitle = JPT(@"callUs");
	call.chevron = NO;
	menu.sections = [NSArray arrayWithObject:[NSArray arrayWithObjects:addr, mail, fb, call, nil]];
	menu.footerView = JPDeveloperSocialView(self, W);
}

@end

#pragma mark - Messages

@implementation JPMessageController

- (void)loadView {
	[super loadView];
	JPMenuView *menu = [[JPMenuView alloc] initWithFrame:self.body.bounds];
	menu.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	menu.tag = 9;
	[self.body addSubview:menu];
	[self reloadTexts];
}

- (void)reloadTexts {
	self.title = JPT(@"tab.message");
	JPMenuView *menu = (JPMenuView *)[self.body viewWithTag:9];
	JPRow *(^cat)(NSString *, NSString *, NSString *) = ^JPRow *(NSString *icon, NSString *key, NSString *type) {
		return [JPRow icon:icon title:JPT(key) action:^{
			JPPush([[JPMessageListController alloc] initWithTitle:JPT(key) type:type]);
		}];
	};
	JPRow *support = [JPRow icon:@"ms_support" title:JPT(@"support") action:^{ JPPush([[JPChatController alloc] init]); }];
	support.subtitle = JPT(@"supportSub");
	JPRow *news = cat(@"logo", @"news", @"NEWS");
	menu.sections = [NSArray arrayWithObjects:[NSArray arrayWithObject:support],
		[NSArray arrayWithObjects:news, cat(@"ms_order", @"orderStatus", @"ORDER"), cat(@"ms_rate", @"rate", @"RATE"),
			cat(@"ms_wallet", @"wallet", @"WALLET"), cat(@"ms_promo", @"promotions", @"PROMOTION"), nil], nil];
}

@end
#pragma mark - Generic server list helpers

// Finds the list of items in a reply (rows / list / records / data array).
static NSArray *JPItems(JPResponse *r) {
	id rows = JPFind(r.json, [NSArray arrayWithObjects:@"rows", @"list", @"records", @"items", @"content", nil]);
	if ([rows isKindOfClass:[NSArray class]]) return rows;
	if ([r.data isKindOfClass:[NSArray class]]) return r.data;
	return nil;
}

static NSString *JPTitleOf(NSDictionary *it) {
	for (NSString *k in [NSArray arrayWithObjects:@"title", @"name", @"categoryName", @"question", @"subject", @"regionName", nil]) {
		NSString *v = JPStr(it, k);
		if (v) return v;
	}
	return nil;
}

static NSString *JPBodyOf(NSDictionary *it) {
	for (NSString *k in [NSArray arrayWithObjects:@"content", @"answer", @"summary", @"subTitle", @"desc", @"description", @"message", @"text", nil]) {
		NSString *v = JPStr(it, k);
		if (v) return v;
	}
	return nil;
}

static NSString *JPURLOf(NSDictionary *it) {
	for (NSString *k in [NSArray arrayWithObjects:@"videoUrl", @"video", @"url", @"link", @"jumpUrl", @"linkUrl", nil]) {
		NSString *v = JPStr(it, k);
		if ([v hasPrefix:@"http"]) return v;
	}
	return nil;
}

static void JPShowItem(NSDictionary *it) {
	NSString *url = JPURLOf(it);
	if (url) {
		JPOpenURL(url);
		return;
	}
	NSString *body = JPBodyOf(it);
	// Strip simple HTML from articles.
	body = [[body stringByReplacingOccurrencesOfString:@"<br>" withString:@"\n"] stringByReplacingOccurrencesOfString:@"</p>" withString:@"\n"];
	NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"<[^>]+>" options:0 error:NULL];
	if (body) body = [re stringByReplacingMatchesInString:body options:0 range:NSMakeRange(0, body.length) withTemplate:@""];
	JPAlert(JPTitleOf(it), body);
}

static NSDictionary *JPPage(void) {
	return [NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithInt:0], @"start", [NSNumber numberWithInt:30], @"length", nil];
}

#pragma mark - Messages of one category

@implementation JPMessageListController {
	NSString *_type;
	JPMenuView *_menu;
}

- (instancetype)initWithTitle:(NSString *)title type:(NSString *)type {
	if ((self = [super initWithNibName:nil bundle:nil])) {
		self.title = title;
		_type = [type copy];
	}
	return self;
}

- (void)loadView {
	[super loadView];
	_menu = [[JPMenuView alloc] initWithFrame:self.body.bounds];
	_menu.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	[self.body addSubview:_menu];
	_menu.sections = [NSArray arrayWithObject:[NSArray arrayWithObject:[JPRow icon:nil title:JPT(@"loading") action:nil]]];
}

- (void)viewDidLoad {
	[super viewDidLoad];
	NSMutableDictionary *b = [JPPage() mutableCopy];
	[b setObject:_type forKey:@"type"];
	NSArray *attempts = [NSArray arrayWithObjects:
		[NSArray arrayWithObjects:@"service/client/v1/message/page", b, nil],
		[NSArray arrayWithObjects:@"service/client/message/page", b, nil],
		[NSArray arrayWithObjects:@"service/client/v1/notice/page", b, nil],
		[NSArray arrayWithObjects:@"service/public/app_article_list", b, nil], nil];
	__weak JPMessageListController *weakSelf = self;
	[[JPAPI shared] tryRequests:attempts accept:^BOOL(JPResponse *r) { return JPItems(r).count > 0; } completion:^(JPResponse *r) {
		[weakSelf show:JPItems(r)];
	}];
}

- (void)show:(NSArray *)items {
	NSMutableArray *rows = [NSMutableArray array];
	for (id it in items) {
		NSString *t = JPTitleOf(it) ?: JPBodyOf(it);
		if (!t) continue;
		JPRow *row = [JPRow icon:nil title:t action:^{ JPShowItem(it); }];
		row.subtitle = JPFormatDate(JPNum(it, @"createTime") ?: JPNum(it, @"time"), YES);
		[rows addObject:row];
	}
	if (rows.count == 0) [rows addObject:[JPRow icon:nil title:JPT(@"noMessages") action:nil]];
	_menu.sections = [NSArray arrayWithObject:rows];
}

@end

#pragma mark - Pickup (map) — mock-up: pins, bottom card with rows, Select

@interface JPBranchPin : NSObject <MKAnnotation>
@property (nonatomic, assign) CLLocationCoordinate2D coordinate;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *code;
@property (nonatomic, strong) NSDictionary *info;
@end

@implementation JPBranchPin
@end

@implementation JPPickupController {
	MKMapView *_map;
	UIView *_panel;
	JPBranchPin *_selected;
	BOOL _myBranch;
	NSArray *_pins;
}

- (instancetype)initWithMyBranch {
	if ((self = [super initWithNibName:nil bundle:nil])) _myBranch = YES;
	return self;
}

- (void)loadView {
	[super loadView];
	self.title = _myBranch ? JPT(@"openBranch") : JPT(@"tab.pickup");
	_map = [[MKMapView alloc] initWithFrame:self.body.bounds];
	_map.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	_map.delegate = self;
	_map.showsUserLocation = YES;
	_map.region = MKCoordinateRegionMake(CLLocationCoordinate2DMake(43.65, 51.17), MKCoordinateSpanMake(0.12, 0.12));
	[self.body addSubview:_map];
}

- (void)viewDidLoad {
	[super viewDidLoad];
	__weak JPPickupController *weakSelf = self;
	[[JPAPI shared] post:@"service/client/common/branch_listV2" body:[NSDictionary dictionary] completion:^(JPResponse *r) {
		[weakSelf showBranches:r];
	}];
}

static double JPCoord(NSDictionary *d, NSArray *keys) {
	for (NSString *k in keys) {
		double v = JPNum(d, k);
		if (v != 0) return v;
	}
	return 0;
}

- (void)collect:(id)json into:(NSMutableArray *)out {
	if ([json isKindOfClass:[NSDictionary class]]) {
		double lat = JPCoord(json, [NSArray arrayWithObjects:@"latitude", @"lat", nil]);
		double lng = JPCoord(json, [NSArray arrayWithObjects:@"longitude", @"lng", @"lon", nil]);
		if (lat != 0 && lng != 0 && fabs(lat) <= 90 && fabs(lng) <= 180) {
			JPBranchPin *p = [[JPBranchPin alloc] init];
			p.coordinate = CLLocationCoordinate2DMake(lat, lng);
			p.code = JPStr(json, @"stationCode") ?: JPStr(json, @"code") ?: JPStr(json, @"branchCode") ?: @"";
			NSString *addr = JPStr(json, @"address") ?: JPStr(json, @"branchAddress") ?: JPStr(json, @"name") ?: @"";
			p.title = p.code.length ? [NSString stringWithFormat:@"%@ · %@", p.code, addr] : addr;
			p.info = json;
			[out addObject:p];
			return;
		}
		for (id v in [json allValues]) [self collect:v into:out];
	} else if ([json isKindOfClass:[NSArray class]]) {
		for (id v in json) [self collect:v into:out];
	}
}

- (void)showBranches:(JPResponse *)r {
	if (!r.ok) {
		JPAlert(JPT(@"error"), r.message);
		return;
	}
	NSMutableArray *pins = [NSMutableArray array];
	[self collect:r.json into:pins];
	_pins = pins;
	[_map addAnnotations:pins];
	NSString *mine = [[JPAccount shared] stationCode];
	if (_myBranch && mine) {
		for (JPBranchPin *p in pins) {
			if ([p.code caseInsensitiveCompare:mine] == NSOrderedSame) {
				[_map setRegion:MKCoordinateRegionMake(p.coordinate, MKCoordinateSpanMake(0.01, 0.01)) animated:NO];
				[_map selectAnnotation:p animated:YES];
				break;
			}
		}
	}
}

- (MKAnnotationView *)mapView:(MKMapView *)map viewForAnnotation:(id<MKAnnotation>)a {
	if (![a isKindOfClass:[JPBranchPin class]]) return nil;
	MKPinAnnotationView *v = (MKPinAnnotationView *)[map dequeueReusableAnnotationViewWithIdentifier:@"b"];
	if (!v) v = [[MKPinAnnotationView alloc] initWithAnnotation:a reuseIdentifier:@"b"];
	v.annotation = a;
	v.pinColor = MKPinAnnotationColorGreen;
	v.canShowCallout = YES;
	return v;
}

- (void)mapView:(MKMapView *)map didSelectAnnotationView:(MKAnnotationView *)view {
	if (![view.annotation isKindOfClass:[JPBranchPin class]]) return;
	_selected = (JPBranchPin *)view.annotation;
	[self showPanel];
}

static NSString *JPHours(NSDictionary *d) {
	NSString *h = JPStr(d, @"workTime") ?: JPStr(d, @"businessHours") ?: JPStr(d, @"workingHours") ?: JPStr(d, @"openTime");
	NSString *close = JPStr(d, @"closeTime");
	if (h && close && [h rangeOfString:@"-"].location == NSNotFound) h = [NSString stringWithFormat:@"%@ – %@", h, close];
	return h;
}

- (UIView *)row:(NSString *)icon title:(NSString *)title sub:(NSString *)sub y:(CGFloat)y width:(CGFloat)w right:(UIView *)right {
	UIView *r = [[UIView alloc] initWithFrame:CGRectMake(1, y, w - 2, 50)];
	[r addSubview:JPImage(icon, CGRectMake(10, 9, 32, 32))];
	CGFloat tw = w - 64 - (right ? right.bounds.size.width + 10 : 0);
	UILabel *t = JPLabel(CGRectMake(52, sub ? 5 : 0, tw, sub ? 22 : 50), JPBold(17), JPTextColor());
	t.text = title;
	t.adjustsFontSizeToFitWidth = YES;
	[r addSubview:t];
	if (sub) {
		UILabel *s = JPLabel(CGRectMake(52, 27, tw, 18), JPFont(14), JPSubTextColor());
		s.text = sub;
		[r addSubview:s];
	}
	if (right) {
		right.frame = CGRectMake(w - 12 - right.bounds.size.width, floor((50 - right.bounds.size.height) / 2), right.bounds.size.width, right.bounds.size.height);
		[r addSubview:right];
	}
	UIView *line = [[UIView alloc] initWithFrame:CGRectMake(0, 49, w - 2, 1)];
	line.backgroundColor = JPNightMode() ? JPHex(0x23272C) : JPHex(0xC9CED5);
	[r addSubview:line];
	return r;
}

- (void)showPanel {
	[_panel removeFromSuperview];
	NSDictionary *d = _selected.info;
	CGFloat W = self.body.bounds.size.width, H = self.body.bounds.size.height;
	CGFloat ph = 330;
	_panel = [[UIView alloc] initWithFrame:CGRectMake(0, H - ph, W, ph)];
	_panel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
	_panel.backgroundColor = JPLinenDark();
	UIImageView *head = [[UIImageView alloc] initWithImage:[JPStyle glossImage:JPGlossSilver height:52 radius:2 pressed:NO]];
	head.frame = CGRectMake(0, 0, W, 52);
	UILabel *bt = JPLabel(CGRectMake(14, 0, W - 140, 50), JPBold(26), JPHex(0x2B2F35));
	bt.text = JPT(@"branch");
	[head addSubview:bt];
	double rating = JPNum(d, @"score") ?: (JPNum(d, @"rating") ?: JPNum(d, @"star"));
	if (rating > 0) {
		UILabel *rt = JPLabel(CGRectMake(W - 120, 0, 106, 50), JPBold(22), JPHex(0x2B2F35));
		rt.text = [NSString stringWithFormat:@"⭐ %.1f", rating];
		rt.textAlignment = NSTextAlignmentRight;
		[head addSubview:rt];
	}
	[_panel addSubview:head];
	JPCardView *card = [[JPCardView alloc] initWithFrame:CGRectMake(10, 60, W - 20, 204)];
	CGFloat cw = card.bounds.size.width;
	UIButton *copy = [UIButton buttonWithType:UIButtonTypeCustom];
	copy.frame = CGRectMake(0, 0, 32, 32);
	[copy setImage:[UIImage imageNamed:@"mp_copy"] forState:UIControlStateNormal];
	[copy addTarget:self action:@selector(copyAddress) forControlEvents:UIControlEventTouchUpInside];
	NSString *addr = JPStr(d, @"address") ?: JPStr(d, @"branchAddress") ?: JPStr(d, @"name") ?: _selected.title;
	[card addSubview:[self row:@"mp_pin" title:addr sub:_selected.code y:1 width:cw right:copy]];
	UIImageView *open = [[UIImageView alloc] initWithImage:[JPStyle pill:JPT(@"open") gloss:JPGlossGreen font:JPBold(14)]];
	open.frame = CGRectMake(0, 0, open.image.size.width, open.image.size.height);
	NSString *hours = JPHours(d);
	[card addSubview:[self row:@"mp_clock" title:hours ? [NSString stringWithFormat:@"%@ · %@", JPT(@"daily"), hours] : JPT(@"daily") sub:nil y:51 width:cw right:hours ? open : nil]];
	NSString *phone = JPStr(d, @"phone") ?: JPStr(d, @"mobile") ?: JPStr(d, @"contactPhone") ?: @"—";
	UIButton *call = [UIButton buttonWithType:UIButtonTypeCustom];
	call.frame = CGRectMake(0, 0, 40, 40);
	[call setImage:[UIImage imageNamed:@"ct_phone"] forState:UIControlStateNormal];
	[call addTarget:self action:@selector(call) forControlEvents:UIControlEventTouchUpInside];
	[card addSubview:[self row:@"mp_phone" title:phone sub:JPT(@"contact") y:101 width:cw right:call]];
	NSString *dist = nil, *walk = nil;
	CLLocation *me = _map.userLocation.location;
	if (me) {
		CLLocation *there = [[CLLocation alloc] initWithLatitude:_selected.coordinate.latitude longitude:_selected.coordinate.longitude];
		double m = [me distanceFromLocation:there];
		dist = [NSString stringWithFormat:@"%d %@", (int)m, JPT(@"mAway")];
		walk = [NSString stringWithFormat:@"%d %@", MAX(1, (int)(m / 80)), JPT(@"min")];
	}
	UIButton *route = JPButton([JPT(@"route") stringByAppendingString:@" ›"], JPGlossBlue, 34, self, @selector(route));
	route.titleLabel.font = JPBold(16);
	route.frame = CGRectMake(0, 0, 108, 34);
	[card addSubview:[self row:@"mp_route" title:dist ?: @"—" sub:walk y:151 width:cw right:route]];
	[_panel addSubview:card];
	UIButton *select = JPButton(JPT(@"select"), JPGlossGreen, 52, self, @selector(selectBranch));
	select.titleLabel.font = JPBold(24);
	select.frame = CGRectMake(10, 272, W - 20, 52);
	[_panel addSubview:select];
	[self.body addSubview:_panel];
	_panel.frame = CGRectOffset(_panel.frame, 0, ph);
	[UIView animateWithDuration:0.25 animations:^{ self->_panel.frame = CGRectMake(0, H - ph, W, ph); }];
	// Keep the pin visible above the panel.
	MKCoordinateRegion reg = _map.region;
	reg.center = CLLocationCoordinate2DMake(_selected.coordinate.latitude - reg.span.latitudeDelta * 0.25, _selected.coordinate.longitude);
	[_map setRegion:reg animated:YES];
}

- (void)copyAddress {
	NSString *a = JPStr(_selected.info, @"address") ?: _selected.title;
	[UIPasteboard generalPasteboard].string = a;
	JPToast(self.view, JPT(@"copied"), a, nil);
}

- (void)call {
	NSString *ph = JPStr(_selected.info, @"phone") ?: JPStr(_selected.info, @"mobile") ?: JPStr(_selected.info, @"contactPhone");
	if (ph) JPOpenURL([@"tel:" stringByAppendingString:[[ph componentsSeparatedByCharactersInSet:[[NSCharacterSet characterSetWithCharactersInString:@"+0123456789"] invertedSet]] componentsJoinedByString:@""]]);
}

- (void)route {
	if (!_selected) return;
	CLLocationCoordinate2D c = _selected.coordinate;
	JPOpenURL([NSString stringWithFormat:@"http://maps.apple.com/?daddr=%f,%f", c.latitude, c.longitude]);
}

- (void)selectBranch {
	if (!_selected) return;
	if (_selected.code.length) [[NSUserDefaults standardUserDefaults] setObject:_selected.code forKey:@"jp.branch"];
	JPToast(self.view, JPT(@"selected"), _selected.title, nil);
}

@end

#pragma mark - Invite a friend

@implementation JPInviteController {
	UIScrollView *_scroll;
	id _data;
}

- (void)loadView {
	[super loadView];
	self.title = JPT(@"inviteFriend");
	_scroll = [[UIScrollView alloc] initWithFrame:self.body.bounds];
	_scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	_scroll.alwaysBounceVertical = YES;
	[self.body addSubview:_scroll];
	[self rebuild];
}

- (void)viewDidLoad {
	[super viewDidLoad];
	NSArray *attempts = [NSArray arrayWithObjects:
		[NSArray arrayWithObjects:@"service/client/referral-bonus", [NSDictionary dictionary], nil],
		[NSArray arrayWithObjects:@"service/client/referral-bonus/info", [NSDictionary dictionary], nil], nil];
	__weak JPInviteController *weakSelf = self;
	[[JPAPI shared] tryRequests:attempts accept:nil completion:^(JPResponse *r) {
		JPInviteController *s = weakSelf;
		if (!s) return;
		s->_data = r.data ?: r.json;
		[s rebuild];
	}];
}

- (NSString *)code {
	id v = JPFind(_data, [NSArray arrayWithObjects:@"promoCode", @"inviteCode", @"referralCode", @"code", nil]);
	if ([v isKindOfClass:[NSNumber class]]) return [v stringValue];
	return [v isKindOfClass:[NSString class]] ? v : ([[JPAccount shared] clientID] ?: @"—");
}

- (NSString *)amount:(NSArray *)keys {
	id v = JPFind(_data, keys);
	return [v respondsToSelector:@selector(doubleValue)] ? [NSString stringWithFormat:@"%.0f", [v doubleValue]] : @"0";
}

// QR via Core Image (iOS 7+); on iOS 6 the code is shown as text only.
- (UIImage *)qrFor:(NSString *)text side:(CGFloat)side {
	Class filterClass = NSClassFromString(@"CIFilter");
	CIFilter *f = [filterClass filterWithName:@"CIQRCodeGenerator"];
	if (!f) return nil;
	[f setValue:[text dataUsingEncoding:NSUTF8StringEncoding] forKey:@"inputMessage"];
	[f setValue:@"M" forKey:@"inputCorrectionLevel"];
	CIImage *ci = f.outputImage;
	if (!ci) return nil;
	CIContext *ctx = [CIContext contextWithOptions:nil];
	CGImageRef cg = [ctx createCGImage:ci fromRect:ci.extent];
	UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), YES, 0);
	CGContextRef g = UIGraphicsGetCurrentContext();
	CGContextSetInterpolationQuality(g, kCGInterpolationNone);
	[[UIColor whiteColor] setFill];
	CGContextFillRect(g, CGRectMake(0, 0, side, side));
	CGContextTranslateCTM(g, 0, side);
	CGContextScaleCTM(g, 1, -1);
	CGContextDrawImage(g, CGRectMake(8, 8, side - 16, side - 16), cg);
	UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
	UIGraphicsEndImageContext();
	CGImageRelease(cg);
	return img;
}

- (void)rebuild {
	for (UIView *v in [_scroll.subviews copy]) [v removeFromSuperview];
	CGFloat W = _scroll.bounds.size.width, y = 12;
	UIImageView *total = [[UIImageView alloc] initWithImage:[JPStyle glossImage:JPGlossGreen height:80 radius:12 pressed:NO]];
	total.frame = CGRectMake(10, y, W - 20, 80);
	UILabel *tt = JPLabel(CGRectMake(14, 10, W - 48, 22), JPBold(16), [UIColor whiteColor]);
	tt.text = JPT(@"totalCollected");
	[total addSubview:tt];
	UILabel *tv = JPLabel(CGRectMake(14, 34, W - 48, 36), JPBold(30), [UIColor whiteColor]);
	tv.text = [NSString stringWithFormat:@"%@ ₸", [self amount:[NSArray arrayWithObjects:@"totalAmount", @"total", @"totalBonus", @"collected", nil]]];
	tv.shadowColor = [UIColor colorWithWhite:0 alpha:0.3];
	tv.shadowOffset = CGSizeMake(0, -1);
	[total addSubview:tv];
	[_scroll addSubview:total];
	y += 92;
	NSString *code = [self code];
	UIImage *qr = [self qrFor:code side:180];
	CGFloat ch = 150 + (qr ? 196 : 0);
	JPCardView *card = [[JPCardView alloc] initWithFrame:CGRectMake(10, y, W - 20, ch)];
	CGFloat cw = card.bounds.size.width;
	UILabel *ct = JPLabel(CGRectMake(14, 12, cw - 28, 20), JPFont(15), JPSubTextColor());
	ct.text = JPT(@"yourPromo");
	ct.textAlignment = NSTextAlignmentCenter;
	[card addSubview:ct];
	UILabel *cv = JPLabel(CGRectMake(14, 34, cw - 28, 40), JPBold(34), JPTextColor());
	cv.text = code;
	cv.textAlignment = NSTextAlignmentCenter;
	cv.adjustsFontSizeToFitWidth = YES;
	[card addSubview:cv];
	UILabel *it = JPLabel(CGRectMake(14, 76, cw - 28, 40), JPFont(15), JPSubTextColor());
	it.text = JPT(@"inviteText");
	it.numberOfLines = 2;
	it.textAlignment = NSTextAlignmentCenter;
	[card addSubview:it];
	CGFloat cy = 120;
	if (qr) {

		UIImageView *qv = [[UIImageView alloc] initWithImage:qr];
		qv.frame = CGRectMake((cw - 180) / 2, cy, 180, 180);
		[card addSubview:qv];
		cy += 192;
	}
	[_scroll addSubview:card];
	y += ch + 12;
	UIButton *share = JPButton(JPT(@"share"), JPGlossBlue, 50, self, @selector(share));
	share.frame = CGRectMake(10, y, W - 20, 50);
	[_scroll addSubview:share];
	y += 62;
	JPRow *mine = [JPRow icon:@"pr_gift" title:JPT(@"myBonuses") action:nil];
	mine.value = [NSString stringWithFormat:@"%@ Б", [[JPAccount shared] bonuses]];
	__weak JPInviteController *weakSelf = self;
	JPRow *get = [JPRow icon:@"pr_friends" title:JPT(@"getBonus") action:^{ [weakSelf share]; }];
	JPRow *terms = [JPRow icon:@"pr_book" title:JPT(@"promoTerms") action:^{ JPAlert(JPT(@"promoTerms"), JPT(@"promoTermsText")); }];
	JPMenuView *menu = [[JPMenuView alloc] initWithFrame:CGRectMake(0, y - 12, W, 180)];
	menu.scrollEnabled = NO;
	menu.sections = [NSArray arrayWithObject:[NSArray arrayWithObjects:mine, get, terms, nil]];
	[_scroll addSubview:menu];
	y += 170;
	_scroll.contentSize = CGSizeMake(W, y + 20);
}

- (void)share {
	NSString *text = [NSString stringWithFormat:@"%@: %@", JPT(@"yourPromo"), [self code]];
	Class activity = NSClassFromString(@"UIActivityViewController");
	if (activity) {
		UIViewController *vc = [[activity alloc] initWithActivityItems:[NSArray arrayWithObject:text] applicationActivities:nil];
		[self presentViewController:vc animated:YES completion:nil];
	} else {
		[UIPasteboard generalPasteboard].string = text;
		JPToast(self.view, JPT(@"copied"), text, nil);
	}
}

@end

#pragma mark - Lessons (platforms -> videos)

static NSArray *JPPlatforms(void) {
	// name, image (nil = drawn tile), search words
	return [NSArray arrayWithObjects:
		[NSArray arrayWithObjects:@"Shein", @"hm_shein", @"shein", nil],
		[NSArray arrayWithObjects:@"Pinduoduo", @"hm_pdd", @"pinduoduo", nil],
		[NSArray arrayWithObjects:@"Taobao", @"", @"taobao", nil],
		[NSArray arrayWithObjects:@"1688", @"", @"1688", nil],
		[NSArray arrayWithObjects:@"JD.com", @"hm_jd", @"jd", nil],
		[NSArray arrayWithObjects:@"Temu", @"hm_temu", @"temu", nil],
		[NSArray arrayWithObjects:@"Jańa Post", @"logo", @"jana", nil], nil];
}

static NSArray *JPLessonCache;

static UIImage *JPTextTile(NSString *text, JPGloss gloss, CGFloat side) {
	UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), NO, 0);
	[[JPStyle glossImage:gloss height:side radius:side * 0.22 pressed:NO] drawInRect:CGRectMake(0, 0, side, side)];
	UIFont *f = JPBold(side * 0.26);
	CGSize s = [text sizeWithFont:f];
	[[UIColor whiteColor] set];
	[text drawAtPoint:CGPointMake((side - s.width) / 2, (side - s.height) / 2) withFont:f];
	UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
	UIGraphicsEndImageContext();
	return img;
}

static void JPLoadLessons(void (^done)(NSArray *items)) {
	if (JPLessonCache) {
		done(JPLessonCache);
		return;
	}
	NSArray *attempts = [NSArray arrayWithObjects:
		[NSArray arrayWithObjects:@"service/public/lesson/list", JPPage(), nil],
		[NSArray arrayWithObjects:@"service/public/app_lesson_list", JPPage(), nil],
		[NSArray arrayWithObjects:@"service/public/app_article_list", JPPage(), nil], nil];
	[[JPAPI shared] tryRequests:attempts accept:^BOOL(JPResponse *r) { return JPItems(r).count > 0; } completion:^(JPResponse *r) {
		JPLessonCache = JPItems(r) ?: [NSArray array];
		done(JPLessonCache);
	}];
}

static NSArray *JPLessonsFor(NSArray *items, NSString *word) {
	NSMutableArray *out = [NSMutableArray array];
	for (id it in items) {
		NSData *d = [NSJSONSerialization dataWithJSONObject:it options:0 error:NULL];
		NSString *all = [[[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] lowercaseString];
		if ([all rangeOfString:word].location != NSNotFound) [out addObject:it];
	}
	return out;
}

@implementation JPLessonsController {
	UIScrollView *_scroll;
	NSArray *_items;
}

- (void)loadView {
	[super loadView];
	self.title = JPT(@"lessons");
	_scroll = [[UIScrollView alloc] initWithFrame:self.body.bounds];
	_scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	_scroll.alwaysBounceVertical = YES;
	[self.body addSubview:_scroll];
	[self rebuild];
}

- (void)viewDidLoad {
	[super viewDidLoad];
	__weak JPLessonsController *weakSelf = self;
	JPLoadLessons(^(NSArray *items) {
		JPLessonsController *s = weakSelf;
		if (!s) return;
		s->_items = items;
		[s rebuild];
	});
}

- (void)rebuild {
	for (UIView *v in [_scroll.subviews copy]) [v removeFromSuperview];
	NSArray *pf = JPPlatforms();
	CGFloat W = _scroll.bounds.size.width, cell = floor((W - 30) / 2), y = 12;
	for (NSUInteger i = 0; i < pf.count; i++) {
		NSArray *p = [pf objectAtIndex:i];
		CGFloat x = 10 + (i % 2) * (cell + 10);
		if (i % 2 == 0 && i > 0) y += 150;
		UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
		b.frame = CGRectMake(x, y, cell, 140);
		[b setBackgroundImage:[JPStyle cardImage] forState:UIControlStateNormal];
		b.tag = (NSInteger)i;
		[b addTarget:self action:@selector(open:) forControlEvents:UIControlEventTouchUpInside];
		NSString *img = [p objectAtIndex:1];
		UIImage *icon = img.length ? [UIImage imageNamed:img] : JPTextTile([p objectAtIndex:0], JPGlossOrange, 70);
		UIImageView *iv = [[UIImageView alloc] initWithImage:icon];
		iv.frame = CGRectMake((cell - 72) / 2, 12, 72, 72);
		iv.contentMode = UIViewContentModeScaleAspectFit;
		if ([img isEqualToString:@"logo"]) {
			iv.layer.cornerRadius = 14;
			iv.clipsToBounds = YES;
		}
		[b addSubview:iv];
		UILabel *t = JPLabel(CGRectMake(6, 88, cell - 12, 22), JPBold(16), JPTextColor());
		t.text = [p objectAtIndex:0];
		t.textAlignment = NSTextAlignmentCenter;
		[b addSubview:t];
		UILabel *c = JPLabel(CGRectMake(6, 110, cell - 12, 18), JPFont(13), JPSubTextColor());
		c.text = _items ? [NSString stringWithFormat:JPT(@"lessonsCount"), (int)JPLessonsFor(_items, [p objectAtIndex:2]).count] : JPT(@"loading");
		c.textAlignment = NSTextAlignmentCenter;
		[b addSubview:c];
		[_scroll addSubview:b];
	}
	_scroll.contentSize = CGSizeMake(W, y + 170);
}

- (void)open:(UIButton *)b {
	NSArray *p = [JPPlatforms() objectAtIndex:(NSUInteger)b.tag];
	NSArray *list = JPLessonsFor(_items, [p objectAtIndex:2]);
	JPPush([[JPItemListController alloc] initWithTitle:[p objectAtIndex:0] items:list empty:JPT(@"noLessons")]);
}

@end

@implementation JPItemListController {
	NSArray *_items;
	NSString *_empty;
}

- (instancetype)initWithTitle:(NSString *)title items:(NSArray *)items empty:(NSString *)empty {
	if ((self = [super initWithNibName:nil bundle:nil])) {
		self.title = title;
		_items = items;
		_empty = [empty copy];
	}
	return self;
}

- (void)loadView {
	[super loadView];
	JPMenuView *menu = [[JPMenuView alloc] initWithFrame:self.body.bounds];
	menu.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	[self.body addSubview:menu];
	NSMutableArray *rows = [NSMutableArray array];
	for (id it in _items) {
		NSString *t = JPTitleOf(it);
		if (!t) continue;
		JPRow *r = [JPRow icon:JPURLOf(it) ? @"tab_pickup" : nil title:t action:^{ JPShowItem(it); }];
		if (!JPURLOf(it)) r.icon = nil;
		[rows addObject:r];
	}
	if (rows.count == 0) [rows addObject:[JPRow icon:nil title:_empty action:nil]];
	menu.sections = [NSArray arrayWithObject:rows];
}

@end

#pragma mark - FAQ

@implementation JPFAQController {
	JPMenuView *_menu;
}

- (void)loadView {
	[super loadView];
	self.title = JPT(@"faq");
	_menu = [[JPMenuView alloc] initWithFrame:self.body.bounds];
	_menu.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	[self.body addSubview:_menu];
	_menu.sections = [NSArray arrayWithObject:[NSArray arrayWithObject:[JPRow icon:nil title:JPT(@"loading") action:nil]]];
}

- (void)viewDidLoad {
	[super viewDidLoad];
	__weak JPFAQController *weakSelf = self;
	[[JPAPI shared] post:@"service/public/faq/category_list" body:[NSDictionary dictionary] completion:^(JPResponse *r) {
		[weakSelf show:JPItems(r)];
	}];
}

- (void)show:(NSArray *)cats {
	NSMutableArray *rows = [NSMutableArray array];
	for (id c in cats) {
		NSString *t = JPTitleOf(c);
		if (!t) continue;
		JPRow *r = [JPRow icon:@"pr_faq" title:t action:^{
			// Questions may come inside the category, or from a second request.
			id inner = JPFind(c, [NSArray arrayWithObjects:@"faqList", @"list", @"children", @"items", nil]);
			if ([inner isKindOfClass:[NSArray class]] && [inner count]) {
				JPPush([[JPItemListController alloc] initWithTitle:t items:inner empty:JPT(@"noMessages")]);
				return;
			}
			NSString *cid = JPStr(c, @"id") ?: JPStr(c, @"categoryId") ?: @"";
			NSDictionary *b1 = [NSDictionary dictionaryWithObjectsAndKeys:cid, @"categoryId", nil];
			NSDictionary *b2 = [NSDictionary dictionaryWithObjectsAndKeys:cid, @"id", nil];
			NSArray *attempts = [NSArray arrayWithObjects:
				[NSArray arrayWithObjects:@"service/public/faq/list", b1, nil],
				[NSArray arrayWithObjects:@"service/public/faq/page", b1, nil],
				[NSArray arrayWithObjects:@"service/public/faq/detail", b2, nil], nil];
			[[JPAPI shared] tryRequests:attempts accept:^BOOL(JPResponse *x) { return JPItems(x).count > 0; } completion:^(JPResponse *x) {
				JPPush([[JPItemListController alloc] initWithTitle:t items:JPItems(x) empty:JPT(@"noMessages")]);
			}];
		}];
		[rows addObject:r];
	}
	if (rows.count == 0) [rows addObject:[JPRow icon:nil title:JPT(@"noMessages") action:nil]];
	_menu.sections = [NSArray arrayWithObject:rows];
}

@end

#pragma mark - Prohibited items (grid, like the official list, iOS 6 cards)

@implementation JPProhibitedController

- (void)loadView {
	[super loadView];
	self.title = JPT(@"prohibited");
	UIScrollView *sc = [[UIScrollView alloc] initWithFrame:self.body.bounds];
	sc.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	sc.alwaysBounceVertical = YES;
	[self.body addSubview:sc];
	CGFloat W = sc.bounds.size.width, y = 12;
	UIImageView *info = [[UIImageView alloc] initWithImage:[JPStyle glossImage:JPGlossGreen height:96 radius:12 pressed:NO]];
	info.frame = CGRectMake(10, y, W - 20, 96);
	UILabel *it = JPLabel(CGRectMake(14, 8, W - 48, 24), JPBold(18), [UIColor whiteColor]);
	it.text = JPT(@"pi.title");
	[info addSubview:it];
	UILabel *is = JPLabel(CGRectMake(14, 32, W - 48, 58), JPFont(14), [UIColor whiteColor]);
	is.numberOfLines = 3;
	is.text = JPT(@"pi.sub");
	[info addSubview:is];
	[sc addSubview:info];
	y += 108;
	NSArray *keys = [NSArray arrayWithObjects:@"alcohol", @"weapons", @"medicines", @"sprays", @"animals", @"radioactive", @"flammable", @"food",
		@"oxidizers", @"toxic", @"other", @"copyright", @"household", @"tobacco", @"cultural", @"surveillance", @"redbook", nil];
	CGFloat cell = floor((W - 30) / 2);
	for (NSUInteger i = 0; i < keys.count; i++) {
		NSString *k = [keys objectAtIndex:i];
		CGFloat x = 10 + (i % 2) * (cell + 10);
		if (i % 2 == 0 && i > 0) y += 140;
		JPCardView *c = [[JPCardView alloc] initWithFrame:CGRectMake(x, y, cell, 130)];
		[c addSubview:JPImage([@"pi_" stringByAppendingString:k], CGRectMake(12, 10, 56, 56))];
		UILabel *l = JPLabel(CGRectMake(12, 70, cell - 24, 54), JPBold(14), JPTextColor());
		l.numberOfLines = 3;
		l.text = JPT([@"pi." stringByAppendingString:k]);
		[c addSubview:l];
		[sc addSubview:c];
	}
	y += 140;
	UIImageView *warn = [[UIImageView alloc] initWithImage:[JPStyle glossImage:JPGlossRed height:96 radius:12 pressed:NO]];
	warn.frame = CGRectMake(10, y, W - 20, 96);
	UILabel *wt = JPLabel(CGRectMake(14, 8, W - 48, 24), JPBold(17), [UIColor whiteColor]);
	wt.text = JPT(@"pi.title");
	[warn addSubview:wt];
	UILabel *ws = JPLabel(CGRectMake(14, 32, W - 48, 58), JPFont(14), [UIColor whiteColor]);
	ws.numberOfLines = 3;
	ws.text = JPT(@"pi.warn");
	[warn addSubview:ws];
	[sc addSubview:warn];
	sc.contentSize = CGSizeMake(W, y + 112);
}

@end

#pragma mark - Change password

@implementation JPPasswordController {
	UITextField *_old, *_new;
}

- (UITextField *)field:(NSString *)ph y:(CGFloat)y {
	CGFloat W = self.body.bounds.size.width;
	UIImageView *bg = [[UIImageView alloc] initWithImage:[JPStyle cardImage]];
	bg.frame = CGRectMake(10, y, W - 20, 50);
	bg.userInteractionEnabled = YES;
	UITextField *f = [[UITextField alloc] initWithFrame:CGRectMake(14, 0, W - 48, 50)];
	f.placeholder = ph;
	f.secureTextEntry = YES;
	f.font = JPFont(18);
	f.textColor = JPTextColor();
	f.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
	[bg addSubview:f];
	[self.body addSubview:bg];
	return f;
}

- (void)loadView {
	[super loadView];
	self.title = JPT(@"changePassword");
	_old = [self field:JPT(@"oldPassword") y:20];
	_new = [self field:JPT(@"newPassword") y:80];
	UIButton *save = JPButton(JPT(@"save"), JPGlossGreen, 52, self, @selector(save));
	save.frame = CGRectMake(10, 146, self.body.bounds.size.width - 20, 52);
	[self.body addSubview:save];
}

- (void)save {
	NSString *o = _old.text ?: @"", *n = _new.text ?: @"";
	if (n.length < 4) {
		[_new becomeFirstResponder];
		return;
	}
	[self.view endEditing:YES];
	NSString *path = @"service/client/auth/update_password";
	NSArray *attempts = [NSArray arrayWithObjects:
		[NSArray arrayWithObjects:path, [NSDictionary dictionaryWithObjectsAndKeys:o, @"oldPassword", n, @"newPassword", nil], nil],
		[NSArray arrayWithObjects:path, [NSDictionary dictionaryWithObjectsAndKeys:o, @"old_password", n, @"new_password", nil], nil],
		[NSArray arrayWithObjects:path, [NSDictionary dictionaryWithObjectsAndKeys:o, @"oldPwd", n, @"newPwd", nil], nil], nil];
	__weak JPPasswordController *weakSelf = self;
	[[JPAPI shared] tryRequests:attempts accept:nil completion:^(JPResponse *r) {
		JPAlert(r.ok ? JPT(@"passwordChanged") : JPT(@"error"), r.ok ? nil : r.message);
		if (r.ok) [weakSelf.navigationController popViewControllerAnimated:YES];
	}];
}

@end

#pragma mark - Server log (to send to the developer)

@implementation JPApiLogController {
	UITextView *_text;
}

- (void)loadView {
	[super loadView];
	self.title = JPT(@"apiLog");
	CGFloat W = self.body.bounds.size.width, H = self.body.bounds.size.height;
	UILabel *hint = JPLabel(CGRectMake(12, 8, W - 24, 40), JPFont(13), JPSubTextColor());
	hint.numberOfLines = 2;
	hint.text = JPT(@"apiLogHint");
	[self.body addSubview:hint];
	_text = [[UITextView alloc] initWithFrame:CGRectMake(10, 52, W - 20, H - 52 - 70)];
	_text.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	_text.editable = NO;
	_text.font = [UIFont fontWithName:@"Courier" size:11];
	_text.layer.cornerRadius = 8;
	_text.text = [[JPAPI shared] journal];
	[self.body addSubview:_text];
	UIButton *copy = JPButton(JPT(@"copy"), JPGlossBlue, 50, self, @selector(copyAll));
	copy.frame = CGRectMake(10, H - 62, W - 20, 50);
	copy.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
	[self.body addSubview:copy];
}

- (void)copyAll {
	[UIPasteboard generalPasteboard].string = _text.text;
	JPToast(self.view, JPT(@"copied"), @"", nil);
}

@end
