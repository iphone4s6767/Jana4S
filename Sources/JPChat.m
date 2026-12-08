#import "JPScreens.h"
#import "JPAPI.h"
#import "JPStrings.h"
#import "JPOrderController.h"

// 4S AI Chat: Google Gemini (free tier) with the user's own API key, stored only
// on the phone. The model gets a short description of Jańa Post / Jana 4S, the
// user's current parcels, and must answer in the chosen language. History is
// kept in Library/ai_chat.json.

static NSString *JPChatPath(void) {
	NSString *lib = [NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES) objectAtIndex:0];
	return [lib stringByAppendingPathComponent:@"ai_chat.json"];
}

@implementation JPChatController {
	UITableView *_table;
	UIView *_bar;
	UITextField *_field;
	NSMutableArray *_msgs;          // {r: "user"|"model", t: text}
	NSString *_parcels;             // summary for the model
	BOOL _busy;
	CGFloat _kb;
}

- (void)loadView {
	[super loadView];
	self.title = JPT(@"aiTitle");
	NSData *d = [NSData dataWithContentsOfFile:JPChatPath()];
	NSArray *saved = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:NULL] : nil;
	_msgs = [saved isKindOfClass:[NSArray class]] ? [saved mutableCopy] : [NSMutableArray array];
	CGFloat W = self.body.bounds.size.width, H = self.body.bounds.size.height;
	_table = [[UITableView alloc] initWithFrame:CGRectMake(0, 0, W, H - 52) style:UITableViewStylePlain];
	_table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	_table.backgroundColor = [UIColor clearColor];
	_table.backgroundView = nil;
	_table.separatorStyle = UITableViewCellSeparatorStyleNone;
	_table.dataSource = self;
	_table.delegate = self;
	[self.body addSubview:_table];
	_bar = [[UIView alloc] initWithFrame:CGRectMake(0, H - 52, W, 52)];
	_bar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
	UIImageView *metal = [[UIImageView alloc] initWithImage:[JPStyle glossImage:JPGlossSilver height:52 radius:2 pressed:NO]];
	metal.frame = _bar.bounds;
	metal.autoresizingMask = UIViewAutoresizingFlexibleWidth;
	[_bar addSubview:metal];
	UIImageView *fieldBg = [[UIImageView alloc] initWithImage:[[JPStyle cardImage] resizableImageWithCapInsets:UIEdgeInsetsMake(14, 14, 14, 14)]];
	fieldBg.frame = CGRectMake(8, 7, W - 96, 38);
	fieldBg.autoresizingMask = UIViewAutoresizingFlexibleWidth;
	fieldBg.userInteractionEnabled = YES;
	_field = [[UITextField alloc] initWithFrame:CGRectMake(10, 0, W - 116, 38)];
	_field.autoresizingMask = UIViewAutoresizingFlexibleWidth;
	_field.placeholder = JPT(@"aiHint");
	_field.font = JPFont(16);
	_field.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
	_field.returnKeyType = UIReturnKeySend;
	_field.delegate = self;
	[fieldBg addSubview:_field];
	[_bar addSubview:fieldBg];
	UIButton *send = JPButton(JPT(@"send"), JPGlossGreen, 38, self, @selector(sendTapped));
	send.titleLabel.font = JPBold(14);
	send.frame = CGRectMake(W - 82, 7, 74, 38);
	send.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
	[_bar addSubview:send];
	[self.body addSubview:_bar];
	UIButton *key = JPButton(@"AI ⚙", JPGlossBlue, 32, self, @selector(settings));
	key.titleLabel.font = JPBold(14);
	key.frame = CGRectMake(0, 0, 60, 32);
	self.navBar.rightView = key;
}

- (void)viewDidLoad {
	[super viewDidLoad];
	NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
	[nc addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillShowNotification object:nil];
	[nc addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillHideNotification object:nil];
	[self loadParcels];
	[self scrollDown:NO];
}

- (void)keyboard:(NSNotification *)n {
	BOOL show = [n.name isEqualToString:UIKeyboardWillShowNotification];
	CGRect end = [self.body convertRect:[[n.userInfo objectForKey:UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil];
	_kb = show ? MAX(0, self.body.bounds.size.height - end.origin.y) : 0;
	CGFloat W = self.body.bounds.size.width, H = self.body.bounds.size.height;
	[UIView animateWithDuration:0.25 animations:^{
		self->_bar.frame = CGRectMake(0, H - 52 - self->_kb, W, 52);
		self->_table.frame = CGRectMake(0, 0, W, H - 52 - self->_kb);
	}];
	[self scrollDown:YES];
}

// Current parcels -> a few lines of context for the model.
- (void)loadParcels {
	NSMutableArray *statuses = [JPReceiveStatuses() mutableCopy];
	[statuses addObject:@"RECEVIED"];
	NSMutableArray *lines = [NSMutableArray array];
	__block NSUInteger pending = statuses.count;
	__weak JPChatController *weakSelf = self;
	for (NSString *st in statuses) {
		[[JPAPI shared] parcelsWithStatus:st start:0 length:[st isEqualToString:@"RECEVIED"] ? 3 : 10 completion:^(JPResponse *r) {
			NSArray *rows = [r.data isKindOfClass:[NSDictionary class]] ? [r.data objectForKey:@"rows"] : nil;
			for (NSDictionary *p in [rows isKindOfClass:[NSArray class]] ? rows : nil) {
				NSDictionary *price = [[p objectForKey:@"price"] isKindOfClass:[NSDictionary class]] ? [p objectForKey:@"price"] : nil;
				[lines addObject:[NSString stringWithFormat:@"- %@: %@ (%@), %@, weight %@ kg, pay %@ USD (%@), note: %@",
					JPStr(p, @"mailNo") ?: @"?", JPStatusTitle(st), JPStr(p, @"status") ?: @"", JPFormatDate(JPNum(p, @"createTime"), YES),
					JPStr(p, @"weight") ?: @"?", JPStr(price, @"totalAmountUsd") ?: @"0", JPStr(price, @"status") ?: @"", JPNoteFor(p) ?: @"-"]];
			}
			if (--pending == 0) {
				JPChatController *s = weakSelf;
				if (s) s->_parcels = [lines componentsJoinedByString:@"\n"];
			}
		}];
	}
}

- (NSString *)systemPrompt {
	NSString *lang = [JPLanguage nameFor:[JPLanguage current]];
	return [NSString stringWithFormat:
		@"You are 4S AI, the assistant inside Jana 4S, an unofficial iPhone app (iOS 6-10, iPhone 4/4S/5/5C) for tracking parcels of Jańa Post, "
		@"a Kazakhstan cargo service that delivers orders from Chinese shops (Pinduoduo, Taobao, 1688, JD.com, Temu, Shein) to pickup branches in Kazakhstan. "
		@"Parcel statuses in order: Pending, In stock (China warehouse), On road, Sorting, Send branch (delivering), Branch (ready for pickup), At the courier, Received. "
		@"The user pays delivery in the official Jańa Post app. In Jana 4S: Order tab = parcels by status with notes; Home = China warehouse address to copy into shop apps; "
		@"Pickup = map of branches; Profile = wallet, bonuses, invite friends, lessons, FAQ. Jana 4S is made by an independent developer (TikTok @iphone.4s67, YouTube @iPhone4S.67, Telegram @iphone4s_67) and is not affiliated with Jańa Post. "
		@"Be short, friendly and practical. If you don't know something about Jańa Post rules, say so and suggest support +7 777 027 53 40. "
		@"ALWAYS answer in %@.\n\nThe user's parcels right now:\n%@",
		lang, _parcels.length ? _parcels : @"(not loaded)"];
}

- (void)save {
	while (_msgs.count > 80) [_msgs removeObjectAtIndex:0];
	NSData *d = [NSJSONSerialization dataWithJSONObject:_msgs options:0 error:NULL];
	[d writeToFile:JPChatPath() atomically:YES];
}

- (BOOL)textFieldShouldReturn:(UITextField *)tf {
	[self sendTapped];
	return NO;
}

- (void)sendTapped {
	NSString *t = [_field.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
	if (!t.length || _busy) return;
	NSString *key = [[NSUserDefaults standardUserDefaults] stringForKey:@"jp.aiKey"];
	if (!key.length) {
		JPAlert(JPT(@"aiTitle"), JPT(@"aiNoKey"));
		return;
	}
	_field.text = @"";
	[_msgs addObject:[NSDictionary dictionaryWithObjectsAndKeys:@"user", @"r", t, @"t", nil]];
	[self save];
	_busy = YES;
	[_table reloadData];
	[self scrollDown:YES];
	[self askGemini:key];
}

- (void)askGemini:(NSString *)key {
	NSMutableArray *contents = [NSMutableArray array];
	NSUInteger from = _msgs.count > 20 ? _msgs.count - 20 : 0;
	for (NSUInteger i = from; i < _msgs.count; i++) {
		NSDictionary *m = [_msgs objectAtIndex:i];
		[contents addObject:[NSDictionary dictionaryWithObjectsAndKeys:[m objectForKey:@"r"], @"role",
			[NSArray arrayWithObject:[NSDictionary dictionaryWithObject:[m objectForKey:@"t"] forKey:@"text"]], @"parts", nil]];
	}
	NSDictionary *body = [NSDictionary dictionaryWithObjectsAndKeys:
		[NSDictionary dictionaryWithObject:[NSArray arrayWithObject:[NSDictionary dictionaryWithObject:[self systemPrompt] forKey:@"text"]] forKey:@"parts"], @"systemInstruction",
		contents, @"contents",
		[NSDictionary dictionaryWithObject:[NSNumber numberWithInt:800] forKey:@"maxOutputTokens"], @"generationConfig", nil];
	NSString *url = [NSString stringWithFormat:@"https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-latest:generateContent?key=%@",
		[key stringByAddingPercentEscapesUsingEncoding:NSUTF8StringEncoding]];
	NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:60];
	req.HTTPMethod = @"POST";
	[req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
	req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:NULL];
	__weak JPChatController *weakSelf = self;
	[NSURLConnection sendAsynchronousRequest:req queue:[NSOperationQueue mainQueue] completionHandler:^(NSURLResponse *resp, NSData *data, NSError *error) {
		JPChatController *s = weakSelf;
		if (!s) return;
		s->_busy = NO;
		id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
		NSMutableString *answer = [NSMutableString string];
		NSArray *cands = [json isKindOfClass:[NSDictionary class]] ? [json objectForKey:@"candidates"] : nil;
		if ([cands isKindOfClass:[NSArray class]] && cands.count) {
			NSArray *parts = [[[cands objectAtIndex:0] objectForKey:@"content"] objectForKey:@"parts"];
			for (NSDictionary *p in [parts isKindOfClass:[NSArray class]] ? parts : nil) {
				NSString *tx = [p isKindOfClass:[NSDictionary class]] ? [p objectForKey:@"text"] : nil;
				if ([tx isKindOfClass:[NSString class]]) [answer appendString:tx];
			}
		}
		if (!answer.length) {
			NSString *err = [[json objectForKey:@"error"] isKindOfClass:[NSDictionary class]] ? [[json objectForKey:@"error"] objectForKey:@"message"] : nil;
			JPAlert(JPT(@"error"), err ?: error.localizedDescription ?: @"?");
			[s->_table reloadData];
			return;
		}
		NSString *clean = [[answer stringByReplacingOccurrencesOfString:@"**" withString:@""] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
		[s->_msgs addObject:[NSDictionary dictionaryWithObjectsAndKeys:@"model", @"r", clean, @"t", nil]];
		[s save];
		[s->_table reloadData];
		[s scrollDown:YES];
	}];
}

- (void)settings {
	UIAlertView *a = [[UIAlertView alloc] initWithTitle:JPT(@"aiKeyTitle") message:JPT(@"aiKeyText") delegate:nil cancelButtonTitle:JPT(@"cancel")
		otherButtonTitles:JPT(@"save"), JPT(@"aiClear"), nil];
	a.alertViewStyle = UIAlertViewStylePlainTextInput;
	[a textFieldAtIndex:0].text = [[NSUserDefaults standardUserDefaults] stringForKey:@"jp.aiKey"];
	[a textFieldAtIndex:0].placeholder = @"AIza…";
	__weak JPChatController *weakSelf = self;
	JPAlertBlock(a, ^(NSInteger idx) {
		JPChatController *s = weakSelf;
		if (idx == 1) {
			NSString *k = [[a textFieldAtIndex:0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
			[[NSUserDefaults standardUserDefaults] setObject:k forKey:@"jp.aiKey"];
		} else if (idx == 2 && s) {
			[s->_msgs removeAllObjects];
			[s save];
			[s->_table reloadData];
		}
	});
	[a show];
}

- (void)scrollDown:(BOOL)animated {
	NSInteger n = [self tableView:_table numberOfRowsInSection:0];
	if (n > 0) [_table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:n - 1 inSection:0] atScrollPosition:UITableViewScrollPositionBottom animated:animated];
}

#pragma mark Bubbles

- (NSString *)textAt:(NSInteger)i {
	if (i == 0) return JPT(@"aiHint");
	if (i - 1 < (NSInteger)_msgs.count) return [[_msgs objectAtIndex:(NSUInteger)(i - 1)] objectForKey:@"t"];
	return JPT(@"aiThinking");
}

- (BOOL)mineAt:(NSInteger)i {
	return i > 0 && i - 1 < (NSInteger)_msgs.count && [[[_msgs objectAtIndex:(NSUInteger)(i - 1)] objectForKey:@"r"] isEqualToString:@"user"];
}

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
	return 1 + _msgs.count + (_busy ? 1 : 0);
}

- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
	CGFloat maxW = tv.bounds.size.width * 0.72;
	return [[self textAt:ip.row] sizeWithFont:JPFont(16) constrainedToSize:CGSizeMake(maxW - 24, 4000)].height + 30;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
	UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"b"];
	if (!c) {
		c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"b"];
		c.backgroundColor = [UIColor clearColor];
		c.selectionStyle = UITableViewCellSelectionStyleNone;
		UIView *bg = [[UIView alloc] init];
		bg.backgroundColor = [UIColor clearColor];
		c.backgroundView = bg;
		UIImageView *bubble = [[UIImageView alloc] init];
		bubble.tag = 1;
		[c.contentView addSubview:bubble];
		UILabel *l = [[UILabel alloc] init];
		l.tag = 2;
		l.numberOfLines = 0;
		l.font = JPFont(16);
		l.backgroundColor = [UIColor clearColor];
		[c.contentView addSubview:l];
	}
	NSString *t = [self textAt:ip.row];
	BOOL mine = [self mineAt:ip.row];
	CGFloat W = tv.bounds.size.width, maxW = W * 0.72;
	CGSize s = [t sizeWithFont:JPFont(16) constrainedToSize:CGSizeMake(maxW - 24, 4000)];
	CGFloat bw = s.width + 24, bh = s.height + 18;
	CGFloat x = mine ? W - bw - 10 : 10;
	UIImageView *bubble = (UIImageView *)[c.contentView viewWithTag:1];
	bubble.image = [JPStyle glossImage:mine ? JPGlossGreen : JPGlossSilver height:36 radius:16 pressed:NO];
	bubble.frame = CGRectMake(x, 5, bw, bh);
	UILabel *l = (UILabel *)[c.contentView viewWithTag:2];
	l.frame = CGRectMake(x + 12, 13, s.width, s.height);
	l.text = t;
	l.textColor = mine ? [UIColor whiteColor] : JPHex(0x222222);
	l.font = ip.row == 0 || (ip.row - 1 >= (NSInteger)_msgs.count) ? [UIFont italicSystemFontOfSize:15] : JPFont(16);
	return c;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
	[UIPasteboard generalPasteboard].string = [self textAt:ip.row];
	JPToast(self.view, JPT(@"copied"), @"", nil);
}

@end
