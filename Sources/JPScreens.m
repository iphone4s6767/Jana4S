#import "JPScreens.h"
#import <MapKit/MapKit.h>
#import <objc/runtime.h>

@interface JPSettingsController () <UIAlertViewDelegate>
@end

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

#pragma mark - Home

@implementation JPHomeController {
	UIScrollView *_scroll;
	UILabel *_branch, *_balance;
}

- (instancetype)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
	if ((self = [super initWithNibName:n bundle:b])) self.title = @"";
	return self;
}

- (void)loadView {
	[super loadView];
	_scroll = [[UIScrollView alloc] initWithFrame:self.body.bounds];
	_scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	_scroll.alwaysBounceVertical = YES;
	[self.body addSubview:_scroll];
	// Header: our logo, branch selector, balance pill.
	UIImageView *logo = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"logo"]];
	logo.frame = CGRectMake(0, 0, 34, 34);
	logo.layer.cornerRadius = 7;
	logo.clipsToBounds = YES;
	self.navBar.leftView = logo;
	_balance = JPLabel(CGRectMake(0, 0, 70, 32), JPBold(16), [UIColor whiteColor]);
	_balance.textAlignment = NSTextAlignmentCenter;
	UIImageView *pill = [[UIImageView alloc] initWithImage:[JPStyle glossImage:JPGlossGreen height:32 radius:16 pressed:NO]];
	pill.frame = CGRectMake(0, 0, 70, 32);
	[pill addSubview:_balance];
	self.navBar.rightView = pill;
	self.navBar.titleLabel.font = JPBold(15);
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

- (void)rebuild {
	for (UIView *v in [_scroll.subviews copy]) [v removeFromSuperview];
	JPAccount *acc = [JPAccount shared];
	self.navBar.titleLabel.text = [NSString stringWithFormat:@"%@ ▸", [acc branchName] ?: JPT(@"branch")];
	_balance.text = [NSString stringWithFormat:@"%@ $", [acc wallet]];
	CGFloat W = _scroll.bounds.size.width, y = 14;

	UILabel *t = JPLabel(CGRectMake(16, y, W - 32, 30), JPBold(26), JPTextColor());
	t.text = JPT(@"homeTitle");
	t.adjustsFontSizeToFitWidth = YES;
	t.shadowColor = [UIColor colorWithWhite:1 alpha:JPNightMode() ? 0 : 0.6];
	t.shadowOffset = CGSizeMake(0, 1);
	[_scroll addSubview:t];
	UILabel *s = JPLabel(CGRectMake(16, y + 30, W - 32, 22), JPFont(18), JPTextColor());
	s.text = JPT(@"homeSub");
	[_scroll addSubview:s];
	y += 64;

	// Warehouse card.
	NSString *cid = [acc clientID] ?: @"—", *wphone = [acc warehousePhone] ?: @"—", *addr = [acc warehouseAddress] ?: @"—";
	UIFont *af = JPFont(15);
	CGFloat addrH = MAX(22, [addr sizeWithFont:af constrainedToSize:CGSizeMake(W - 150, 200)].height);
	JPCardView *card = [[JPCardView alloc] initWithFrame:CGRectMake(10, y, W - 20, 132 + addrH)];
	UILabel *wh = JPLabel(CGRectMake(14, 14, 160, 26), JPBold(21), JPTextColor());
	wh.text = JPT(@"warehouse");
	[card addSubview:wh];
	UIButton *copyAll = JPButton(JPT(@"copyAll"), JPGlossBlue, 36, self, @selector(copyAll));
	copyAll.frame = CGRectMake(card.bounds.size.width - 140, 10, 128, 36);
	[card addSubview:copyAll];
	NSArray *labels = [NSArray arrayWithObjects:JPT(@"yourID"), JPT(@"phone"), JPT(@"address"), nil];
	NSArray *values = [NSArray arrayWithObjects:cid, wphone, addr, nil];
	CGFloat ry = 56;
	for (NSUInteger i = 0; i < 3; i++) {
		UILabel *k = JPLabel(CGRectMake(14, ry, 90, 22), JPFont(16), JPSubTextColor());
		k.text = [labels objectAtIndex:i];
		[card addSubview:k];
		CGFloat h = i == 2 ? addrH : 22;
		UILabel *v = JPLabel(CGRectMake(100, ry, card.bounds.size.width - 100 - 40, h), i == 2 ? af : JPFont(17), JPTextColor());
		v.text = [values objectAtIndex:i];
		v.textAlignment = NSTextAlignmentRight;
		v.numberOfLines = 0;
		[card addSubview:v];
		UIButton *cp = [UIButton buttonWithType:UIButtonTypeCustom];
		cp.frame = CGRectMake(card.bounds.size.width - 36, ry - 4, 30, 30);
		[cp setTitle:@"📄" forState:UIControlStateNormal];
		cp.tag = (NSInteger)i;
		[cp addTarget:self action:@selector(copyOne:) forControlEvents:UIControlEventTouchUpInside];
		[card addSubview:cp];
		ry += h + 12;
	}
	[_scroll addSubview:card];
	y += card.bounds.size.height + 14;

	// Shops (open the site in Safari; on iOS 6-10 there are no apps for them).
	NSArray *shops = [NSArray arrayWithObjects:
		[NSArray arrayWithObjects:@"Pinduoduo", @"https://mobile.yangkeduo.com", @"🛍", nil],
		[NSArray arrayWithObjects:@"Temu", @"https://www.temu.com", @"🧡", nil],
		[NSArray arrayWithObjects:@"Shein", @"https://www.shein.com", @"👗", nil],
		[NSArray arrayWithObjects:@"JD.com", @"https://www.jd.com", @"🐶", nil],
		[NSArray arrayWithObjects:@"Taobao", @"https://world.taobao.com", @"🛒", nil], nil];
	UIScrollView *row = [[UIScrollView alloc] initWithFrame:CGRectMake(0, y, W, 100)];
	row.showsHorizontalScrollIndicator = NO;
	CGFloat x = 12;
	for (NSUInteger i = 0; i < shops.count; i++) {
		NSArray *sh = [shops objectAtIndex:i];
		UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
		b.frame = CGRectMake(x, 0, 72, 72);
		[b setBackgroundImage:[JPStyle glossImage:(i % 2 ? JPGlossOrange : JPGlossRed) height:72 radius:16 pressed:NO] forState:UIControlStateNormal];
		[b setTitle:[sh objectAtIndex:2] forState:UIControlStateNormal];
		b.titleLabel.font = [UIFont systemFontOfSize:34];
		b.tag = (NSInteger)i;
		[b addTarget:self action:@selector(openShop:) forControlEvents:UIControlEventTouchUpInside];
		[row addSubview:b];
		UILabel *l = JPLabel(CGRectMake(x - 6, 76, 84, 20), JPBold(13), JPTextColor());
		l.text = [sh objectAtIndex:0];
		l.textAlignment = NSTextAlignmentCenter;
		[row addSubview:l];
		x += 84;
	}
	row.contentSize = CGSizeMake(x + 4, 100);
	objc_setAssociatedObject(self, "shops", shops, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	[_scroll addSubview:row];
	y += 110;

	UIButton *invite = JPButton(JPT(@"invite"), JPGlossOrange, 64, self, @selector(invite));
	invite.frame = CGRectMake(10, y, W - 20, 64);
	invite.titleLabel.font = JPBold(18);
	invite.titleLabel.numberOfLines = 2;
	[_scroll addSubview:invite];
	y += 78;
	UIButton *tut = JPButton(JPT(@"tutorials"), JPGlossGreen, 52, self, @selector(tutorials));
	tut.frame = CGRectMake(10, y, W - 20, 52);
	[_scroll addSubview:tut];
	y += 66;
	_scroll.contentSize = CGSizeMake(W, y + 20);
}

- (void)copyAll {
	JPAccount *a = [JPAccount shared];
	NSString *all = [NSString stringWithFormat:@"%@\n%@\n%@", [a clientID] ?: @"", [a warehousePhone] ?: @"", [a warehouseAddress] ?: @""];
	[UIPasteboard generalPasteboard].string = all;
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
	JPPush([[JPServerListController alloc] initWithTitle:JPT(@"inviteFriend") path:@"service/client/referral-bonus" body:[NSDictionary dictionary]]);
}

- (void)tutorials {
	JPPush([[JPServerListController alloc] initWithTitle:JPT(@"tutorials") path:@"service/public/app_article_list" body:[NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithInt:0], @"start", [NSNumber numberWithInt:30], @"length", nil]]);
}

@end

#pragma mark - Developer socials

@interface JPSocialTarget : NSObject
@property (nonatomic, weak) UIViewController *host;
- (void)tap:(UIButton *)b;
@end

static NSArray *JPDevSocials(void) {
	return [NSArray arrayWithObjects:
		[NSArray arrayWithObjects:@"TikTok", @"@iphone.4s67", @"https://www.tiktok.com/@iphone.4s67", @"🎵", nil],
		[NSArray arrayWithObjects:@"YouTube", @"@iPhone4S.67", @"https://www.youtube.com/@iPhone4S.67", @"▶️", nil],
		[NSArray arrayWithObjects:@"Telegram", @"@iphone4s_67", @"https://t.me/iphone4s_67", @"✈️", nil], nil];
}

@implementation JPSocialTarget
- (void)tap:(UIButton *)b {
	NSArray *s = [JPDevSocials() objectAtIndex:(NSUInteger)b.tag];
	NSString *url = [s objectAtIndex:2];
	JPToast(self.host.view, JPT(@"developer"), [NSString stringWithFormat:@"%@ %@", [s objectAtIndex:0], [s objectAtIndex:1]], ^{ JPOpenURL(url); });
}
@end

UIView *JPDeveloperSocialView(UIViewController *host, CGFloat width) {
	UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 120)];
	UILabel *t = JPLabel(CGRectMake(16, 0, width - 32, 24), JPBold(14), JPSubTextColor());
	t.text = [JPT(@"devSocial") uppercaseString];
	[v addSubview:t];
	JPCardView *card = [[JPCardView alloc] initWithFrame:CGRectMake(10, 28, width - 20, 88)];
	card.autoresizingMask = UIViewAutoresizingFlexibleWidth;
	JPSocialTarget *target = [[JPSocialTarget alloc] init];
	target.host = host;
	objc_setAssociatedObject(v, "target", target, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	NSArray *s = JPDevSocials();
	CGFloat slot = (width - 20) / s.count;
	JPGloss glosses[3] = {JPGlossDark, JPGlossRed, JPGlossBlue};
	for (NSUInteger i = 0; i < s.count; i++) {
		UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
		b.frame = CGRectMake(i * slot + (slot - 64) / 2, 12, 64, 64);
		[b setBackgroundImage:[JPStyle glossImage:glosses[i] height:64 radius:14 pressed:NO] forState:UIControlStateNormal];
		[b setTitle:[[s objectAtIndex:i] objectAtIndex:3] forState:UIControlStateNormal];
		b.titleLabel.font = [UIFont systemFontOfSize:30];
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
}

- (void)loadView {
	[super loadView];
	_menu = [[JPMenuView alloc] initWithFrame:self.body.bounds];
	_menu.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	_menu.contentInset = UIEdgeInsetsMake(0, 0, 24, 0);
	[self.body addSubview:_menu];
	_lang = JPButton(@"EN", JPGlossBlue, 32, self, @selector(pickLanguage));
	_lang.frame = CGRectMake(0, 0, 48, 32);
	self.navBar.leftView = _lang;
	UIButton *gear = JPButton(@"⚙", JPGlossBlue, 32, self, @selector(openSettings));
	gear.titleLabel.font = [UIFont systemFontOfSize:20];
	gear.frame = CGRectMake(0, 0, 48, 32);
	self.navBar.rightView = gear;
	[self reloadTexts];
}

- (void)viewDidLoad {
	[super viewDidLoad];
	__weak JPProfileController *weakSelf = self;
	[[JPAccount shared] load:^{ [weakSelf reloadTexts]; }];
}

- (void)pickLanguage {
	NSArray *codes = [JPLanguage codes];
	NSMutableArray *names = [NSMutableArray array], *flags = [NSMutableArray array];
	for (NSString *c in codes) {
		[names addObject:[JPLanguage nameFor:c]];
		[flags addObject:[JPLanguage flagFor:c]];
	}
	JPShowPicker(self.view.window, JPT(@"chooseLang"), names, flags, (NSInteger)[codes indexOfObject:[JPLanguage current]], ^(NSInteger i) {
		[JPLanguage setCurrent:[codes objectAtIndex:(NSUInteger)i]];
	});
}

- (void)openSettings {
	JPPush([[JPSettingsController alloc] init]);
}

- (void)reloadTexts {
	JPAccount *acc = [JPAccount shared];
	NSString *cid = [acc clientID] ?: JPT(@"tab.profile");
	NSString *ph = [acc phone];
	self.title = ph ? [NSString stringWithFormat:@"%@  %@", cid, ph] : cid;
	self.navBar.titleLabel.font = JPBold(ph ? 15 : 20);
	[_lang setTitle:[[JPLanguage current] uppercaseString] forState:UIControlStateNormal];
	CGFloat W = self.body.bounds.size.width;

	// Wallet / Bonuses tiles.
	UIView *tiles = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, 96)];
	NSArray *tt = [NSArray arrayWithObjects:JPT(@"wallet"), JPT(@"bonuses"), nil];
	NSArray *tv = [NSArray arrayWithObjects:[NSString stringWithFormat:@"$%@", [acc wallet]], [NSString stringWithFormat:@"%@ Б", [acc bonuses]], nil];
	for (int i = 0; i < 2; i++) {
		CGFloat tw = floor((W - 30) / 2);
		UIImageView *bg = [[UIImageView alloc] initWithImage:[JPStyle glossImage:i ? JPGlossDark : JPGlossBlue height:92 radius:12 pressed:NO]];
		bg.frame = CGRectMake(10 + i * (tw + 10), 0, tw, 92);
		if (i == 1) bg.image = [JPStyle glossImage:JPGlossRed height:92 radius:12 pressed:NO];
		UILabel *a = JPLabel(CGRectMake(12, 10, tw - 24, 22), JPBold(17), [UIColor whiteColor]);
		a.text = [NSString stringWithFormat:@"%@ %@", i ? @"🎁" : @"💼", [tt objectAtIndex:i]];
		[bg addSubview:a];
		UILabel *b = JPLabel(CGRectMake(12, 38, tw - 24, 34), JPBold(28), [UIColor whiteColor]);
		b.text = [tv objectAtIndex:i];
		b.adjustsFontSizeToFitWidth = YES;
		[bg addSubview:b];
		[tiles addSubview:bg];
	}
	_menu.headerView = tiles;

	void (^soon)(void) = ^{ JPAlert(nil, JPT(@"soon")); };
	JPRow *personal = [JPRow icon:@"user" title:JPT(@"personal") action:nil];
	personal.subtitle = JPT(@"personalOK");
	personal.value = @"✓";
	NSArray *a = [NSArray arrayWithObjects:[JPRow icon:@"pin" title:JPT(@"myAddress") action:soon], [JPRow icon:@"heart" title:JPT(@"collection") action:soon], nil];
	NSArray *b = [NSArray arrayWithObjects:
		[JPRow icon:@"friends" title:JPT(@"inviteFriend") action:^{
			JPPush([[JPServerListController alloc] initWithTitle:JPT(@"inviteFriend") path:@"service/client/referral-bonus" body:[NSDictionary dictionary]]);
		}],
		[JPRow icon:@"gift" title:JPT(@"promo") action:soon], nil];
	NSArray *c = [NSArray arrayWithObjects:
		[JPRow icon:@"dollar" title:JPT(@"tariffs") action:^{
			JPPush([[JPServerListController alloc] initWithTitle:JPT(@"tariffs") path:@"service/public/tariff/region-prices" body:[NSDictionary dictionary]]);
		}],
		[JPRow icon:@"book" title:JPT(@"lessons") action:^{
			JPPush([[JPServerListController alloc] initWithTitle:JPT(@"lessons") path:@"service/public/app_article_list" body:[NSDictionary dictionary]]);
		}],
		[JPRow icon:@"faq" title:JPT(@"faq") action:^{
			JPPush([[JPServerListController alloc] initWithTitle:JPT(@"faq") path:@"service/public/faq/category_list" body:[NSDictionary dictionary]]);
		}], nil];
	_menu.sections = [NSArray arrayWithObjects:[NSArray arrayWithObject:personal], a, b, c, nil];
	_menu.footerView = JPDeveloperSocialView(self, W);
}

@end

#pragma mark - Settings

@implementation JPSettingsController

- (void)loadView {
	[super loadView];
	self.title = JPT(@"settings");
	JPMenuView *menu = [[JPMenuView alloc] initWithFrame:self.body.bounds];
	menu.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	menu.tag = 9;
	[self.body addSubview:menu];
	[self reloadTexts];
}

- (void)reloadTexts {
	self.title = JPT(@"settings");
	JPMenuView *menu = (JPMenuView *)[self.body viewWithTag:9];
	void (^soon)(void) = ^{ JPAlert(nil, JPT(@"soon")); };
	__weak JPSettingsController *weakSelf = self;
	UISwitch *night = [[UISwitch alloc] init];
	night.on = JPNightMode();
	[night addTarget:self action:@selector(nightChanged:) forControlEvents:UIControlEventValueChanged];
	JPRow *nightRow = [JPRow icon:@"moon" title:JPT(@"night") action:nil];
	nightRow.accessory = night;
	JPRow *lang = [JPRow icon:@"globe" title:JPT(@"selectLanguage") action:^{ [weakSelf pickLanguage]; }];
	lang.value = [[JPLanguage current] uppercaseString];
	JPRow *logout = [JPRow icon:@"logout" title:JPT(@"logout") action:^{ [weakSelf askLogout]; }];
	logout.destructive = YES;
	menu.sections = [NSArray arrayWithObjects:
		[NSArray arrayWithObjects:
			[JPRow icon:@"user" title:JPT(@"changeAccount") action:^{ [weakSelf askLogout]; }],
			[JPRow icon:@"branch" title:JPT(@"openBranch") action:soon],
			[JPRow icon:@"prohibited" title:JPT(@"prohibited") action:soon], nil],
		[NSArray arrayWithObjects:
			[JPRow icon:@"phone" title:JPT(@"contacts") action:^{ JPPush([[JPContactsController alloc] init]); }],
			[JPRow icon:@"key" title:JPT(@"changePassword") action:soon],
			[JPRow icon:@"info" title:JPT(@"about") action:^{ [weakSelf about]; }],
			nightRow, lang, nil],
		[NSArray arrayWithObject:logout], nil];
}

- (void)nightChanged:(UISwitch *)s {
	JPSetNightMode(s.on);
}

- (void)pickLanguage {
	NSArray *codes = [JPLanguage codes];
	NSMutableArray *names = [NSMutableArray array], *flags = [NSMutableArray array];
	for (NSString *c in codes) {
		[names addObject:[JPLanguage nameFor:c]];
		[flags addObject:[JPLanguage flagFor:c]];
	}
	JPShowPicker(self.view, JPT(@"chooseLang"), names, flags, (NSInteger)[codes indexOfObject:[JPLanguage current]], ^(NSInteger i) {
		[JPLanguage setCurrent:[codes objectAtIndex:(NSUInteger)i]];
	});
}

- (void)about {
	NSDate *exp = [[JPAPI shared] tokenExpiry];
	NSString *text = JPT(@"aboutText");
	if (exp) {
		NSDateFormatter *f = [[NSDateFormatter alloc] init];
		f.dateFormat = @"dd.MM.yyyy HH:mm";
		text = [text stringByAppendingFormat:@"\n\n%@: %@", JPT(@"tokenExp"), [f stringFromDate:exp]];
	}
	JPAlert(@"Jana 4S 0.1.0", text);
}

- (void)askLogout {
	UIAlertView *a = [[UIAlertView alloc] initWithTitle:nil message:JPT(@"logoutConfirm") delegate:self cancelButtonTitle:JPT(@"cancel") otherButtonTitles:JPT(@"logout"), nil];
	[a show];
}

- (void)alertView:(UIAlertView *)alertView didDismissWithButtonIndex:(NSInteger)idx {
	if (idx == alertView.cancelButtonIndex) return;
	[[JPAPI shared] post:@"service/client/v1/auth/logout" body:[NSDictionary dictionary] completion:nil];
	[[JPAPI shared] logout];
	[[NSNotificationCenter defaultCenter] postNotificationName:JPAuthExpiredNotification object:nil];
}

@end

#pragma mark - Contacts

@implementation JPContactsController

- (void)loadView {
	[super loadView];
	self.title = JPT(@"contacts");
	JPMenuView *menu = [[JPMenuView alloc] initWithFrame:self.body.bounds];
	menu.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	[self.body addSubview:menu];
	JPRow *addr = [JPRow icon:@"pin" title:@"Қалқаман-2 шағын ауданы, Қарақұлова көш., 40 үй, 4 этаж" action:nil];
	addr.subtitle = JPT(@"address");
	JPRow *mail = [JPRow icon:@"mail" title:@"info@janapost.kz" action:^{ JPOpenURL(@"mailto:info@janapost.kz"); }];
	mail.subtitle = JPT(@"email");
	mail.chevron = NO;
	JPRow *fb = [JPRow icon:@"mail" title:@"feedback@janapost.kz" action:^{ JPOpenURL(@"mailto:feedback@janapost.kz"); }];
	fb.subtitle = JPT(@"feedback");
	fb.chevron = NO;
	JPRow *call = [JPRow icon:@"phone" title:@"+7 777 027 53 40" action:^{ JPOpenURL(@"tel:+77770275340"); }];
	call.subtitle = JPT(@"callUs");
	call.chevron = NO;
	menu.sections = [NSArray arrayWithObject:[NSArray arrayWithObjects:addr, mail, fb, call, nil]];
	menu.footerView = JPDeveloperSocialView(self, self.body.bounds.size.width);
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
	NSDictionary *page = [NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithInt:0], @"start", [NSNumber numberWithInt:30], @"length", nil];
	JPRow *(^cat)(NSString *, NSString *, NSString *) = ^JPRow *(NSString *icon, NSString *key, NSString *type) {
		NSMutableDictionary *body = [page mutableCopy];
		if (type) [body setObject:type forKey:@"type"];
		JPRow *r = [JPRow icon:icon title:JPT(key) action:^{
			JPPush([[JPServerListController alloc] initWithTitle:JPT(key) path:@"service/public/app_article_list" body:body]);
		}];
		return r;
	};
	JPRow *support = [JPRow icon:@"support" title:JPT(@"support") action:^{ JPOpenURL(@"tel:+77770275340"); }];
	support.subtitle = JPT(@"supportSub");
	menu.sections = [NSArray arrayWithObjects:[NSArray arrayWithObject:support],
		[NSArray arrayWithObjects:cat(@"news", @"news", @"NEWS"), cat(@"box", @"orderStatus", @"ORDER"), cat(@"rate", @"rate", @"RATE"),
			cat(@"wallet", @"wallet", @"WALLET"), cat(@"promo", @"promotions", @"PROMOTION"), nil], nil];
}

@end

#pragma mark - Server list

@implementation JPServerListController {
	NSString *_path;
	NSDictionary *_bodyJSON;
	JPMenuView *_menu;
}

- (instancetype)initWithTitle:(NSString *)title path:(NSString *)path body:(NSDictionary *)body {
	if ((self = [super initWithNibName:nil bundle:nil])) {
		self.title = title;
		_path = [path copy];
		_bodyJSON = body;
	}
	return self;
}

- (void)loadView {
	[super loadView];
	_menu = [[JPMenuView alloc] initWithFrame:self.body.bounds];
	_menu.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	[self.body addSubview:_menu];
	JPRow *loading = [JPRow icon:nil title:JPT(@"loading") action:nil];
	_menu.sections = [NSArray arrayWithObject:[NSArray arrayWithObject:loading]];
}

- (void)viewDidLoad {
	[super viewDidLoad];
	__weak JPServerListController *weakSelf = self;
	[[JPAPI shared] post:_path body:_bodyJSON completion:^(JPResponse *r) {
		[weakSelf show:r];
	}];
}

- (void)show:(JPResponse *)r {
	id rows = JPFind(r.json, [NSArray arrayWithObjects:@"rows", @"list", @"records", @"items", nil]);
	if (![rows isKindOfClass:[NSArray class]] && [r.data isKindOfClass:[NSArray class]]) rows = r.data;
	NSMutableArray *items = [NSMutableArray array];
	for (id it in [rows isKindOfClass:[NSArray class]] ? rows : nil) {
		NSString *title = JPStr(it, @"title") ?: JPStr(it, @"name") ?: JPStr(it, @"categoryName") ?: JPStr(it, @"question") ?: JPStr(it, @"regionName");
		if (!title) continue;
		JPRow *row = [JPRow icon:nil title:title action:nil];
		row.subtitle = JPStr(it, @"subTitle") ?: JPStr(it, @"summary") ?: JPStr(it, @"price") ?: JPFormatDate(JPNum(it, @"createTime"), YES);
		NSString *url = JPStr(it, @"url") ?: JPStr(it, @"link") ?: JPStr(it, @"videoUrl") ?: JPStr(it, @"jumpUrl");
		if (url) {
			row.action = ^{ JPOpenURL(url); };
			row.chevron = YES;
		}
		[items addObject:row];
	}
	if (items.count) {
		_menu.sections = [NSArray arrayWithObject:items];
		return;
	}
	// Unknown shape (or error): show what the server said.
	UITextView *tv = [[UITextView alloc] initWithFrame:CGRectMake(0, 0, self.body.bounds.size.width - 20, 300)];
	tv.editable = NO;
	tv.font = [UIFont fontWithName:@"Courier" size:11];
	tv.text = r.ok ? (r.raw ?: @"") : [NSString stringWithFormat:@"%@\n\n%@", r.message, [JPAPI shared].lastRaw ?: @""];
	tv.layer.cornerRadius = 8;
	_menu.sections = [NSArray arrayWithObject:tv];
}

@end

#pragma mark - Pickup (map)

@interface JPBranchPin : NSObject <MKAnnotation>
@property (nonatomic, assign) CLLocationCoordinate2D coordinate;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, strong) NSDictionary *info;
@end

@implementation JPBranchPin
@end

@implementation JPPickupController {
	MKMapView *_map;
	JPCardView *_card;
	UILabel *_addr, *_code, *_hours, *_phone, *_dist;
	JPBranchPin *_selected;
}

- (instancetype)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
	if ((self = [super initWithNibName:n bundle:b])) self.title = JPT(@"tab.pickup");
	return self;
}

- (void)loadView {
	[super loadView];
	CGFloat W = self.body.bounds.size.width, H = self.body.bounds.size.height;
	_map = [[MKMapView alloc] initWithFrame:self.body.bounds];
	_map.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	_map.delegate = self;
	_map.showsUserLocation = YES;
	// Aktau by default.
	_map.region = MKCoordinateRegionMake(CLLocationCoordinate2DMake(43.65, 51.17), MKCoordinateSpanMake(0.12, 0.12));
	[self.body addSubview:_map];
	_card = [[JPCardView alloc] initWithFrame:CGRectMake(8, H, W - 16, 236)];
	_card.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
	CGFloat cw = _card.bounds.size.width;
	UILabel *t = JPLabel(CGRectMake(14, 10, cw - 28, 28), JPBold(24), JPTextColor());
	t.text = JPT(@"branch");
	[_card addSubview:t];
	_addr = JPLabel(CGRectMake(14, 44, cw - 28, 22), JPBold(17), JPTextColor());
	_code = JPLabel(CGRectMake(14, 66, cw - 28, 18), JPFont(14), JPSubTextColor());
	_hours = JPLabel(CGRectMake(14, 90, cw - 28, 20), JPFont(16), JPTextColor());
	_phone = JPLabel(CGRectMake(14, 114, cw - 120, 20), JPFont(16), JPTextColor());
	_dist = JPLabel(CGRectMake(14, 138, cw - 140, 20), JPFont(16), JPTextColor());
	for (UILabel *l in [NSArray arrayWithObjects:_addr, _code, _hours, _phone, _dist, nil]) [_card addSubview:l];
	UIButton *call = JPButton(@"📞", JPGlossGreen, 32, self, @selector(call));
	call.frame = CGRectMake(cw - 60, 108, 48, 32);
	[_card addSubview:call];
	UIButton *route = JPButton(JPT(@"route"), JPGlossBlue, 32, self, @selector(route));
	route.frame = CGRectMake(cw - 120, 144, 108, 32);
	[_card addSubview:route];
	UIButton *select = JPButton(JPT(@"select"), JPGlossGreen, 44, self, @selector(selectBranch));
	select.frame = CGRectMake(10, 184, cw - 20, 44);
	[_card addSubview:select];
	[self.body addSubview:_card];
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
		double lat = JPCoord(json, [NSArray arrayWithObjects:@"latitude", @"lat", @"y", nil]);
		double lng = JPCoord(json, [NSArray arrayWithObjects:@"longitude", @"lng", @"lon", @"x", nil]);
		if (lat != 0 && lng != 0 && fabs(lat) <= 90 && fabs(lng) <= 180) {
			JPBranchPin *p = [[JPBranchPin alloc] init];
			p.coordinate = CLLocationCoordinate2DMake(lat, lng);
			NSString *code = JPStr(json, @"stationCode") ?: JPStr(json, @"code") ?: JPStr(json, @"branchCode");
			NSString *addr = JPStr(json, @"address") ?: JPStr(json, @"branchAddress") ?: JPStr(json, @"name") ?: @"";
			p.title = code ? [NSString stringWithFormat:@"%@ · %@", code, addr] : addr;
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
	[_map addAnnotations:pins];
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
	NSDictionary *d = _selected.info;
	_addr.text = JPStr(d, @"address") ?: JPStr(d, @"name") ?: _selected.title;
	_code.text = JPStr(d, @"stationCode") ?: JPStr(d, @"code") ?: @"";
	NSString *open = JPStr(d, @"workTime") ?: JPStr(d, @"businessHours") ?: JPStr(d, @"openTime");
	_hours.text = open ? [NSString stringWithFormat:@"🕒 %@", open] : @"";
	_phone.text = [NSString stringWithFormat:@"📞 %@", JPStr(d, @"phone") ?: JPStr(d, @"mobile") ?: @"—"];
	CLLocation *me = map.userLocation.location;
	if (me) {
		CLLocation *there = [[CLLocation alloc] initWithLatitude:_selected.coordinate.latitude longitude:_selected.coordinate.longitude];
		_dist.text = [NSString stringWithFormat:@"%d %@", (int)[me distanceFromLocation:there], JPT(@"mAway")];
	} else {
		_dist.text = @"";
	}
	CGFloat H = self.body.bounds.size.height;
	[UIView animateWithDuration:0.25 animations:^{
		CGRect f = self->_card.frame;
		f.origin.y = H - f.size.height - 8;
		self->_card.frame = f;
	}];
}

- (void)call {
	NSString *ph = JPStr(_selected.info, @"phone") ?: JPStr(_selected.info, @"mobile");
	if (ph) JPOpenURL([@"tel:" stringByAppendingString:[[ph componentsSeparatedByCharactersInSet:[[NSCharacterSet characterSetWithCharactersInString:@"+0123456789"] invertedSet]] componentsJoinedByString:@""]]);
}

- (void)route {
	if (!_selected) return;
	CLLocationCoordinate2D c = _selected.coordinate;
	JPOpenURL([NSString stringWithFormat:@"http://maps.apple.com/?daddr=%f,%f", c.latitude, c.longitude]);
}

- (void)selectBranch {
	if (!_selected) return;
	JPToast(self.view, JPT(@"branch"), _selected.title, nil);
}

@end
