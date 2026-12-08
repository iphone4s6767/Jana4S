#import "JPOrderController.h"
#import "JPAPI.h"
#import "JPStrings.h"

NSArray *JPReceiveStatuses(void) {
	return [NSArray arrayWithObjects:@"WAIT", @"WAREHOUSE", @"WAY", @"SORT_CENTER", @"SEND_BRANCH", @"IN_BRANCH", @"ON_COURIER", nil];
}

NSString *JPStatusTitle(NSString *status) {
	return JPT([@"st." stringByAppendingString:status ?: @""]);
}

NSString *JPStatusIcon(NSString *status) {
	NSDictionary *m = [NSDictionary dictionaryWithObjectsAndKeys:@"st_clock", @"WAIT", @"st_stock", @"WAREHOUSE", @"st_wheel", @"WAY",
		@"st_box", @"SORT_CENTER", @"st_truck", @"SEND_BRANCH", @"st_building", @"IN_BRANCH", @"st_courier", @"ON_COURIER", @"st_parcel", @"RECEVIED", nil];
	return [m objectForKey:status] ?: @"st_box";
}

NSString *JPFormatDate(double ms, BOOL withYear) {
	if (ms <= 0) return @"";
	static NSDateFormatter *f, *fy;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		f = [[NSDateFormatter alloc] init];
		f.dateFormat = @"dd.MM HH:mm";
		fy = [[NSDateFormatter alloc] init];
		fy.dateFormat = @"dd.MM.yyyy HH:mm";
	});
	NSDate *d = [NSDate dateWithTimeIntervalSince1970:ms > 1e11 ? ms / 1000.0 : ms];
	return [(withYear ? fy : f) stringFromDate:d];
}

#pragma mark - Notes

// Notes are kept on the phone (instant, offline) and also sent to the server
// (order/add-note; the body's field names are not documented, so a few are tried).
static NSString *JPParcelID(NSDictionary *p) {
	return JPStr(p, @"id") ?: JPStr(p, @"mailNo") ?: @"";
}

NSString *JPNoteFor(NSDictionary *p) {
	NSDictionary *all = [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"jp.notes"];
	NSString *local = [all objectForKey:JPParcelID(p)];
	if (local) return local.length ? local : nil;
	return JPStr(p, @"note") ?: JPStr(p, @"remark") ?: JPStr(p, @"noteContent");
}

void JPEditNote(NSDictionary *p, void (^done)(void)) {
	UIAlertView *a = [[UIAlertView alloc] initWithTitle:JPT(@"addNote") message:JPT(@"notePrompt") delegate:nil cancelButtonTitle:JPT(@"cancel") otherButtonTitles:JPT(@"save"), nil];
	a.alertViewStyle = UIAlertViewStylePlainTextInput;
	[a textFieldAtIndex:0].text = JPNoteFor(p);
	JPAlertBlock(a, ^(NSInteger idx) {
		if (idx == a.cancelButtonIndex) return;
		NSString *t = [[a textFieldAtIndex:0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
		NSString *pid = JPParcelID(p);
		NSMutableDictionary *all = [[[NSUserDefaults standardUserDefaults] dictionaryForKey:@"jp.notes"] mutableCopy] ?: [NSMutableDictionary dictionary];
		[all setObject:t forKey:pid];
		[[NSUserDefaults standardUserDefaults] setObject:all forKey:@"jp.notes"];
		if (done) done();
		NSString *path = t.length ? @"service/client/v1/order/add-note" : @"service/client/v1/order/delete-note";
		NSArray *attempts = [NSArray arrayWithObjects:
			[NSArray arrayWithObjects:path, [NSDictionary dictionaryWithObjectsAndKeys:pid, @"id", t, @"note", nil], nil],
			[NSArray arrayWithObjects:path, [NSDictionary dictionaryWithObjectsAndKeys:pid, @"orderId", t, @"note", nil], nil],
			[NSArray arrayWithObjects:path, [NSDictionary dictionaryWithObjectsAndKeys:pid, @"id", t, @"remark", nil], nil], nil];
		[[JPAPI shared] tryRequests:attempts accept:nil completion:nil];
	});
	[a show];
}

NSString *JPMoney(NSString *amount, int digits) {
	if (!amount.length) return nil;
	return [NSString stringWithFormat:@"%.*f", digits, [amount doubleValue]];
}

#pragma mark - Order tab

@implementation JPOrderController {
	JPMenuView *_menu;
	UIView *_segment;
	UIButton *_receive, *_send;
	NSMutableDictionary *_counts;   // status -> NSNumber
	BOOL _sendMode;
}

- (instancetype)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
	if ((self = [super initWithNibName:n bundle:b])) {
		_counts = [NSMutableDictionary dictionary];
		self.title = JPT(@"tab.order");
	}
	return self;
}

- (void)loadView {
	[super loadView];
	_menu = [[JPMenuView alloc] initWithFrame:self.body.bounds];
	_menu.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	_menu.contentInset = UIEdgeInsetsMake(0, 0, 24, 0);
	[self.body addSubview:_menu];
	// Receive / Send segmented control in the iOS 6 style.
	_segment = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 48)];
	_receive = [UIButton buttonWithType:UIButtonTypeCustom];
	_send = [UIButton buttonWithType:UIButtonTypeCustom];
	for (UIButton *b in [NSArray arrayWithObjects:_receive, _send, nil]) {
		b.titleLabel.font = JPBold(18);
		[b addTarget:self action:@selector(segment:) forControlEvents:UIControlEventTouchUpInside];
		[_segment addSubview:b];
	}
	[self reloadTexts];
}

- (void)viewDidLoad {
	[super viewDidLoad];
	[self refresh];
}

- (void)viewDidAppear:(BOOL)animated {
	[super viewDidAppear:animated];
	[self refresh];
}

- (void)segment:(UIButton *)b {
	_sendMode = b == _send;
	[self reloadTexts];
}

- (void)reloadTexts {
	self.title = JPT(@"tab.order");
	CGFloat W = self.body.bounds.size.width - 20;
	_segment.frame = CGRectMake(0, 0, self.body.bounds.size.width, 46);
	_receive.frame = CGRectMake(10, 0, floor(W / 2), 44);
	_send.frame = CGRectMake(10 + floor(W / 2), 0, W - floor(W / 2), 44);
	[_receive setBackgroundImage:[JPStyle glossImage:_sendMode ? JPGlossSilver : JPGlossDark height:44 radius:10 pressed:NO] forState:UIControlStateNormal];
	[_send setBackgroundImage:[JPStyle glossImage:_sendMode ? JPGlossDark : JPGlossSilver height:44 radius:10 pressed:NO] forState:UIControlStateNormal];
	[_receive setTitle:JPT(@"receive") forState:UIControlStateNormal];
	[_send setTitle:JPT(@"send") forState:UIControlStateNormal];
	[_receive setTitleColor:_sendMode ? JPHex(0x7A7F86) : [UIColor whiteColor] forState:UIControlStateNormal];
	[_send setTitleColor:_sendMode ? [UIColor whiteColor] : JPHex(0x7A7F86) forState:UIControlStateNormal];
	_menu.headerView = _segment;
	if (_sendMode) {
		JPRow *r = [JPRow icon:@"st_truck" title:JPT(@"send") action:nil];
		r.subtitle = JPT(@"soon");
		_menu.sections = [NSArray arrayWithObject:[NSArray arrayWithObject:r]];
		return;
	}
	NSMutableArray *main = [NSMutableArray array];
	for (NSString *st in JPReceiveStatuses()) {
		[main addObject:[self rowForStatus:st]];
	}
	JPRow *lost = [JPRow icon:@"st_lost" title:JPT(@"lost") action:^{ JPAlert(JPT(@"lost"), JPT(@"soon")); }];
	_menu.sections = [NSArray arrayWithObjects:main, [NSArray arrayWithObject:[self rowForStatus:@"RECEVIED"]], [NSArray arrayWithObject:lost], nil];
}

- (JPRow *)rowForStatus:(NSString *)st {
	JPRow *r = [JPRow icon:JPStatusIcon(st) title:JPStatusTitle(st) action:^{
		JPPush([[JPParcelListController alloc] initWithStatus:st]);
	}];
	NSInteger n = [[_counts objectForKey:st] integerValue];
	if (n > 0) r.badge = [NSString stringWithFormat:@"%d", (int)n];
	return r;
}

// Counters: one tiny page-by-status request per status (recordCount).
- (void)refresh {
	if (![JPAPI shared].loggedIn) return;
	NSMutableArray *all = [JPReceiveStatuses() mutableCopy];
	[all addObject:@"RECEVIED"];
	__weak JPOrderController *weakSelf = self;
	for (NSString *st in all) {
		[[JPAPI shared] parcelsWithStatus:st start:0 length:1 completion:^(JPResponse *r) {
			JPOrderController *s = weakSelf;
			if (!s || !r.ok) return;
			[s->_counts setObject:[NSNumber numberWithDouble:JPNum(r.data, @"recordCount")] forKey:st];
			[NSObject cancelPreviousPerformRequestsWithTarget:s selector:@selector(reloadTexts) object:nil];
			[s performSelector:@selector(reloadTexts) withObject:nil afterDelay:0.1];
		}];
	}
}

@end

#pragma mark - Parcel list

@interface JPParcelCell : UITableViewCell
@property (nonatomic, copy) void (^onToggle)(void);
@property (nonatomic, copy) void (^onCopy)(void);
@property (nonatomic, copy) void (^onNote)(void);
- (void)setParcel:(NSDictionary *)p selected:(BOOL)sel selectable:(BOOL)selectable;
+ (CGFloat)height;
@end

@implementation JPParcelCell {
	UIImageView *_card;
	UIButton *_check;
	UILabel *_number, *_date, *_usd, *_kzt;
	UIButton *_copy;
	UIImageView *_payBadge, *_noteBadge, *_chevron;
	UIView *_line;
}

+ (CGFloat)height {
	return 132;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
	if ((self = [super initWithStyle:style reuseIdentifier:rid])) {
		self.backgroundColor = [UIColor clearColor];
		self.selectionStyle = UITableViewCellSelectionStyleNone;
		UIView *bg = [[UIView alloc] init];
		bg.backgroundColor = [UIColor clearColor];
		self.backgroundView = bg;
		_card = [[UIImageView alloc] initWithImage:[JPStyle cardImage]];
		_card.userInteractionEnabled = YES;
		[self.contentView addSubview:_card];
		_check = [UIButton buttonWithType:UIButtonTypeCustom];
		_check.titleLabel.font = JPBold(20);
		[_check addTarget:self action:@selector(toggle) forControlEvents:UIControlEventTouchUpInside];
		[_card addSubview:_check];
		_number = [[UILabel alloc] init];
		_number.font = JPBold(18);
		_number.backgroundColor = [UIColor clearColor];
		_number.adjustsFontSizeToFitWidth = YES;
		[_card addSubview:_number];
		_copy = [UIButton buttonWithType:UIButtonTypeCustom];
		[_copy setImage:[UIImage imageNamed:@"mp_copy"] forState:UIControlStateNormal];
		[_copy addTarget:self action:@selector(copyTapped) forControlEvents:UIControlEventTouchUpInside];
		[_card addSubview:_copy];
		_date = [[UILabel alloc] init];
		_date.font = JPFont(15);
		_date.textAlignment = NSTextAlignmentRight;
		_date.backgroundColor = [UIColor clearColor];
		[_card addSubview:_date];
		_noteBadge = [[UIImageView alloc] init];
		_noteBadge.userInteractionEnabled = YES;
		[_noteBadge addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(noteTapped)]];
		[_card addSubview:_noteBadge];
		_payBadge = [[UIImageView alloc] init];
		[_card addSubview:_payBadge];
		_line = [[UIView alloc] init];
		[_card addSubview:_line];
		_usd = [[UILabel alloc] init];
		_usd.font = JPBold(22);
		_usd.textColor = JPHex(0x2E8B3A);
		_usd.backgroundColor = [UIColor clearColor];
		[_card addSubview:_usd];
		_kzt = [[UILabel alloc] init];
		_kzt.font = JPFont(16);
		_kzt.backgroundColor = [UIColor clearColor];
		[_card addSubview:_kzt];
		_chevron = [[UIImageView alloc] init];
		[_card addSubview:_chevron];
	}
	return self;
}

- (void)toggle {
	if (_onToggle) _onToggle();
}

- (void)copyTapped {
	if (_onCopy) _onCopy();
}

- (void)noteTapped {
	if (_onNote) _onNote();
}

- (void)setParcel:(NSDictionary *)p selected:(BOOL)sel selectable:(BOOL)selectable {
	NSDictionary *price = [[p objectForKey:@"price"] isKindOfClass:[NSDictionary class]] ? [p objectForKey:@"price"] : nil;
	_number.text = [@"№ " stringByAppendingString:JPStr(p, @"mailNo") ?: @"—"];
	_date.text = JPFormatDate(JPNum(p, @"createTime"), NO);
	BOOL unpaid = [JPStr(price, @"status") isEqualToString:@"NOT_PAID"];
	NSString *usd = JPMoney(JPStr(price, @"totalAmountUsd"), 2);
	NSString *kzt = JPMoney(JPStr(price, @"unpaidAdditionalTotal") ?: JPStr(price, @"totalAmountKzt") ?: JPStr(price, @"totalAmount"), 2);
	_usd.text = usd ? [@"$" stringByAppendingString:usd] : @"";
	_kzt.text = kzt ? [kzt stringByAppendingString:@" ₸"] : @"";
	NSString *note = JPNoteFor(p);
	_noteBadge.image = [JPStyle pill:note ?: JPT(@"addNote") gloss:JPGlossSilver font:JPBold(14)];
	NSString *paidText = JPT(@"paid");
	double payTime = JPNum(price, @"payTime") ?: JPNum(price, @"paidTime");
	if (payTime > 0) paidText = [NSString stringWithFormat:@"%@ %@", paidText, JPFormatDate(payTime, YES)];
	_payBadge.image = price ? [JPStyle pill:unpaid ? JPT(@"unpaid") : paidText gloss:unpaid ? JPGlossRed : JPGlossGreen font:JPBold(14)] : nil;
	_check.hidden = !selectable;
	[_check setBackgroundImage:[JPStyle glossImage:sel ? JPGlossGreen : JPGlossSilver height:28 radius:14 pressed:NO] forState:UIControlStateNormal];
	[_check setTitle:sel ? @"✓" : @"" forState:UIControlStateNormal];
	_number.textColor = JPTextColor();
	_date.textColor = JPSubTextColor();
	_kzt.textColor = JPSubTextColor();
	_line.backgroundColor = JPNightMode() ? JPHex(0x23272C) : JPHex(0xD3D7DD);
	_card.image = [JPStyle cardImage];
	[self setNeedsLayout];
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGFloat W = self.contentView.bounds.size.width;
	_card.frame = CGRectMake(10, 6, W - 20, [JPParcelCell height] - 10);
	CGFloat cw = _card.bounds.size.width;
	CGFloat x = 12;
	if (!_check.hidden) {
		_check.frame = CGRectMake(10, 12, 28, 28);
		x = 46;
	}
	_date.frame = CGRectMake(cw - 104, 12, 92, 24);
	_number.frame = CGRectMake(x, 12, cw - x - 104 - 30, 24);
	CGSize ns = [_number.text sizeWithFont:_number.font];
	_copy.frame = CGRectMake(MIN(x + ns.width + 2, CGRectGetMaxX(_number.frame)), 8, 30, 30);
	CGSize nb = _noteBadge.image.size, pb = _payBadge.image.size;
	_noteBadge.frame = CGRectMake(x, 44, nb.width, nb.height);
	_payBadge.frame = CGRectMake(x + nb.width + 8, 44, pb.width, pb.height);
	_line.frame = CGRectMake(0, 78, cw, 1);
	CGSize us = [_usd.text sizeWithFont:_usd.font];
	_usd.frame = CGRectMake(x, 86, us.width, 30);
	_kzt.frame = CGRectMake(x + us.width + 8, 89, cw - x - us.width - 40, 26);
	_chevron.frame = CGRectMake(cw - 22, 94, 10, 15);
	if (!_chevron.image) {
		UIGraphicsBeginImageContextWithOptions(CGSizeMake(10, 15), NO, 0);
		UIBezierPath *p = [UIBezierPath bezierPath];
		[p moveToPoint:CGPointMake(2, 2)];
		[p addLineToPoint:CGPointMake(8, 7.5)];
		[p addLineToPoint:CGPointMake(2, 13)];
		p.lineWidth = 2.6;
		p.lineCapStyle = kCGLineCapRound;
		[JPHex(0x5C7FA6) setStroke];
		[p stroke];
		_chevron.image = UIGraphicsGetImageFromCurrentImageContext();
		UIGraphicsEndImageContext();
	}
}

@end

@implementation JPParcelListController {
	NSString *_status;
	UITableView *_table;
	UIRefreshControl *_refresh;
	NSMutableArray *_parcels;
	NSMutableSet *_selected;     // ids
	NSInteger _total;
	BOOL _loading;
	UILabel *_empty;
	UIView *_footer;
	UILabel *_countLabel, *_payLabel;
	UIButton *_payButton;
	UIView *_selectAllBar;
	UIButton *_selectAll;
}

- (instancetype)initWithStatus:(NSString *)status {
	if ((self = [super initWithNibName:nil bundle:nil])) {
		_status = [status copy];
		_parcels = [NSMutableArray array];
		_selected = [NSMutableSet set];
		self.title = JPStatusTitle(status);
	}
	return self;
}

- (BOOL)payable {
	return ![_status isEqualToString:@"RECEVIED"];
}

- (void)loadView {
	[super loadView];
	CGFloat W = self.body.bounds.size.width, H = self.body.bounds.size.height;
	CGFloat footerH = [self payable] ? 128 : 0;
	_table = [[UITableView alloc] initWithFrame:CGRectMake(0, 0, W, H - footerH) style:UITableViewStylePlain];
	_table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	_table.backgroundColor = [UIColor clearColor];
	_table.backgroundView = nil;
	_table.separatorStyle = UITableViewCellSeparatorStyleNone;
	_table.rowHeight = [JPParcelCell height];
	_table.dataSource = self;
	_table.delegate = self;
	[self.body addSubview:_table];
	_refresh = [[UIRefreshControl alloc] init];
	[_refresh addTarget:self action:@selector(reload) forControlEvents:UIControlEventValueChanged];
	[_table addSubview:_refresh];
	if ([self payable]) {
		_selectAllBar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, 62)];
		_selectAll = [UIButton buttonWithType:UIButtonTypeCustom];
		_selectAll.frame = CGRectMake(10, 8, W - 20, 50);
		[_selectAll setBackgroundImage:[JPStyle cardImage] forState:UIControlStateNormal];
		_selectAll.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
		_selectAll.titleEdgeInsets = UIEdgeInsetsMake(0, 16, 0, 0);
		_selectAll.titleLabel.font = JPBold(19);
		[_selectAll addTarget:self action:@selector(toggleAll) forControlEvents:UIControlEventTouchUpInside];
		[_selectAllBar addSubview:_selectAll];
		_table.tableHeaderView = _selectAllBar;
		_footer = [[UIView alloc] initWithFrame:CGRectMake(0, H - footerH, W, footerH)];
		_footer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
		UIImageView *metal = [[UIImageView alloc] initWithImage:[JPStyle glossImage:JPGlossSilver height:40 radius:12 pressed:NO]];
		metal.frame = CGRectMake(0, 0, W, footerH + 12);
		metal.autoresizingMask = UIViewAutoresizingFlexibleWidth;
		[_footer addSubview:metal];
		_countLabel = [[UILabel alloc] initWithFrame:CGRectMake(20, 10, W - 40, 22)];
		_payLabel = [[UILabel alloc] initWithFrame:CGRectMake(20, 34, W - 40, 26)];
		for (UILabel *l in [NSArray arrayWithObjects:_countLabel, _payLabel, nil]) {
			l.backgroundColor = [UIColor clearColor];
			l.textColor = JPHex(0x222222);
			[_footer addSubview:l];
		}
		_countLabel.font = JPFont(17);
		_payLabel.font = JPBold(19);
		_payButton = JPButton(JPT(@"pay"), JPGlossGreen, 52, self, @selector(pay));
		_payButton.frame = CGRectMake(14, 66, W - 28, 52);
		_payButton.autoresizingMask = UIViewAutoresizingFlexibleWidth;
		[_footer addSubview:_payButton];
		[self.body addSubview:_footer];
	}
	_empty = [[UILabel alloc] initWithFrame:CGRectMake(20, 90, W - 40, 30)];
	_empty.font = JPBold(18);
	_empty.textColor = JPSubTextColor();
	_empty.textAlignment = NSTextAlignmentCenter;
	_empty.backgroundColor = [UIColor clearColor];
	_empty.hidden = YES;
	[self.body addSubview:_empty];
	[self updateTotals];
}

- (void)viewDidLoad {
	[super viewDidLoad];
	[self reload];
}

- (void)reload {
	[self loadFrom:0];
}

- (void)loadFrom:(NSInteger)start {
	if (_loading) return;
	_loading = YES;
	_empty.text = JPT(@"loading");
	_empty.hidden = _parcels.count > 0;
	__weak JPParcelListController *weakSelf = self;
	[[JPAPI shared] parcelsWithStatus:_status start:start length:30 completion:^(JPResponse *r) {
		JPParcelListController *s = weakSelf;
		if (!s) return;
		s->_loading = NO;
		[s->_refresh endRefreshing];
		if (!r.ok) {
			s->_empty.text = r.message;
			s->_empty.hidden = s->_parcels.count > 0;
			if (s->_parcels.count) JPAlert(JPT(@"error"), r.message);
			return;
		}
		if (start == 0) [s->_parcels removeAllObjects];
		NSArray *rows = [r.data objectForKey:@"rows"];
		if ([rows isKindOfClass:[NSArray class]]) [s->_parcels addObjectsFromArray:rows];
		s->_total = (NSInteger)JPNum(r.data, @"recordCount");
		s->_empty.text = JPT(@"noParcels");
		s->_empty.hidden = s->_parcels.count > 0;
		[s->_table reloadData];
		[s updateTotals];
	}];
}

- (void)reloadTable {
	[_table reloadData];
}

- (NSString *)idOf:(NSDictionary *)p {
	return JPStr(p, @"id") ?: JPStr(p, @"mailNo") ?: @"";
}

- (void)updateTotals {
	[_selectAll setTitle:[NSString stringWithFormat:@"  ✅  %@", JPT(@"selectAll")] forState:UIControlStateNormal];
	[_selectAll setTitleColor:JPTextColor() forState:UIControlStateNormal];
	double usd = 0, kzt = 0;
	NSInteger n = 0;
	for (NSDictionary *p in _parcels) {
		if (![_selected containsObject:[self idOf:p]]) continue;
		NSDictionary *price = [p objectForKey:@"price"];
		if (![price isKindOfClass:[NSDictionary class]] || ![JPStr(price, @"status") isEqualToString:@"NOT_PAID"]) continue;
		usd += JPNum(price, @"totalAmountUsd");
		kzt += JPNum(price, @"unpaidAdditionalTotal");
		n++;
	}
	_countLabel.text = [NSString stringWithFormat:@"%@: %d", JPT(@"orderCount"), (int)n];
	_payLabel.text = [NSString stringWithFormat:@"%@: $%.2f  %.2f ₸", JPT(@"toPay"), usd, kzt];
}

- (void)toggleAll {
	NSMutableSet *unpaid = [NSMutableSet set];
	for (NSDictionary *p in _parcels) [unpaid addObject:[self idOf:p]];
	if ([_selected isEqualToSet:unpaid]) [_selected removeAllObjects];
	else [_selected setSet:unpaid];
	[_table reloadData];
	[self updateTotals];
}

- (void)pay {
	JPAlert(JPT(@"pay"), JPT(@"payInfo"));
}

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
	return _parcels.count;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
	JPParcelCell *cell = (JPParcelCell *)[tv dequeueReusableCellWithIdentifier:@"p"];
	if (!cell) cell = [[JPParcelCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"p"];
	NSDictionary *p = [_parcels objectAtIndex:(NSUInteger)ip.row];
	NSString *pid = [self idOf:p];
	[cell setParcel:p selected:[_selected containsObject:pid] selectable:[self payable]];
	__weak JPParcelListController *weakSelf = self;
	cell.onToggle = ^{
		JPParcelListController *s = weakSelf;
		if ([s->_selected containsObject:pid]) [s->_selected removeObject:pid];
		else [s->_selected addObject:pid];
		[s->_table reloadRowsAtIndexPaths:[NSArray arrayWithObject:ip] withRowAnimation:UITableViewRowAnimationNone];
		[s updateTotals];
	};
	cell.onNote = ^{
		JPEditNote(p, ^{ [weakSelf reloadTable]; });
	};
	cell.onCopy = ^{
		[UIPasteboard generalPasteboard].string = JPStr(p, @"mailNo");
		JPToast(weakSelf.view, JPT(@"copied"), JPStr(p, @"mailNo"), nil);
	};
	if (ip.row >= (NSInteger)_parcels.count - 3 && (NSInteger)_parcels.count < _total) [self loadFrom:_parcels.count];
	return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
	JPPush([[JPParcelController alloc] initWithParcel:[_parcels objectAtIndex:(NSUInteger)ip.row]]);
}

@end

#pragma mark - Parcel card

// The tracking events: an array of dicts that each carry a time and a text
// (field names aren't documented, so they are recognised by name).
static NSString *JPEventText(NSDictionary *d) {
	for (NSString *k in [NSArray arrayWithObjects:@"content", @"desc", @"description", @"trackInfo", @"statusDesc", @"remark", @"msg", @"message", @"info", @"title", @"context", @"statusName", nil]) {
		NSString *v = JPStr(d, k);
		if (v.length > 2 && ![v hasPrefix:@"http"]) return v;
	}
	return nil;
}

static double JPEventTime(NSDictionary *d) {
	for (NSString *k in [NSArray arrayWithObjects:@"time", @"createTime", @"operateTime", @"scanTime", @"trackTime", @"eventTime", @"updateTime", @"opTime", nil]) {
		id v = [d objectForKey:k];
		if ([v isKindOfClass:[NSNumber class]] && [v doubleValue] > 1e9) return [v doubleValue];
		if ([v isKindOfClass:[NSString class]] && [v length] >= 10) {
			if ([v doubleValue] > 1e9) return [v doubleValue];
			static NSDateFormatter *f;
			static dispatch_once_t once;
			dispatch_once(&once, ^{
				f = [[NSDateFormatter alloc] init];
				f.dateFormat = @"yyyy-MM-dd HH:mm:ss";
			});
			NSDate *date = [f dateFromString:[v length] > 19 ? [v substringToIndex:19] : v];
			if (date) return [date timeIntervalSince1970] * 1000;
		}
	}
	return 0;
}

static NSArray *JPFindEvents(id json) {
	if ([json isKindOfClass:[NSArray class]]) {
		NSMutableArray *ev = [NSMutableArray array];
		for (id it in json) {
			if ([it isKindOfClass:[NSDictionary class]] && JPEventText(it) && JPEventTime(it) > 0) [ev addObject:it];
		}
		if (ev.count >= 1 && ev.count * 2 >= [json count]) return ev;
		for (id it in json) {
			NSArray *f = JPFindEvents(it);
			if (f) return f;
		}
	} else if ([json isKindOfClass:[NSDictionary class]]) {
		for (id v in [json allValues]) {
			NSArray *f = JPFindEvents(v);
			if (f) return f;
		}
	}
	return nil;
}

@implementation JPParcelController {
	NSDictionary *_p;
	UIScrollView *_scroll;
	NSArray *_events;
	BOOL _loaded;
}

- (instancetype)initWithParcel:(NSDictionary *)parcel {
	if ((self = [super initWithNibName:nil bundle:nil])) {
		_p = parcel;
		self.title = JPT(@"parcel");
	}
	return self;
}

- (void)loadView {
	[super loadView];
	_scroll = [[UIScrollView alloc] initWithFrame:self.body.bounds];
	_scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	_scroll.alwaysBounceVertical = YES;
	[self.body addSubview:_scroll];
	[self rebuild];
}

- (void)viewDidLoad {
	[super viewDidLoad];
	NSString *pid = JPStr(_p, @"id") ?: @"";
	NSString *no = JPStr(_p, @"mailNo") ?: @"";
	NSArray *attempts = [NSArray arrayWithObjects:
		[NSArray arrayWithObjects:@"service/client/v1/order/track", [NSDictionary dictionaryWithObjectsAndKeys:pid, @"id", nil], nil],
		[NSArray arrayWithObjects:@"service/client/v1/order/trace", [NSDictionary dictionaryWithObjectsAndKeys:pid, @"id", nil], nil],
		[NSArray arrayWithObjects:@"service/client/v1/order/detail", [NSDictionary dictionaryWithObjectsAndKeys:pid, @"id", nil], nil],
		[NSArray arrayWithObjects:@"service/client/v1/order", [NSDictionary dictionaryWithObjectsAndKeys:pid, @"id", nil], nil],
		[NSArray arrayWithObjects:@"service/client/v1/order/track", [NSDictionary dictionaryWithObjectsAndKeys:no, @"mailNo", nil], nil],
		[NSArray arrayWithObjects:@"service/client/order/track", [NSDictionary dictionaryWithObjectsAndKeys:no, @"mailNo", nil], nil], nil];
	__weak JPParcelController *weakSelf = self;
	[[JPAPI shared] tryRequests:attempts accept:^BOOL(JPResponse *r) { return JPFindEvents(r.json) != nil; } completion:^(JPResponse *r) {
		JPParcelController *s = weakSelf;
		if (!s) return;
		s->_loaded = YES;
		NSArray *ev = JPFindEvents(r.json);
		s->_events = [ev sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
			double ta = JPEventTime(a), tb = JPEventTime(b);
			return ta > tb ? NSOrderedAscending : ta < tb ? NSOrderedDescending : NSOrderedSame;
		}];
		[s rebuild];
	}];
}

- (void)reloadTexts {
	self.title = JPT(@"parcel");
	[self rebuild];
}

static UILabel *JPL(CGRect f, UIFont *font, UIColor *c) {
	UILabel *l = [[UILabel alloc] initWithFrame:f];
	l.font = font;
	l.textColor = c;
	l.backgroundColor = [UIColor clearColor];
	return l;
}

- (void)rebuild {
	for (UIView *v in [_scroll.subviews copy]) [v removeFromSuperview];
	CGFloat W = _scroll.bounds.size.width, y = 12;
	NSDictionary *p = _p;
	// Track code card.
	JPCardView *head = [[JPCardView alloc] initWithFrame:CGRectMake(10, y, W - 20, 78)];
	UILabel *cap = JPL(CGRectMake(14, 10, W - 90, 18), JPFont(14), JPSubTextColor());
	cap.text = JPT(@"trackCode");
	[head addSubview:cap];
	UILabel *num = JPL(CGRectMake(14, 30, W - 90, 32), JPBold(24), JPTextColor());
	NSString *track = JPStr(p, @"trackNo") ?: JPStr(p, @"expressNo") ?: JPStr(p, @"logisticsNo") ?: JPStr(p, @"waybillNo");
	num.text = JPStr(p, @"mailNo") ?: @"—";
	num.adjustsFontSizeToFitWidth = YES;
	[head addSubview:num];
	UIButton *copy = [UIButton buttonWithType:UIButtonTypeCustom];
	[copy setImage:[UIImage imageNamed:@"mp_copy"] forState:UIControlStateNormal];
	copy.frame = CGRectMake(head.bounds.size.width - 54, 20, 44, 44);
	[copy addTarget:self action:@selector(copyNumber) forControlEvents:UIControlEventTouchUpInside];
	[head addSubview:copy];
	[head addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(copyNumber)]];
	[_scroll addSubview:head];
	y += 90;
	if (track && ![track isEqualToString:num.text]) {
		UILabel *t2 = JPL(CGRectMake(24, y - 8, W - 48, 18), JPFont(14), JPSubTextColor());
		t2.text = track;
		[_scroll addSubview:t2];
		y += 16;
	}
	// Note.
	NSString *note = JPNoteFor(p);
	UIButton *noteB = JPButton(note ?: JPT(@"addNote"), JPGlossSilver, 36, self, @selector(editNote));
	noteB.titleLabel.font = JPBold(15);
	CGSize ns = [noteB.currentTitle sizeWithFont:noteB.titleLabel.font];
	noteB.frame = CGRectMake(10, y, MIN(W - 20, ns.width + 34), 36);
	[_scroll addSubview:noteB];
	y += 48;

	// Timeline card (newest first): circles joined by a line, first one green.
	NSArray *ev = _events;
	UIFont *tf = JPFont(16), *df = JPFont(13);
	CGFloat textW = W - 20 - 64;
	CGFloat h = 20;
	NSMutableArray *heights = [NSMutableArray array];
	for (NSDictionary *e in ev) {
		CGFloat th = [JPEventText(e) sizeWithFont:tf constrainedToSize:CGSizeMake(textW, 400)].height;
		[heights addObject:[NSNumber numberWithFloat:th]];
		h += th + 34;
	}
	if (ev.count == 0) h = 70;
	JPCardView *tl = [[JPCardView alloc] initWithFrame:CGRectMake(10, y, W - 20, h)];
	UILabel *ht = JPL(CGRectMake(14, 10, W - 50, 22), JPBold(17), JPTextColor());
	ht.text = JPT(@"history");
	[tl addSubview:ht];
	if (ev.count == 0) {
		UILabel *em = JPL(CGRectMake(14, 34, W - 50, 30), JPFont(14), JPSubTextColor());
		em.numberOfLines = 2;
		em.text = _loaded ? JPT(@"noHistory") : JPT(@"loading");
		[tl addSubview:em];
	} else {
		ht.hidden = YES;
		UIView *line = [[UIView alloc] initWithFrame:CGRectMake(31, 30, 2, h - 50)];
		line.backgroundColor = JPHex(0xB9C0C8);
		[tl addSubview:line];
		CGFloat ey = 14;
		for (NSUInteger i = 0; i < ev.count; i++) {
			NSDictionary *e = [ev objectAtIndex:i];
			BOOL first = i == 0;
			UIImageView *dot = [[UIImageView alloc] initWithImage:[JPStyle glossImage:first ? JPGlossGreen : JPGlossSilver height:26 radius:13 pressed:NO]];
			dot.frame = CGRectMake(19, ey, 26, 26);
			UILabel *ck = JPL(dot.bounds, JPBold(14), first ? [UIColor whiteColor] : JPHex(0x7A8591));
			ck.text = @"✓";
			ck.textAlignment = NSTextAlignmentCenter;
			[dot addSubview:ck];
			[tl addSubview:dot];
			CGFloat th = [[heights objectAtIndex:i] floatValue];
			UILabel *t = JPL(CGRectMake(56, ey + 2, textW, th), tf, first ? JPHex(0x1E8E3E) : JPTextColor());
			t.numberOfLines = 0;
			t.text = JPEventText(e);
			[tl addSubview:t];
			UILabel *d = JPL(CGRectMake(56, ey + 4 + th, textW, 18), df, JPSubTextColor());
			d.text = JPFormatDate(JPEventTime(e), YES);
			[tl addSubview:d];
			ey += th + 34;
		}
	}
	[_scroll addSubview:tl];
	y += h + 12;

	// Information.
	NSDictionary *price = [[p objectForKey:@"price"] isKindOfClass:[NSDictionary class]] ? [p objectForKey:@"price"] : nil;
	NSDictionary *station = [[p objectForKey:@"stationInfo"] isKindOfClass:[NSDictionary class]] ? [p objectForKey:@"stationInfo"] : nil;
	NSMutableArray *rows = [NSMutableArray array];
	void (^add)(NSString *, NSString *) = ^(NSString *key, NSString *value) {
		if (!value.length) return;
		[rows addObject:[NSArray arrayWithObjects:JPT(key), value, nil]];
	};
	add(@"f.status", JPStr(p, @"status"));
	NSString *w = JPStr(p, @"weight");
	add(@"f.weight", w ? [NSString stringWithFormat:@"%.3f kg", [w doubleValue]] : nil);
	add(@"f.srcCountry", JPStr(p, @"srcCountry"));
	add(@"f.roadType", JPStr(p, @"roadType"));
	add(@"f.station", JPStr(station, @"stationCode"));
	add(@"f.createTime", JPFormatDate(JPNum(p, @"createTime"), YES));
	NSString *usd = JPMoney(JPStr(price, @"totalAmountUsd"), 2), *kzt = JPMoney(JPStr(price, @"unpaidAdditionalTotal"), 2);
	if (usd || kzt) add(@"f.price", [NSString stringWithFormat:@"$%@  %@ ₸", usd ?: @"0", kzt ?: @"0"]);
	BOOL unpaid = [JPStr(price, @"status") isEqualToString:@"NOT_PAID"];
	if (price) add(@"f.payStatus", unpaid ? JPT(@"unpaid") : JPT(@"paid"));
	UILabel *it = JPL(CGRectMake(16, y, W - 32, 22), JPBold(15), JPSubTextColor());
	it.text = [JPT(@"information") uppercaseString];
	[_scroll addSubview:it];
	y += 26;
	JPCardView *info = [[JPCardView alloc] initWithFrame:CGRectMake(10, y, W - 20, rows.count * 44 + 4)];
	for (NSUInteger i = 0; i < rows.count; i++) {
		NSArray *r = [rows objectAtIndex:i];
		UILabel *k = JPL(CGRectMake(14, 2 + i * 44, 130, 44), JPFont(16), JPSubTextColor());
		k.text = [r objectAtIndex:0];
		[info addSubview:k];
		UILabel *v = JPL(CGRectMake(140, 2 + i * 44, info.bounds.size.width - 154, 44), JPBold(16), JPTextColor());
		v.text = [r objectAtIndex:1];
		v.textAlignment = NSTextAlignmentRight;
		v.adjustsFontSizeToFitWidth = YES;
		[info addSubview:v];
		if (i + 1 < rows.count) {
			UIView *ln = [[UIView alloc] initWithFrame:CGRectMake(0, 2 + (i + 1) * 44, info.bounds.size.width, 1)];
			ln.backgroundColor = JPNightMode() ? JPHex(0x23272C) : JPHex(0xD3D7DD);
			[info addSubview:ln];
		}
	}
	[_scroll addSubview:info];
	y += info.bounds.size.height + 20;
	_scroll.contentSize = CGSizeMake(W, y);
}

- (void)copyNumber {
	[UIPasteboard generalPasteboard].string = JPStr(_p, @"mailNo");
	JPToast(self.view, JPT(@"copied"), JPStr(_p, @"mailNo"), nil);
}

- (void)editNote {
	__weak JPParcelController *weakSelf = self;
	JPEditNote(_p, ^{ [weakSelf rebuild]; });
}

@end
