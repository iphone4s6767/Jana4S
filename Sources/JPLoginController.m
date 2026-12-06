#import "JPLoginController.h"
#import "JPAPI.h"
#import "JPStrings.h"

static NSArray *JPCountries(void) {
	// code, flag, name
	return [NSArray arrayWithObjects:
		[NSArray arrayWithObjects:@"+7", @"🇰🇿", @"Қазақстан", nil],
		[NSArray arrayWithObjects:@"+996", @"🇰🇬", @"Кыргызстан", nil],
		[NSArray arrayWithObjects:@"+998", @"🇺🇿", @"O'zbekiston", nil],
		[NSArray arrayWithObjects:@"+992", @"🇹🇯", @"Тоҷикистон", nil],
		[NSArray arrayWithObjects:@"+976", @"🇲🇳", @"Монгол", nil], nil];
}

@implementation JPLoginController {
	UIScrollView *_scroll;
	UIImageView *_logo;
	UIButton *_langButton;
	UILabel *_welcome, *_subtitle;
	UIView *_phoneBox;
	UIButton *_countryButton;
	UITextField *_phoneField;
	UIButton *_checkbox;
	UILabel *_terms;
	UIButton *_mainButton;
	UITextField *_codeField;       // hidden, drives the 6 boxes
	NSMutableArray *_codeBoxes;
	UIButton *_resendButton;
	UITextView *_rawBox;
	UIButton *_tokenButton;
	UIActivityIndicatorView *_spinner;
	NSInteger _country;
	BOOL _agreed;
	BOOL _codeStage;
	NSTimer *_timer;
	NSInteger _secondsLeft;
}

- (instancetype)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
	if ((self = [super initWithNibName:n bundle:b])) {
		self.hidesNavBar = YES;
		_agreed = YES;
		_codeBoxes = [NSMutableArray array];
	}
	return self;
}

- (void)dealloc {
	[_timer invalidate];
}

- (UIColor *)backgroundColor {
	return JPLinenLight();
}

- (UIButton *)silverButton {
	UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
	[b setBackgroundImage:[JPStyle glossImage:JPGlossSilver height:40 radius:20 pressed:NO] forState:UIControlStateNormal];
	[b setBackgroundImage:[JPStyle glossImage:JPGlossSilver height:40 radius:20 pressed:YES] forState:UIControlStateHighlighted];
	[b setTitleColor:JPHex(0x3A3F46) forState:UIControlStateNormal];
	b.titleLabel.font = JPBold(17);
	return b;
}

- (void)loadView {
	[super loadView];
	CGFloat W = self.body.bounds.size.width;
	_scroll = [[UIScrollView alloc] initWithFrame:self.body.bounds];
	_scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	_scroll.alwaysBounceVertical = YES;
	[self.body addSubview:_scroll];
	UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(hideKeyboard)];
	tap.cancelsTouchesInView = NO;
	[_scroll addGestureRecognizer:tap];

	_logo = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"logo"]];
	_logo.frame = CGRectMake(16, 14, 62, 62);
	_logo.layer.cornerRadius = 12;
	_logo.clipsToBounds = YES;
	[_scroll addSubview:_logo];

	_langButton = [self silverButton];
	_langButton.frame = CGRectMake(W - 16 - 140, 24, 140, 40);
	[_langButton addTarget:self action:@selector(pickLanguage) forControlEvents:UIControlEventTouchUpInside];
	[_scroll addSubview:_langButton];

	_welcome = [[UILabel alloc] init];
	_welcome.font = JPBold(32);
	_welcome.textAlignment = NSTextAlignmentCenter;
	_welcome.backgroundColor = [UIColor clearColor];
	_welcome.shadowColor = [UIColor colorWithWhite:1 alpha:0.8];
	_welcome.shadowOffset = CGSizeMake(0, 1);
	[_scroll addSubview:_welcome];
	_subtitle = [[UILabel alloc] init];
	_subtitle.font = JPFont(17);
	_subtitle.textAlignment = NSTextAlignmentCenter;
	_subtitle.backgroundColor = [UIColor clearColor];
	_subtitle.numberOfLines = 2;
	_subtitle.shadowColor = [UIColor colorWithWhite:1 alpha:0.7];
	_subtitle.shadowOffset = CGSizeMake(0, 1);
	[_scroll addSubview:_subtitle];

	// Phone field: silver frame, country capsule on the left.
	_phoneBox = [[UIView alloc] init];
	UIImageView *frame = [[UIImageView alloc] initWithImage:[JPStyle glossImage:JPGlossSilver height:64 radius:14 pressed:NO]];
	frame.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	[_phoneBox addSubview:frame];
	UIView *inner = [[UIView alloc] initWithFrame:CGRectMake(7, 7, 100, 48)];
	inner.backgroundColor = [UIColor whiteColor];
	inner.layer.cornerRadius = 10;
	inner.layer.borderColor = JPHex(0xA9AFB7).CGColor;
	inner.layer.borderWidth = 1;
	inner.autoresizingMask = UIViewAutoresizingFlexibleWidth;
	inner.tag = 5;
	[_phoneBox addSubview:inner];
	_countryButton = [self silverButton];
	[_countryButton addTarget:self action:@selector(pickCountry) forControlEvents:UIControlEventTouchUpInside];
	[_phoneBox addSubview:_countryButton];
	_phoneField = [[UITextField alloc] init];
	_phoneField.font = JPFont(22);
	_phoneField.keyboardType = UIKeyboardTypePhonePad;
	_phoneField.delegate = self;
	_phoneField.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
	[_phoneBox addSubview:_phoneField];
	[_scroll addSubview:_phoneBox];

	_checkbox = [UIButton buttonWithType:UIButtonTypeCustom];
	[_checkbox addTarget:self action:@selector(toggleAgree) forControlEvents:UIControlEventTouchUpInside];
	[_scroll addSubview:_checkbox];
	_terms = [[UILabel alloc] init];
	_terms.font = JPFont(16);
	_terms.numberOfLines = 2;
	_terms.textColor = JPHex(0x2F5E9B);
	_terms.backgroundColor = [UIColor clearColor];
	[_scroll addSubview:_terms];

	// Code entry: 6 boxes driven by one hidden field.
	_codeField = [[UITextField alloc] initWithFrame:CGRectMake(-100, 0, 10, 10)];
	_codeField.keyboardType = UIKeyboardTypeNumberPad;
	_codeField.delegate = self;
	[_codeField addTarget:self action:@selector(codeChanged) forControlEvents:UIControlEventEditingChanged];
	[_scroll addSubview:_codeField];
	for (int i = 0; i < 6; i++) {
		UILabel *l = [[UILabel alloc] init];
		l.font = JPBold(26);
		l.textAlignment = NSTextAlignmentCenter;
		l.backgroundColor = [UIColor whiteColor];
		l.layer.cornerRadius = 8;
		l.layer.borderWidth = 1.5;
		l.layer.borderColor = JPHex(0xA9AFB7).CGColor;
		l.clipsToBounds = YES;
		l.userInteractionEnabled = YES;
		[l addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:_codeField action:@selector(becomeFirstResponder)]];
		[_scroll addSubview:l];
		[_codeBoxes addObject:l];
	}
	_resendButton = [UIButton buttonWithType:UIButtonTypeCustom];
	_resendButton.titleLabel.font = JPFont(16);
	[_resendButton setTitleColor:JPHex(0x2F5E9B) forState:UIControlStateNormal];
	[_resendButton setTitleColor:JPSubTextColor() forState:UIControlStateDisabled];
	[_resendButton addTarget:self action:@selector(resend) forControlEvents:UIControlEventTouchUpInside];
	[_scroll addSubview:_resendButton];

	_mainButton = JPButton(@"", JPGlossGreen, 52, self, @selector(mainTapped));
	[_scroll addSubview:_mainButton];
	_spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
	_spinner.hidesWhenStopped = YES;
	[_mainButton addSubview:_spinner];

	_rawBox = [[UITextView alloc] init];
	_rawBox.editable = NO;
	_rawBox.font = [UIFont fontWithName:@"Courier" size:11];
	_rawBox.backgroundColor = [UIColor colorWithWhite:1 alpha:0.6];
	_rawBox.layer.cornerRadius = 8;
	_rawBox.layer.borderWidth = 1;
	_rawBox.layer.borderColor = JPHex(0xA9AFB7).CGColor;
	_rawBox.hidden = YES;
	[_scroll addSubview:_rawBox];

	_tokenButton = [UIButton buttonWithType:UIButtonTypeCustom];
	_tokenButton.titleLabel.font = JPFont(14);
	[_tokenButton setTitleColor:JPSubTextColor() forState:UIControlStateNormal];
	[_tokenButton addTarget:self action:@selector(pasteToken) forControlEvents:UIControlEventTouchUpInside];
	[_scroll addSubview:_tokenButton];
	[self reloadTexts];
}

- (void)viewDidLoad {
	[super viewDidLoad];
	NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
	[nc addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillShowNotification object:nil];
	[nc addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillHideNotification object:nil];
}

- (void)keyboard:(NSNotification *)n {
	BOOL show = [n.name isEqualToString:UIKeyboardWillShowNotification];
	CGRect end = [self.body convertRect:[[n.userInfo objectForKey:UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil];
	CGFloat kb = show ? MAX(0, self.body.bounds.size.height - end.origin.y) : 0;
	_scroll.contentInset = UIEdgeInsetsMake(0, 0, kb, 0);
	if (show) [_scroll scrollRectToVisible:CGRectInset(_mainButton.frame, 0, -20) animated:YES];
}

- (void)hideKeyboard {
	[self.view endEditing:YES];
}

- (void)reloadTexts {
	NSString *lang = [JPLanguage current];
	[_langButton setTitle:[NSString stringWithFormat:@"%@ %@ ▾", [JPLanguage flagFor:lang], [JPLanguage nameFor:lang]] forState:UIControlStateNormal];
	NSArray *c = [JPCountries() objectAtIndex:(NSUInteger)_country];
	[_countryButton setTitle:[NSString stringWithFormat:@"%@ %@", [c objectAtIndex:1], [c objectAtIndex:0]] forState:UIControlStateNormal];
	_phoneField.placeholder = JPT(@"phone");
	[_checkbox setTitle:_agreed ? @"✔" : @"" forState:UIControlStateNormal];
	[_checkbox setTitleColor:JPGreen() forState:UIControlStateNormal];
	_checkbox.titleLabel.font = JPBold(26);
	[_checkbox setBackgroundImage:[JPStyle glossImage:JPGlossSilver height:36 radius:6 pressed:NO] forState:UIControlStateNormal];
	_terms.text = JPT(@"terms");
	[_tokenButton setTitle:JPT(@"pasteToken") forState:UIControlStateNormal];
	if (_codeStage) {
		_welcome.text = JPT(@"enterCode");
		NSArray *cc = [JPCountries() objectAtIndex:(NSUInteger)_country];
		_subtitle.text = [NSString stringWithFormat:JPT(@"codeSent"), [NSString stringWithFormat:@"%@ %@", [cc objectAtIndex:0], _phoneField.text]];
		[_mainButton setTitle:JPT(@"login") forState:UIControlStateNormal];
	} else {
		_welcome.text = JPT(@"welcome");
		_subtitle.text = JPT(@"enterPhone");
		[_mainButton setTitle:JPT(@"getCode") forState:UIControlStateNormal];
	}
	[self updateResend];
	[self layout];
}

- (void)layout {
	CGFloat W = _scroll.bounds.size.width;
	CGFloat y = MAX(110, floor(_scroll.bounds.size.height * 0.27));
	_welcome.frame = CGRectMake(10, y, W - 20, 40);
	_subtitle.frame = CGRectMake(20, y + 42, W - 40, 44);
	y += 94;
	BOOL code = _codeStage;
	_phoneBox.hidden = code;
	_checkbox.hidden = code;
	_terms.hidden = code;
	_resendButton.hidden = !code;
	for (UILabel *l in _codeBoxes) l.hidden = !code;
	if (!code) {
		_phoneBox.frame = CGRectMake(14, y, W - 28, 64);
		UIView *inner = [_phoneBox viewWithTag:5];
		inner.frame = CGRectMake(7, 7, _phoneBox.bounds.size.width - 14, 48);
		_countryButton.frame = CGRectMake(12, 12, 108, 40);
		_phoneField.frame = CGRectMake(130, 9, _phoneBox.bounds.size.width - 140, 46);
		y += 76;
		_checkbox.frame = CGRectMake(24, y + 2, 36, 36);
		_terms.frame = CGRectMake(70, y, W - 90, 40);
		y += 56;
	} else {
		CGFloat box = 42, gap = floor((W - 40 - box * 6) / 5);
		for (int i = 0; i < 6; i++) ((UILabel *)[_codeBoxes objectAtIndex:i]).frame = CGRectMake(20 + i * (box + gap), y, box, 52);
		y += 64;
		_resendButton.frame = CGRectMake(20, y, W - 40, 28);
		y += 40;
	}
	_mainButton.frame = CGRectMake(14, y, W - 28, 52);
	_spinner.center = CGPointMake(_mainButton.bounds.size.width - 28, 26);
	y += 64;
	_rawBox.frame = CGRectMake(14, y, W - 28, 150);
	if (!_rawBox.hidden) y += 160;
	_tokenButton.frame = CGRectMake(20, y, W - 40, 30);
	y += 40;
	_scroll.contentSize = CGSizeMake(W, MAX(y, _scroll.bounds.size.height));
}

- (void)viewDidLayoutSubviews {
	[super viewDidLayoutSubviews];
	[self layout];
}

#pragma mark Actions

- (void)pickLanguage {
	[self hideKeyboard];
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

- (void)pickCountry {
	[self hideKeyboard];
	NSMutableArray *names = [NSMutableArray array], *flags = [NSMutableArray array];
	for (NSArray *c in JPCountries()) {
		[names addObject:[NSString stringWithFormat:@"%@ %@", [c objectAtIndex:0], [c objectAtIndex:2]]];
		[flags addObject:[c objectAtIndex:1]];
	}
	__weak JPLoginController *weakSelf = self;
	JPShowPicker(self.view, JPT(@"chooseCountry"), names, flags, _country, ^(NSInteger i) {
		JPLoginController *s = weakSelf;
		s->_country = i;
		[s reloadTexts];
	});
}

- (void)toggleAgree {
	_agreed = !_agreed;
	[self reloadTexts];
}

- (void)busy:(BOOL)busy {
	_mainButton.enabled = !busy;
	if (busy) [_spinner startAnimating];
	else [_spinner stopAnimating];
}

- (void)showRaw {
	_rawBox.text = [JPAPI shared].lastRaw;
	_rawBox.hidden = NO;
	[self layout];
}

- (void)mainTapped {
	[self hideKeyboard];
	if (_codeStage) [self login];
	else [self requestCode];
}

- (void)requestCode {
	if (!_agreed) {
		JPAlert(nil, JPT(@"acceptTerms"));
		return;
	}
	if (_phoneField.text.length < 6) {
		[_phoneField becomeFirstResponder];
		return;
	}
	[self busy:YES];
	NSString *code = [[JPCountries() objectAtIndex:(NSUInteger)_country] objectAtIndex:0];
	__weak JPLoginController *weakSelf = self;
	[[JPAPI shared] requestCodeForCountry:code number:_phoneField.text completion:^(JPResponse *r) {
		JPLoginController *s = weakSelf;
		[s busy:NO];
		[s showRaw];
		if (!r.ok) {
			JPAlert(JPT(@"error"), r.message);
			return;
		}
		s->_codeStage = YES;
		s->_codeField.text = @"";
		[s codeChanged];
		[s startTimer];
		[s reloadTexts];
		[s->_codeField becomeFirstResponder];
	}];
}

- (void)resend {
	_codeStage = NO;
	[self requestCode];
}

- (void)login {
	NSString *code = _codeField.text;
	if (code.length < 4) {
		[_codeField becomeFirstResponder];
		return;
	}
	[self busy:YES];
	__weak JPLoginController *weakSelf = self;
	[[JPAPI shared] loginWithCode:code completion:^(JPResponse *r) {
		JPLoginController *s = weakSelf;
		[s busy:NO];
		[s showRaw];
		if (r.ok && [JPAPI shared].loggedIn) {
			if (s.onLogin) s.onLogin();
			return;
		}
		JPAlert(JPT(@"error"), r.ok ? @"No token in the reply (see Server response)" : r.message);
	}];
}

- (void)codeChanged {
	NSString *t = _codeField.text ?: @"";
	if (t.length > 6) t = _codeField.text = [t substringToIndex:6];
	for (NSUInteger i = 0; i < _codeBoxes.count; i++) {
		UILabel *l = [_codeBoxes objectAtIndex:i];
		l.text = i < t.length ? [t substringWithRange:NSMakeRange(i, 1)] : @"";
		l.layer.borderColor = (i == t.length ? JPGreen() : JPHex(0xA9AFB7)).CGColor;
	}
	if (t.length == 6) [self login];
}

- (void)startTimer {
	[_timer invalidate];
	_secondsLeft = 60;
	_timer = [NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(tick) userInfo:nil repeats:YES];
	[self updateResend];
}

- (void)tick {
	if (--_secondsLeft <= 0) {
		[_timer invalidate];
		_timer = nil;
	}
	[self updateResend];
}

- (void)updateResend {
	BOOL wait = _secondsLeft > 0;
	_resendButton.enabled = !wait;
	NSString *t = wait ? [NSString stringWithFormat:JPT(@"resendIn"), [NSString stringWithFormat:@"00:%02d", (int)_secondsLeft]] : JPT(@"resend");
	[_resendButton setTitle:t forState:UIControlStateNormal];
}

- (BOOL)textField:(UITextField *)tf shouldChangeCharactersInRange:(NSRange)range replacementString:(NSString *)s {
	NSCharacterSet *bad = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789 +-()"] invertedSet];
	return [s rangeOfCharacterFromSet:bad].location == NSNotFound;
}

#pragma mark Manual token (fallback from the spec)

- (void)pasteToken {
	UIAlertView *a = [[UIAlertView alloc] initWithTitle:JPT(@"pasteToken") message:JPT(@"pasteTokenHint") delegate:self cancelButtonTitle:JPT(@"cancel") otherButtonTitles:JPT(@"ok"), nil];
	a.alertViewStyle = UIAlertViewStylePlainTextInput;
	[a textFieldAtIndex:0].text = [UIPasteboard generalPasteboard].string;
	[a show];
}

- (void)alertView:(UIAlertView *)alertView didDismissWithButtonIndex:(NSInteger)idx {
	if (idx == alertView.cancelButtonIndex) return;
	NSString *t = [alertView textFieldAtIndex:0].text;
	if (t.length < 20) return;
	[[JPAPI shared] useToken:t];
	if (self.onLogin) self.onLogin();
}

@end
