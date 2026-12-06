#import "JPTabController.h"
#import "JPStyle.h"
#import "JPStrings.h"

static const CGFloat kBarH = 56;

@interface JPTabBar : UIView
@property (nonatomic, assign) NSUInteger selected;
@property (nonatomic, copy) NSArray *titles;
@property (nonatomic, copy) void (^onSelect)(NSUInteger i);
@end

@implementation JPTabBar

- (instancetype)initWithFrame:(CGRect)frame {
	if ((self = [super initWithFrame:frame])) {
		self.backgroundColor = [UIColor clearColor];
		self.contentMode = UIViewContentModeRedraw;
	}
	return self;
}

- (void)setSelected:(NSUInteger)s {
	_selected = s;
	[self setNeedsDisplay];
}

static NSString *JPTabEmoji(NSUInteger i) {
	switch (i) {
		case 0: return @"🏠";
		case 1: return @"📦";
		case 3: return @"💬";
		case 4: return @"👤";
	}
	return @"";
}

- (void)drawRect:(CGRect)rect {
	CGContextRef ctx = UIGraphicsGetCurrentContext();
	CGFloat W = self.bounds.size.width, H = self.bounds.size.height, top = H - kBarH;
	CGRect bar = CGRectMake(0, top, W, kBarH);
	CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
	NSArray *cols = [NSArray arrayWithObjects:(__bridge id)JPHex(0x4A4F57).CGColor, (__bridge id)JPHex(0x1E2126).CGColor, (__bridge id)JPHex(0x0E0F11).CGColor, nil];
	CGGradientRef g = CGGradientCreateWithColors(space, (__bridge CFArrayRef)cols, NULL);
	CGContextSaveGState(ctx);
	CGContextClipToRect(ctx, bar);
	CGContextDrawLinearGradient(ctx, g, CGPointMake(0, top), CGPointMake(0, H), 0);
	CGContextRestoreGState(ctx);
	CGGradientRelease(g);
	[[UIColor colorWithWhite:1 alpha:0.18] setFill];
	CGContextFillRect(ctx, CGRectMake(0, top, W, 1));
	CGFloat slot = W / 5;
	for (NSUInteger i = 0; i < 5; i++) {
		CGRect cell = CGRectMake(i * slot, top, slot, kBarH);
		BOOL on = i == _selected;
		if (i == 2) continue;
		if (on) {
			// iOS 6 "selected" well with a blue glow.
			UIBezierPath *well = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(cell, 3, 3) cornerRadius:4];
			[[UIColor colorWithWhite:1 alpha:0.10] setFill];
			[well fill];
		}
		NSString *e = JPTabEmoji(i);
		UIFont *ef = [UIFont systemFontOfSize:24];
		CGSize es = [e sizeWithFont:ef];
		CGContextSaveGState(ctx);
		if (on) CGContextSetShadowWithColor(ctx, CGSizeZero, 8, JPHex(0x49B6FF).CGColor);
		else CGContextSetAlpha(ctx, 0.75);
		[e drawAtPoint:CGPointMake(CGRectGetMidX(cell) - es.width / 2, top + 4) withFont:ef];
		CGContextRestoreGState(ctx);
		NSString *t = i < _titles.count ? [_titles objectAtIndex:i] : @"";
		UIFont *tf = JPBold(11);
		CGSize ts = [t sizeWithFont:tf];
		[(on ? JPHex(0x5EC8FF) : JPHex(0xA7ABB1)) set];
		[t drawAtPoint:CGPointMake(CGRectGetMidX(cell) - MIN(ts.width, slot - 4) / 2, top + kBarH - 18) forWidth:slot - 4 withFont:tf lineBreakMode:NSLineBreakByTruncatingTail];
	}
	// Centre: raised round green button (Pickup) with a scan frame.
	CGFloat d = 64;
	CGRect circle = CGRectMake(W / 2 - d / 2, top + kBarH - d - 6, d, d);
	CGContextSaveGState(ctx);
	CGContextSetShadowWithColor(ctx, CGSizeMake(0, 2), 5, [UIColor colorWithWhite:0 alpha:0.7].CGColor);
	[JPHex(0x9AA0A8) setFill];
	[[UIBezierPath bezierPathWithOvalInRect:CGRectInset(circle, -4, -4)] fill];
	CGContextRestoreGState(ctx);
	UIBezierPath *ball = [UIBezierPath bezierPathWithOvalInRect:circle];
	CGContextSaveGState(ctx);
	[ball addClip];
	NSArray *gc = [NSArray arrayWithObjects:(__bridge id)JPHex(0x8CF06A).CGColor, (__bridge id)JPHex(0x22A82E).CGColor, (__bridge id)JPHex(0x0E6A18).CGColor, nil];
	CGGradientRef gg = CGGradientCreateWithColors(space, (__bridge CFArrayRef)gc, NULL);
	CGContextDrawRadialGradient(ctx, gg, CGPointMake(CGRectGetMidX(circle), circle.origin.y + d * 0.3), 2, CGPointMake(CGRectGetMidX(circle), CGRectGetMidY(circle)), d * 0.62, kCGGradientDrawsAfterEndLocation);
	CGGradientRelease(gg);
	[[UIColor colorWithWhite:1 alpha:0.35] setFill];
	[[UIBezierPath bezierPathWithOvalInRect:CGRectMake(circle.origin.x + 10, circle.origin.y + 4, d - 20, d * 0.42)] fill];
	CGContextRestoreGState(ctx);
	CGRect f = CGRectInset(circle, 19, 19);
	UIBezierPath *scan = [UIBezierPath bezierPath];
	CGFloat L = 8;
	[scan moveToPoint:CGPointMake(f.origin.x, f.origin.y + L)];
	[scan addLineToPoint:f.origin];
	[scan addLineToPoint:CGPointMake(f.origin.x + L, f.origin.y)];
	[scan moveToPoint:CGPointMake(CGRectGetMaxX(f) - L, f.origin.y)];
	[scan addLineToPoint:CGPointMake(CGRectGetMaxX(f), f.origin.y)];
	[scan addLineToPoint:CGPointMake(CGRectGetMaxX(f), f.origin.y + L)];
	[scan moveToPoint:CGPointMake(CGRectGetMaxX(f), CGRectGetMaxY(f) - L)];
	[scan addLineToPoint:CGPointMake(CGRectGetMaxX(f), CGRectGetMaxY(f))];
	[scan addLineToPoint:CGPointMake(CGRectGetMaxX(f) - L, CGRectGetMaxY(f))];
	[scan moveToPoint:CGPointMake(f.origin.x + L, CGRectGetMaxY(f))];
	[scan addLineToPoint:CGPointMake(f.origin.x, CGRectGetMaxY(f))];
	[scan addLineToPoint:CGPointMake(f.origin.x, CGRectGetMaxY(f) - L)];
	scan.lineWidth = 3;
	scan.lineCapStyle = kCGLineCapRound;
	[[UIColor whiteColor] setStroke];
	[scan stroke];
	CGColorSpaceRelease(space);
}

- (BOOL)pointInside:(CGPoint)p withEvent:(UIEvent *)e {
	CGFloat W = self.bounds.size.width, top = self.bounds.size.height - kBarH;
	if (p.y >= top) return YES;
	return fabs(p.x - W / 2) < 36 && p.y >= top - 20;
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
	CGPoint p = [[touches anyObject] locationInView:self];
	NSUInteger i = (NSUInteger)MIN(4, MAX(0, floor(p.x / (self.bounds.size.width / 5))));
	if (_onSelect) _onSelect(i);
}

@end

@implementation JPTabController {
	NSArray *_controllers;
	JPTabBar *_bar;
	UIView *_content;
}

- (instancetype)initWithControllers:(NSArray *)controllers {
	if ((self = [super initWithNibName:nil bundle:nil])) {
		_controllers = [controllers copy];
		if ([self respondsToSelector:@selector(setAutomaticallyAdjustsScrollViewInsets:)]) self.automaticallyAdjustsScrollViewInsets = NO;
		[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadTexts) name:JPLanguageDidChangeNotification object:nil];
	}
	return self;
}

- (void)dealloc {
	[[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)loadView {
	CGRect screen = JPIsIOS7() ? [[UIScreen mainScreen] bounds] : [[UIScreen mainScreen] applicationFrame];
	UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, screen.size.width, screen.size.height)];
	v.backgroundColor = [UIColor blackColor];
	self.view = v;
	_content = [[UIView alloc] initWithFrame:CGRectMake(0, 0, v.bounds.size.width, v.bounds.size.height - kBarH)];
	_content.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	[v addSubview:_content];
	_bar = [[JPTabBar alloc] initWithFrame:CGRectMake(0, v.bounds.size.height - kBarH - 22, v.bounds.size.width, kBarH + 22)];
	_bar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
	__weak JPTabController *weakSelf = self;
	_bar.onSelect = ^(NSUInteger i) { weakSelf.selectedIndex = i; };
	[v addSubview:_bar];
	[self reloadTexts];
	[self show:_selectedIndex];
}

- (void)reloadTexts {
	_bar.titles = [NSArray arrayWithObjects:JPT(@"tab.home"), JPT(@"tab.order"), JPT(@"tab.pickup"), JPT(@"tab.message"), JPT(@"tab.profile"), nil];
	[_bar setNeedsDisplay];
}

- (void)setSelectedIndex:(NSUInteger)i {
	if (i >= _controllers.count) return;
	_selectedIndex = i;
	if (self.isViewLoaded) [self show:i];
}

- (void)show:(NSUInteger)i {
	for (UIViewController *c in self.childViewControllers) {
		[c willMoveToParentViewController:nil];
		[c.view removeFromSuperview];
		[c removeFromParentViewController];
	}
	UIViewController *c = [_controllers objectAtIndex:i];
	[self addChildViewController:c];
	c.view.frame = _content.bounds;
	c.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	[_content addSubview:c.view];
	[c didMoveToParentViewController:self];
	_bar.selected = i;
}

@end
