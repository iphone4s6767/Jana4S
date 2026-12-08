#import "JPUI.h"
#import "JPStrings.h"
#import <objc/runtime.h>

void JPPush(UIViewController *vc) {
	UIViewController *root = [[UIApplication sharedApplication] keyWindow].rootViewController;
	UINavigationController *nav = [root isKindOfClass:[UINavigationController class]] ? (UINavigationController *)root : root.navigationController;
	[nav pushViewController:vc animated:YES];
}

void JPAlert(NSString *title, NSString *message) {
	UIAlertView *a = [[UIAlertView alloc] initWithTitle:title message:message delegate:nil cancelButtonTitle:JPT(@"ok") otherButtonTitles:nil];
	[a show];
}

@interface JPAlertHandler : NSObject <UIAlertViewDelegate>
@property (nonatomic, copy) void (^handler)(NSInteger);
@end

@implementation JPAlertHandler
- (void)alertView:(UIAlertView *)a didDismissWithButtonIndex:(NSInteger)idx {
	if (self.handler) self.handler(idx);
	objc_setAssociatedObject(a, "jphandler", nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
@end

void JPAlertBlock(UIAlertView *alert, void (^handler)(NSInteger)) {
	JPAlertHandler *h = [[JPAlertHandler alloc] init];
	h.handler = handler;
	alert.delegate = h;
	objc_setAssociatedObject(alert, "jphandler", h, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

#pragma mark - Screen

@implementation JPScreen

- (instancetype)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
	if ((self = [super initWithNibName:n bundle:b])) {
		if ([self respondsToSelector:@selector(setAutomaticallyAdjustsScrollViewInsets:)]) self.automaticallyAdjustsScrollViewInsets = NO;
		NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
		[nc addObserver:self selector:@selector(reloadTexts) name:JPLanguageDidChangeNotification object:nil];
		[nc addObserver:self selector:@selector(styleChanged) name:JPStyleDidChangeNotification object:nil];
	}
	return self;
}

- (void)dealloc {
	[[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (UIColor *)backgroundColor {
	return JPLinenBlue();
}

- (void)goBack {
	[self.navigationController popViewControllerAnimated:YES];
}

- (void)loadView {
	CGRect screen = [[UIScreen mainScreen] bounds];
	if (!JPIsIOS7()) screen = [[UIScreen mainScreen] applicationFrame];
	UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, screen.size.width, screen.size.height)];
	v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	v.backgroundColor = [self backgroundColor];
	self.view = v;
	CGFloat top = 0;
	if (!_hidesNavBar) {
		_navBar = [[JPNavBar alloc] initWithTitle:self.title];
		_navBar.frame = CGRectMake(0, 0, v.bounds.size.width, [JPNavBar height]);
		NSArray *stack = self.navigationController.viewControllers;
		if (stack.count > 1 && self.parentViewController == self.navigationController && [stack objectAtIndex:0] != self) _navBar.leftView = JPBackButton(JPT(@"back"), self, @selector(goBack));
		top = _navBar.bounds.size.height;
	} else {
		top = JPTopInset();
	}
	_body = [[UIView alloc] initWithFrame:CGRectMake(0, top, v.bounds.size.width, v.bounds.size.height - top)];
	_body.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	_body.backgroundColor = [UIColor clearColor];
	[v addSubview:_body];
	if (_navBar) [v addSubview:_navBar];
}

- (void)setTitle:(NSString *)title {
	[super setTitle:title];
	_navBar.titleLabel.text = title;
}

- (void)reloadTexts {
}

- (void)styleChanged {
	self.view.backgroundColor = [self backgroundColor];
	[_navBar setNeedsDisplay];
	[self reloadTexts];
}

@end

#pragma mark - Menu

@implementation JPRow
+ (instancetype)icon:(NSString *)icon title:(NSString *)title action:(void (^)(void))action {
	JPRow *r = [[JPRow alloc] init];
	r.icon = icon;
	r.title = title;
	r.action = action;
	r.chevron = action != nil;
	return r;
}
@end

@interface JPRowControl : UIControl
@property (nonatomic, strong) JPRow *row;
@end

@implementation JPRowControl
- (void)setHighlighted:(BOOL)h {
	[super setHighlighted:h];
	self.backgroundColor = h && self.row.action ? [UIColor colorWithWhite:0 alpha:0.08] : [UIColor clearColor];
}
@end

static UIImage *JPChevron(void) {
	static UIImage *img;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		UIGraphicsBeginImageContextWithOptions(CGSizeMake(10, 15), NO, 0);
		UIBezierPath *p = [UIBezierPath bezierPath];
		[p moveToPoint:CGPointMake(2, 2)];
		[p addLineToPoint:CGPointMake(8, 7.5)];
		[p addLineToPoint:CGPointMake(2, 13)];
		p.lineWidth = 2.6;
		p.lineCapStyle = kCGLineCapRound;
		p.lineJoinStyle = kCGLineJoinRound;
		[JPHex(0x5C7FA6) setStroke];
		[p stroke];
		img = UIGraphicsGetImageFromCurrentImageContext();
		UIGraphicsEndImageContext();
	});
	return img;
}

@implementation JPMenuView {
	CGFloat _builtWidth;
}

- (instancetype)initWithFrame:(CGRect)frame {
	if ((self = [super initWithFrame:frame])) {
		self.alwaysBounceVertical = YES;
		self.backgroundColor = [UIColor clearColor];
	}
	return self;
}

- (void)setSections:(NSArray *)sections {
	_sections = [sections copy];
	[self rebuild];
}

- (void)setHeaderView:(UIView *)v {
	_headerView = v;
	[self rebuild];
}

- (void)setFooterView:(UIView *)v {
	_footerView = v;
	[self rebuild];
}

- (void)layoutSubviews {
	[super layoutSubviews];
	if (fabs(self.bounds.size.width - _builtWidth) > 0.5) [self rebuild];
}

- (void)rebuild {
	for (UIView *v in [self.subviews copy]) if (v != _headerView && v != _footerView && ![v isKindOfClass:[UIImageView class]]) [v removeFromSuperview];
	CGFloat W = self.bounds.size.width;
	_builtWidth = W;
	CGFloat y = 12;
	if (_headerView) {
		CGRect f = _headerView.frame;
		f.origin.y = y;
		f.size.width = W;
		_headerView.frame = f;
		if (!_headerView.superview) [self addSubview:_headerView];
		y += f.size.height + 10;
	}
	for (id section in _sections) {
		if ([section isKindOfClass:[UIView class]]) {
			UIView *v = section;
			CGRect f = v.frame;
			f.origin = CGPointMake(10, y);
			f.size.width = W - 20;
			v.frame = f;
			[self addSubview:v];
			y += f.size.height + 12;
			continue;
		}
		NSArray *rows = section;
		CGFloat rowH = 52;
		JPCardView *card = [[JPCardView alloc] initWithFrame:CGRectMake(10, y, W - 20, rowH * rows.count + 2)];
		for (NSUInteger i = 0; i < rows.count; i++) {
			JPRow *r = [rows objectAtIndex:i];
			JPRowControl *c = [[JPRowControl alloc] initWithFrame:CGRectMake(1, 1 + i * rowH, card.bounds.size.width - 2, rowH)];
			c.row = r;
			c.autoresizingMask = UIViewAutoresizingFlexibleWidth;
			[c addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
			CGFloat x = 12;
			if (r.icon) {
				UIImageView *iv = [[UIImageView alloc] initWithImage:[JPStyle icon:r.icon size:34]];
				iv.frame = CGRectMake(x, 9, 34, 34);
				[c addSubview:iv];
				x += 44;
			}
			CGFloat right = c.bounds.size.width - 10;
			if (r.chevron) {
				UIImageView *ch = [[UIImageView alloc] initWithImage:JPChevron()];
				ch.frame = CGRectMake(right - 10, 18, 10, 15);
				[c addSubview:ch];
				right -= 20;
			}
			if (r.accessory) {
				CGRect af = r.accessory.frame;
				af.origin = CGPointMake(right - af.size.width, floor((rowH - af.size.height) / 2));
				r.accessory.frame = af;
				[c addSubview:r.accessory];
				right -= af.size.width + 8;
			}
			if (r.badge) {
				UIImageView *b = [[UIImageView alloc] initWithImage:[JPStyle pill:r.badge gloss:JPGlossGreen font:JPBold(14)]];
				b.frame = CGRectMake(right - b.image.size.width, floor((rowH - b.image.size.height) / 2), b.image.size.width, b.image.size.height);
				[c addSubview:b];
				right -= b.image.size.width + 8;
			}
			if (r.value) {
				UILabel *v = [[UILabel alloc] initWithFrame:CGRectMake(right - 120, 0, 120, rowH)];
				v.text = r.value;
				v.font = JPFont(15);
				v.textColor = JPSubTextColor();
				v.backgroundColor = [UIColor clearColor];
				v.textAlignment = NSTextAlignmentRight;
				[c addSubview:v];
				right -= 126;
			}
			UILabel *t = [[UILabel alloc] initWithFrame:CGRectMake(x, r.subtitle ? 7 : 0, right - x, r.subtitle ? 22 : rowH)];
			t.text = r.title;
			t.font = JPBold(r.subtitle ? 17 : 18);
			t.textColor = r.destructive ? JPHex(0xC62828) : JPTextColor();
			t.backgroundColor = [UIColor clearColor];
			t.adjustsFontSizeToFitWidth = YES;
			[c addSubview:t];
			if (r.subtitle) {
				UILabel *s = [[UILabel alloc] initWithFrame:CGRectMake(x, 28, right - x, 18)];
				s.text = r.subtitle;
				s.font = JPFont(14);
				s.textColor = JPSubTextColor();
				s.backgroundColor = [UIColor clearColor];
				[c addSubview:s];
			}
			if (i + 1 < rows.count) {
				UIView *line = [[UIView alloc] initWithFrame:CGRectMake(0, rowH - 1, c.bounds.size.width, 1)];
				line.backgroundColor = JPNightMode() ? JPHex(0x23272C) : JPHex(0xC9CED5);
				line.autoresizingMask = UIViewAutoresizingFlexibleWidth;
				[c addSubview:line];
			}
			[card addSubview:c];
		}
		[self addSubview:card];
		y += card.bounds.size.height + 12;
	}
	if (_footerView) {
		CGRect f = _footerView.frame;
		f.origin.y = y;
		f.size.width = W;
		_footerView.frame = f;
		if (!_footerView.superview) [self addSubview:_footerView];
		y += f.size.height + 10;
	}
	self.contentSize = CGSizeMake(W, y + 8);
}

- (void)tapped:(JPRowControl *)c {
	if (c.row.action) c.row.action();
}

@end

#pragma mark - Bottom sheet picker

@interface JPPickerHandler : NSObject
@property (nonatomic, copy) void (^picked)(NSInteger);
@property (nonatomic, weak) UIView *shade;
@end

@implementation JPPickerHandler
- (void)close {
	UIView *shade = self.shade;
	UIView *sheet = [shade.subviews lastObject];
	[UIView animateWithDuration:0.25 animations:^{
		shade.backgroundColor = [UIColor clearColor];
		sheet.frame = CGRectOffset(sheet.frame, 0, sheet.bounds.size.height);
	} completion:^(BOOL f) { [shade removeFromSuperview]; }];
}
- (void)row:(UIControl *)c {
	if (self.picked) self.picked(c.tag);
	[self close];
}
- (void)shadeTap:(UITapGestureRecognizer *)g {
	UIView *sheet = [self.shade.subviews lastObject];
	if (!CGRectContainsPoint(sheet.frame, [g locationInView:self.shade])) [self close];
}
@end

void JPShowPicker(UIView *host, NSString *title, NSArray *titles, NSArray *icons, NSInteger selected, void (^picked)(NSInteger)) {
	UIView *shade = [[UIView alloc] initWithFrame:host.bounds];
	shade.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	shade.backgroundColor = [UIColor clearColor];
	JPPickerHandler *h = [[JPPickerHandler alloc] init];
	h.picked = picked;
	h.shade = shade;
	objc_setAssociatedObject(shade, "handler", h, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	CGFloat W = host.bounds.size.width, rowH = 48, headH = 50;
	CGFloat listH = MIN(rowH * titles.count + 2, host.bounds.size.height * 0.62);
	CGFloat H = headH + listH + 24;
	UIView *sheet = [[UIView alloc] initWithFrame:CGRectMake(0, host.bounds.size.height, W, H)];
	sheet.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
	sheet.backgroundColor = JPLinenBlue();
	JPNavBar *bar = [[JPNavBar alloc] initWithTitle:title];
	bar.frame = CGRectMake(0, -JPTopInset(), W, headH + JPTopInset());
	bar.titleLabel.font = JPBold(18);
	UIButton *x = JPButton(@"✕", JPGlossBlue, 32, h, @selector(close));
	x.frame = CGRectMake(0, 0, 40, 32);
	bar.rightView = x;
	UIView *barClip = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, headH)];
	barClip.clipsToBounds = YES;
	barClip.autoresizingMask = UIViewAutoresizingFlexibleWidth;
	[barClip addSubview:bar];
	[sheet addSubview:barClip];
	UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(10, headH + 10, W - 20, listH)];
	scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth;
	JPCardView *card = [[JPCardView alloc] initWithFrame:CGRectMake(0, 0, W - 20, rowH * titles.count + 2)];
	for (NSUInteger i = 0; i < titles.count; i++) {
		UIControl *c = [[UIControl alloc] initWithFrame:CGRectMake(1, 1 + i * rowH, W - 22, rowH)];
		c.tag = (NSInteger)i;
		[c addTarget:h action:@selector(row:) forControlEvents:UIControlEventTouchUpInside];
		UILabel *ic = [[UILabel alloc] initWithFrame:CGRectMake(10, 0, 36, rowH)];
		ic.text = i < icons.count ? [icons objectAtIndex:i] : @"";
		ic.font = [UIFont systemFontOfSize:26];
		ic.backgroundColor = [UIColor clearColor];
		[c addSubview:ic];
		UILabel *t = [[UILabel alloc] initWithFrame:CGRectMake(54, 0, W - 120, rowH)];
		t.text = [titles objectAtIndex:i];
		t.font = JPBold(19);
		t.textColor = JPTextColor();
		t.backgroundColor = [UIColor clearColor];
		[c addSubview:t];
		if ((NSInteger)i == selected) {
			UILabel *check = [[UILabel alloc] initWithFrame:CGRectMake(W - 60, 0, 30, rowH)];
			check.text = @"✓";
			check.font = JPBold(24);
			check.textColor = JPHex(0x2F5E9B);
			check.backgroundColor = [UIColor clearColor];
			[c addSubview:check];
		}
		if (i + 1 < titles.count) {
			UIView *line = [[UIView alloc] initWithFrame:CGRectMake(0, rowH - 1, W - 22, 1)];
			line.backgroundColor = JPHex(0xC9CED5);
			[c addSubview:line];
		}
		[card addSubview:c];
	}
	[scroll addSubview:card];
	scroll.contentSize = card.bounds.size;
	[sheet addSubview:scroll];
	[shade addSubview:sheet];
	UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:h action:@selector(shadeTap:)];
	tap.cancelsTouchesInView = NO;
	[shade addGestureRecognizer:tap];
	[host addSubview:shade];
	[UIView animateWithDuration:0.25 animations:^{
		shade.backgroundColor = [UIColor colorWithWhite:0 alpha:0.5];
		sheet.frame = CGRectMake(0, host.bounds.size.height - H, W, H);
	}];
}
