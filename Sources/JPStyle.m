#import "JPStyle.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

// Toast taps: the close block lives on the view itself.
@interface UIView (JPToast)
- (void)jp_closeFromShade:(UITapGestureRecognizer *)g;
- (void)jp_openFromCard:(UITapGestureRecognizer *)g;
@end

@implementation UIView (JPToast)
- (void)jp_closeFromShade:(UITapGestureRecognizer *)g {
	if ([g locationInView:self].y < 0) return;
	void (^b)(BOOL) = objc_getAssociatedObject(self, "close");
	if (b) b(NO);
}
- (void)jp_openFromCard:(UITapGestureRecognizer *)g {
	void (^b)(BOOL) = objc_getAssociatedObject(self, "close");
	if (b) b(YES);
}
@end

NSString *const JPStyleDidChangeNotification = @"JPStyleDidChange";

BOOL JPIsIOS7(void) {
	static BOOL v;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ v = [[[UIDevice currentDevice] systemVersion] compare:@"7.0" options:NSNumericSearch] != NSOrderedAscending; });
	return v;
}

CGFloat JPTopInset(void) { return JPIsIOS7() ? 20 : 0; }

static NSString *const kNightKey = @"jp.night";
BOOL JPNightMode(void) { return [[NSUserDefaults standardUserDefaults] boolForKey:kNightKey]; }
void JPSetNightMode(BOOL on) {
	[[NSUserDefaults standardUserDefaults] setBool:on forKey:kNightKey];
	[[NSNotificationCenter defaultCenter] postNotificationName:JPStyleDidChangeNotification object:nil];
}

UIColor *JPGreen(void) { return JPHex(0x1FA24C); }
UIColor *JPTextColor(void) { return JPNightMode() ? JPHex(0xEEEEEE) : JPHex(0x1C1C1C); }
UIColor *JPSubTextColor(void) { return JPNightMode() ? JPHex(0xA0A6AE) : JPHex(0x6D737B); }

UIFont *JPFont(CGFloat size) {
	return [UIFont fontWithName:@"HelveticaNeue" size:size] ?: [UIFont systemFontOfSize:size];
}
UIFont *JPBold(CGFloat size) {
	return [UIFont fontWithName:@"HelveticaNeue-Bold" size:size] ?: [UIFont boldSystemFontOfSize:size];
}

#pragma mark - Linen

// Woven-fabric texture: base colour, fine noise and faint threads (seeded, so stable).
static UIImage *JPLinen(CGFloat r, CGFloat g, CGFloat b) {
	CGFloat side = 96;
	UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), YES, 0);
	CGContextRef ctx = UIGraphicsGetCurrentContext();
	[[UIColor colorWithRed:r green:g blue:b alpha:1] setFill];
	CGContextFillRect(ctx, CGRectMake(0, 0, side, side));
	srand48(67);
	for (int y = 0; y < side; y++) {
		CGFloat a = 0.02 + drand48() * 0.05;
		[[UIColor colorWithWhite:(y % 2 ? 1 : 0) alpha:a] setFill];
		CGContextFillRect(ctx, CGRectMake(0, y, side, 1));
	}
	for (int x = 0; x < side; x += 2) {
		CGFloat a = 0.015 + drand48() * 0.04;
		[[UIColor colorWithWhite:(x % 4 ? 1 : 0) alpha:a] setFill];
		CGContextFillRect(ctx, CGRectMake(x, 0, 1, side));
	}
	for (int i = 0; i < 900; i++) {
		[[UIColor colorWithWhite:drand48() alpha:0.06] setFill];
		CGContextFillRect(ctx, CGRectMake(drand48() * side, drand48() * side, 1, 1));
	}
	UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
	UIGraphicsEndImageContext();
	return img;
}

UIColor *JPLinenLight(void) {
	static UIColor *c, *n;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		c = [UIColor colorWithPatternImage:JPLinen(0.86, 0.87, 0.89)];
		n = [UIColor colorWithPatternImage:JPLinen(0.20, 0.22, 0.25)];
	});
	return JPNightMode() ? n : c;
}

UIColor *JPLinenBlue(void) {
	static UIColor *c, *n;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		c = [UIColor colorWithPatternImage:JPLinen(0.70, 0.75, 0.81)];
		n = [UIColor colorWithPatternImage:JPLinen(0.17, 0.19, 0.23)];
	});
	return JPNightMode() ? n : c;
}

UIColor *JPLinenDark(void) {
	static UIColor *c;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ c = [UIColor colorWithPatternImage:JPLinen(0.33, 0.26, 0.22)]; });
	return c;
}

#pragma mark - Gradients

static void JPFillGradient(CGContextRef ctx, CGPathRef clip, CGRect r, NSArray *colors) {
	CGContextSaveGState(ctx);
	CGContextAddPath(ctx, clip);
	CGContextClip(ctx);
	NSMutableArray *cg = [NSMutableArray array];
	for (UIColor *c in colors) [cg addObject:(__bridge id)c.CGColor];
	CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
	CGGradientRef grad = CGGradientCreateWithColors(space, (__bridge CFArrayRef)cg, NULL);
	CGContextDrawLinearGradient(ctx, grad, CGPointMake(0, CGRectGetMinY(r)), CGPointMake(0, CGRectGetMaxY(r)), 0);
	CGGradientRelease(grad);
	CGColorSpaceRelease(space);
	CGContextRestoreGState(ctx);
}

static NSArray *JPGlossColors(JPGloss gloss, BOOL pressed) {
	unsigned top, bottom;
	switch (gloss) {
		case JPGlossGreen: top = 0x7EDB5A; bottom = 0x1C8F2A; break;
		case JPGlossBlue: top = 0x6FA8F0; bottom = 0x1D57B8; break;
		case JPGlossRed: top = 0xF06A6A; bottom = 0xB51C1C; break;
		case JPGlossOrange: top = 0xFFB347; bottom = 0xE06A00; break;
		case JPGlossDark: top = 0x5B6573; bottom = 0x2A313B; break;
		default: top = 0xFAFAFA; bottom = 0xC9CDD3; break;
	}
	if (pressed) {
		unsigned t = top;
		top = bottom;
		bottom = t;
	}
	return [NSArray arrayWithObjects:JPHex(top), JPHex(bottom), nil];
}

@implementation JPStyle

+ (UIImage *)glossImage:(JPGloss)gloss height:(CGFloat)h radius:(CGFloat)radius pressed:(BOOL)pressed {
	CGFloat w = radius * 2 + 4;
	CGRect r = CGRectMake(1, 1, w - 2, h - 3);
	UIGraphicsBeginImageContextWithOptions(CGSizeMake(w, h), NO, 0);
	CGContextRef ctx = UIGraphicsGetCurrentContext();
	// drop shadow line
	[[UIColor colorWithWhite:0 alpha:0.25] setFill];
	[[UIBezierPath bezierPathWithRoundedRect:CGRectOffset(r, 0, 1.5) cornerRadius:radius] fill];
	UIBezierPath *body = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:radius];
	JPFillGradient(ctx, body.CGPath, r, JPGlossColors(gloss, pressed));
	// glossy top highlight
	CGRect top = CGRectMake(r.origin.x + 1, r.origin.y + 1, r.size.width - 2, r.size.height * 0.5);
	UIBezierPath *hi = [UIBezierPath bezierPathWithRoundedRect:top cornerRadius:MAX(1, radius - 1)];
	JPFillGradient(ctx, hi.CGPath, top, [NSArray arrayWithObjects:[UIColor colorWithWhite:1 alpha:pressed ? 0.15 : 0.45], [UIColor colorWithWhite:1 alpha:0.05], nil]);
	// border
	[[UIColor colorWithWhite:0 alpha:gloss == JPGlossSilver ? 0.25 : 0.35] setStroke];
	body.lineWidth = 1;
	[body stroke];
	UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
	UIGraphicsEndImageContext();
	return [img resizableImageWithCapInsets:UIEdgeInsetsMake(h / 2 - 1, radius + 1, h / 2 - 1, radius + 1)];
}

+ (UIImage *)cardImage {
	BOOL night = JPNightMode();
	CGFloat rad = 10, side = 40;
	UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), NO, 0);
	CGContextRef ctx = UIGraphicsGetCurrentContext();
	CGRect r = CGRectMake(1, 1, side - 2, side - 4);
	CGContextSetShadowWithColor(ctx, CGSizeMake(0, 1.5), 2, [UIColor colorWithWhite:0 alpha:0.30].CGColor);
	[[UIColor whiteColor] setFill];
	[[UIBezierPath bezierPathWithRoundedRect:r cornerRadius:rad] fill];
	CGContextSetShadowWithColor(ctx, CGSizeZero, 0, NULL);
	UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:rad];
	NSArray *cols = night ? [NSArray arrayWithObjects:JPHex(0x3A4048), JPHex(0x2C3138), nil]
	                      : [NSArray arrayWithObjects:JPHex(0xFFFFFF), JPHex(0xECEEF1), nil];
	JPFillGradient(ctx, p.CGPath, r, cols);
	[(night ? JPHex(0x1A1D21) : JPHex(0xA9AFB7)) setStroke];
	p.lineWidth = 1;
	[p stroke];
	UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
	UIGraphicsEndImageContext();
	return [img resizableImageWithCapInsets:UIEdgeInsetsMake(14, 14, 14, 14)];
}

+ (UIImage *)pill:(NSString *)text gloss:(JPGloss)gloss font:(UIFont *)font {
	CGSize ts = [text sizeWithFont:font];
	CGFloat h = ceil(ts.height + 8), w = ceil(ts.width + 20);
	UIGraphicsBeginImageContextWithOptions(CGSizeMake(w, h + 1), NO, 0);
	[[self glossImage:gloss height:h + 1 radius:h / 2 pressed:NO] drawInRect:CGRectMake(0, 0, w, h + 1)];
	CGContextRef ctx = UIGraphicsGetCurrentContext();
	CGContextSetShadowWithColor(ctx, CGSizeMake(0, -1), 0, [UIColor colorWithWhite:0 alpha:0.35].CGColor);
	[(gloss == JPGlossSilver ? JPHex(0x333333) : [UIColor whiteColor]) set];
	[text drawAtPoint:CGPointMake(10, 3.5) withFont:font];
	UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
	UIGraphicsEndImageContext();
	return img;
}

// Colourful icons: an iOS 6 emoji (Apple Color Emoji exists since iOS 5) on a
// glossy tile for the settings-style rows, or bare for the status list.
+ (UIImage *)icon:(NSString *)name size:(CGFloat)size {
	static NSCache *cache;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ cache = [[NSCache alloc] init]; });
	NSString *key = [NSString stringWithFormat:@"%@|%.0f", name, size];
	UIImage *hit = [cache objectForKey:key];
	if (hit) return hit;
	NSDictionary *map = [NSDictionary dictionaryWithObjectsAndKeys:
		@"⏰", @"clock", @"🏠", @"stock", @"🚗", @"wheel", @"📦", @"box", @"🚚", @"truck",
		@"🏢", @"building", @"🚶", @"courier", @"🎁", @"parcel", @"🔍", @"lost", @"📍", @"pin",
		@"💚", @"heart", @"👥", @"friends", @"🎁", @"gift", @"💲", @"dollar", @"📖", @"book",
		@"❓", @"faq", @"👤", @"user", @"🏠", @"branch", @"⛔", @"prohibited", @"📞", @"phone",
		@"🔑", @"key", @"ℹ️", @"info", @"🌙", @"moon", @"🌐", @"globe", @"🚪", @"logout",
		@"✉️", @"mail", @"💼", @"wallet", @"🎧", @"support", @"📰", @"news", @"👍", @"rate",
		@"🔥", @"promo", @"🎬", @"video", nil];
	NSString *emoji = [map objectForKey:name] ?: @"•";
	UIGraphicsBeginImageContextWithOptions(CGSizeMake(size, size), NO, 0);
	UIFont *f = [UIFont systemFontOfSize:size * 0.78];
	CGSize es = [emoji sizeWithFont:f];
	[emoji drawAtPoint:CGPointMake((size - es.width) / 2, (size - es.height) / 2) withFont:f];
	UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
	UIGraphicsEndImageContext();
	if (img) [cache setObject:img forKey:key];
	return img;
}

@end

UIButton *JPButton(NSString *title, JPGloss gloss, CGFloat height, id target, SEL action) {
	UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
	CGFloat radius = MIN(12, height / 2);
	[b setBackgroundImage:[JPStyle glossImage:gloss height:height radius:radius pressed:NO] forState:UIControlStateNormal];
	[b setBackgroundImage:[JPStyle glossImage:gloss height:height radius:radius pressed:YES] forState:UIControlStateHighlighted];
	[b setTitle:title forState:UIControlStateNormal];
	BOOL dark = gloss == JPGlossSilver;
	[b setTitleColor:dark ? JPHex(0x3A3F46) : [UIColor whiteColor] forState:UIControlStateNormal];
	[b setTitleShadowColor:dark ? [UIColor colorWithWhite:1 alpha:0.8] : [UIColor colorWithWhite:0 alpha:0.35] forState:UIControlStateNormal];
	b.titleLabel.shadowOffset = dark ? CGSizeMake(0, 1) : CGSizeMake(0, -1);
	b.titleLabel.font = JPBold(height >= 44 ? 21 : 15);
	b.frame = CGRectMake(0, 0, 100, height);
	if (target && action) [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
	return b;
}

#pragma mark - Nav bar

@implementation JPNavBar

+ (CGFloat)height {
	return 44 + JPTopInset();
}

- (instancetype)initWithTitle:(NSString *)title {
	if ((self = [super initWithFrame:CGRectMake(0, 0, 320, [JPNavBar height])])) {
		self.opaque = YES;
		self.contentMode = UIViewContentModeRedraw;
		self.autoresizingMask = UIViewAutoresizingFlexibleWidth;
		_titleLabel = [[UILabel alloc] init];
		_titleLabel.text = title;
		_titleLabel.font = JPBold(20);
		_titleLabel.textColor = [UIColor whiteColor];
		_titleLabel.shadowColor = [UIColor colorWithWhite:0 alpha:0.45];
		_titleLabel.shadowOffset = CGSizeMake(0, -1);
		_titleLabel.backgroundColor = [UIColor clearColor];
		_titleLabel.textAlignment = NSTextAlignmentCenter;
		_titleLabel.adjustsFontSizeToFitWidth = YES;
		[self addSubview:_titleLabel];
	}
	return self;
}

- (void)setLeftView:(UIView *)v {
	[_leftView removeFromSuperview];
	_leftView = v;
	if (v) [self addSubview:v];
	[self setNeedsLayout];
}

- (void)setRightView:(UIView *)v {
	[_rightView removeFromSuperview];
	_rightView = v;
	if (v) [self addSubview:v];
	[self setNeedsLayout];
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGFloat w = self.bounds.size.width, top = JPTopInset();
	CGFloat lw = _leftView.bounds.size.width, rw = _rightView.bounds.size.width;
	_leftView.frame = CGRectMake(6, top + floor((44 - _leftView.bounds.size.height) / 2), lw, _leftView.bounds.size.height);
	_rightView.frame = CGRectMake(w - 6 - rw, top + floor((44 - _rightView.bounds.size.height) / 2), rw, _rightView.bounds.size.height);
	CGFloat side = MAX(MAX(lw, rw) + 12, 60);
	_titleLabel.frame = CGRectMake(side, top, w - side * 2, 44);
}

- (void)drawRect:(CGRect)rect {
	CGContextRef ctx = UIGraphicsGetCurrentContext();
	CGRect r = self.bounds;
	UIBezierPath *all = [UIBezierPath bezierPathWithRect:r];
	NSArray *cols = JPNightMode() ? [NSArray arrayWithObjects:JPHex(0x3C4552), JPHex(0x1E242C), nil]
	                              : [NSArray arrayWithObjects:JPHex(0x9BB0C7), JPHex(0x5B7593), JPHex(0x48627F), nil];
	JPFillGradient(ctx, all.CGPath, r, cols);
	[[UIColor colorWithWhite:1 alpha:0.35] setFill];
	CGContextFillRect(ctx, CGRectMake(0, JPTopInset(), r.size.width, 1));
	[[UIColor colorWithWhite:0 alpha:0.55] setFill];
	CGContextFillRect(ctx, CGRectMake(0, r.size.height - 1, r.size.width, 1));
}

@end

// Classic iOS 6 back button: chevron-shaped glossy body.
UIButton *JPBackButton(NSString *title, id target, SEL action) {
	UIFont *f = JPBold(13);
	CGSize ts = [title sizeWithFont:f];
	CGFloat h = 31, w = ceil(ts.width) + 26;
	UIGraphicsBeginImageContextWithOptions(CGSizeMake(w, h), NO, 0);
	CGContextRef ctx = UIGraphicsGetCurrentContext();
	UIBezierPath *p = [UIBezierPath bezierPath];
	CGFloat r = 5;
	[p moveToPoint:CGPointMake(1, h / 2)];
	[p addLineToPoint:CGPointMake(12, 1.5)];
	[p addLineToPoint:CGPointMake(w - 1 - r, 1.5)];
	[p addQuadCurveToPoint:CGPointMake(w - 1, 1.5 + r) controlPoint:CGPointMake(w - 1, 1.5)];
	[p addLineToPoint:CGPointMake(w - 1, h - 2.5 - r)];
	[p addQuadCurveToPoint:CGPointMake(w - 1 - r, h - 2.5) controlPoint:CGPointMake(w - 1, h - 2.5)];
	[p addLineToPoint:CGPointMake(12, h - 2.5)];
	[p closePath];
	JPFillGradient(ctx, p.CGPath, CGRectMake(0, 0, w, h), [NSArray arrayWithObjects:JPHex(0x7F98B5), JPHex(0x3D5878), nil]);
	[[UIColor colorWithWhite:0 alpha:0.55] setStroke];
	p.lineWidth = 1;
	[p stroke];
	CGContextSetShadowWithColor(ctx, CGSizeMake(0, -1), 0, [UIColor colorWithWhite:0 alpha:0.45].CGColor);
	[[UIColor whiteColor] set];
	[title drawAtPoint:CGPointMake(16, floor((h - 1 - ts.height) / 2)) withFont:f];
	UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
	UIGraphicsEndImageContext();
	UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
	[b setImage:img forState:UIControlStateNormal];
	b.frame = CGRectMake(0, 0, w, h);
	[b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
	return b;
}

@implementation JPCardView

- (instancetype)initWithFrame:(CGRect)frame {
	if ((self = [super initWithFrame:frame])) {
		UIImageView *bg = [[UIImageView alloc] initWithImage:[JPStyle cardImage]];
		bg.frame = self.bounds;
		bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
		[self addSubview:bg];
		self.backgroundColor = [UIColor clearColor];
	}
	return self;
}

@end

void JPToast(UIView *host, NSString *title, NSString *text, void (^tapped)(void)) {
	UIView *shade = [[UIView alloc] initWithFrame:host.bounds];
	shade.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
	shade.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	CGFloat w = MIN(280, host.bounds.size.width - 40);
	JPCardView *card = [[JPCardView alloc] initWithFrame:CGRectMake(floor((host.bounds.size.width - w) / 2), floor(host.bounds.size.height / 2) - 60, w, 112)];
	card.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
	UILabel *t = [[UILabel alloc] initWithFrame:CGRectMake(14, 14, w - 28, 22)];
	t.text = title;
	t.font = JPBold(17);
	t.textColor = JPTextColor();
	t.backgroundColor = [UIColor clearColor];
	t.textAlignment = NSTextAlignmentCenter;
	[card addSubview:t];
	UILabel *m = [[UILabel alloc] initWithFrame:CGRectMake(14, 40, w - 28, 22)];
	m.text = text;
	m.font = JPFont(16);
	m.textColor = JPHex(0x1D57B8);
	m.backgroundColor = [UIColor clearColor];
	m.textAlignment = NSTextAlignmentCenter;
	m.adjustsFontSizeToFitWidth = YES;
	[card addSubview:m];
	UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(14, 70, w - 28, 26)];
	hint.text = tapped ? @"➜" : @"";
	hint.font = JPBold(18);
	hint.textColor = JPGreen();
	hint.backgroundColor = [UIColor clearColor];
	hint.textAlignment = NSTextAlignmentCenter;
	[card addSubview:hint];
	[shade addSubview:card];
	[host addSubview:shade];
	__block BOOL done = NO;
	void (^close)(BOOL) = ^(BOOL open) {
		if (done) return;
		done = YES;
		[UIView animateWithDuration:0.2 animations:^{ shade.alpha = 0; } completion:^(BOOL f) { [shade removeFromSuperview]; }];
		if (open && tapped) tapped();
	};
	UITapGestureRecognizer *tapShade = [[UITapGestureRecognizer alloc] init];
	[shade addGestureRecognizer:tapShade];
	objc_setAssociatedObject(shade, "close", close, OBJC_ASSOCIATION_COPY_NONATOMIC);
	[tapShade addTarget:shade action:@selector(jp_closeFromShade:)];
	UITapGestureRecognizer *tapCard = [[UITapGestureRecognizer alloc] init];
	[card addGestureRecognizer:tapCard];
	objc_setAssociatedObject(card, "close", close, OBJC_ASSOCIATION_COPY_NONATOMIC);
	[tapCard addTarget:card action:@selector(jp_openFromCard:)];
	shade.alpha = 0;
	[UIView animateWithDuration:0.2 animations:^{ shade.alpha = 1; }];
}
