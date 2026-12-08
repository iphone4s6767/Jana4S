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

static NSString *JPTabImage(NSUInteger i, BOOL on) {
	NSArray *names = [NSArray arrayWithObjects:@"tab_home", @"tab_order", @"", @"tab_message", @"tab_profile", nil];
	NSString *n = [names objectAtIndex:i];
	return on ? [n stringByAppendingString:@"_on"] : n;
}

// Matches the owner's mock-up: dark metal bar, icon pictures, selected tab in a
// dark well with a blue label, big green scan ring in the middle (Pickup).
- (void)drawRect:(CGRect)rect {
	CGContextRef ctx = UIGraphicsGetCurrentContext();
	CGFloat W = self.bounds.size.width, H = self.bounds.size.height, top = H - kBarH;
	CGRect bar = CGRectMake(0, top, W, kBarH);
	CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
	NSArray *cols = [NSArray arrayWithObjects:(__bridge id)JPHex(0x5A5A5A).CGColor, (__bridge id)JPHex(0x343434).CGColor, (__bridge id)JPHex(0x161616).CGColor, nil];
	CGGradientRef g = CGGradientCreateWithColors(space, (__bridge CFArrayRef)cols, NULL);
	CGContextSaveGState(ctx);
	CGContextClipToRect(ctx, bar);
	CGContextDrawLinearGradient(ctx, g, CGPointMake(0, top), CGPointMake(0, H), 0);
	CGContextRestoreGState(ctx);
	CGGradientRelease(g);
	CGColorSpaceRelease(space);
	[[UIColor colorWithWhite:0 alpha:0.8] setFill];
	CGContextFillRect(ctx, CGRectMake(0, top, W, 1));
	[[UIColor colorWithWhite:1 alpha:0.22] setFill];
	CGContextFillRect(ctx, CGRectMake(0, top + 1, W, 1));
	CGFloat slot = W / 5;
	for (NSUInteger i = 0; i < 5; i++) {
		if (i == 2) continue;
		CGRect cell = CGRectMake(i * slot, top, slot, kBarH);
		BOOL on = i == _selected;
		if (on) {
			UIBezierPath *well = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(cell, 2, 3) cornerRadius:6];
			[JPHex(0x1B1B1B) setFill];
			[well fill];
			[[UIColor colorWithWhite:1 alpha:0.10] setStroke];
			well.lineWidth = 1;
			[well stroke];
		}
		UIImage *icon = [UIImage imageNamed:JPTabImage(i, on)];
		[icon drawInRect:CGRectMake(CGRectGetMidX(cell) - 15, top + 4, 30, 30)];
		NSString *t = i < _titles.count ? [_titles objectAtIndex:i] : @"";
		UIFont *tf = JPBold(11);
		CGSize ts = [t sizeWithFont:tf forWidth:slot - 4 lineBreakMode:NSLineBreakByTruncatingTail];
		CGContextSaveGState(ctx);
		CGContextSetShadowWithColor(ctx, CGSizeMake(0, -1), 0, [UIColor colorWithWhite:0 alpha:0.8].CGColor);
		[(on ? JPHex(0x4DB8FF) : JPHex(0xCFCFCF)) set];
		[t drawAtPoint:CGPointMake(CGRectGetMidX(cell) - ts.width / 2, top + kBarH - 18) forWidth:slot - 4 withFont:tf lineBreakMode:NSLineBreakByTruncatingTail];
		CGContextRestoreGState(ctx);
	}
	// Centre: the green scan ring, raised above the bar, label under it.
	UIImage *ring = [UIImage imageNamed:@"tab_pickup"];
	CGFloat d = 60;
	[ring drawInRect:CGRectMake(W / 2 - d / 2, top - 24, d, d)];
	NSString *t = _titles.count > 2 ? [_titles objectAtIndex:2] : @"";
	UIFont *tf = JPBold(11);
	CGSize ts = [t sizeWithFont:tf];
	CGContextSaveGState(ctx);
	CGContextSetShadowWithColor(ctx, CGSizeMake(0, -1), 0, [UIColor colorWithWhite:0 alpha:0.8].CGColor);
	[(_selected == 2 ? JPHex(0x4DB8FF) : JPHex(0xCFCFCF)) set];
	[t drawAtPoint:CGPointMake(W / 2 - ts.width / 2, top + kBarH - 18) withFont:tf];
	CGContextRestoreGState(ctx);
}

- (BOOL)pointInside:(CGPoint)p withEvent:(UIEvent *)e {
	CGFloat W = self.bounds.size.width, top = self.bounds.size.height - kBarH;
	if (p.y >= top) return YES;
	return fabs(p.x - W / 2) < 32 && p.y >= top - 26;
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
	_bar = [[JPTabBar alloc] initWithFrame:CGRectMake(0, v.bounds.size.height - kBarH - 28, v.bounds.size.width, kBarH + 28)];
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
