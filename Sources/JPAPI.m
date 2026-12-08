#import "JPAPI.h"
#import <Security/Security.h>

NSString *const JPAuthExpiredNotification = @"JPAuthExpired";
static NSString *const kBase = @"https://api2.janapost.kz/";
static NSString *const kService = @"com.iphone4s67.jana4s";

#pragma mark - JSON helpers

NSString *JPStr(id dict, NSString *key) {
	if (![dict isKindOfClass:[NSDictionary class]]) return nil;
	id v = [dict objectForKey:key];
	if ([v isKindOfClass:[NSString class]]) return [v length] ? v : nil;
	if ([v isKindOfClass:[NSNumber class]]) return [v stringValue];
	return nil;
}

double JPNum(id dict, NSString *key) {
	if (![dict isKindOfClass:[NSDictionary class]]) return 0;
	id v = [dict objectForKey:key];
	return [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0;
}

id JPFind(id json, NSArray *keys) {
	if ([json isKindOfClass:[NSDictionary class]]) {
		for (NSString *k in keys) {
			id v = [json objectForKey:k];
			if (v && v != [NSNull null]) return v;
		}
		for (id v in [json allValues]) {
			id found = JPFind(v, keys);
			if (found) return found;
		}
	} else if ([json isKindOfClass:[NSArray class]]) {
		for (id v in json) {
			id found = JPFind(v, keys);
			if (found) return found;
		}
	}
	return nil;
}

// A JWT anywhere in the response (preferring keys that look like the access token).
static NSString *JPFindJWT(id json, BOOL refresh) {
	if ([json isKindOfClass:[NSDictionary class]]) {
		for (NSString *k in json) {
			id v = [json objectForKey:k];
			BOOL isRefresh = [[k lowercaseString] rangeOfString:@"refresh"].location != NSNotFound;
			if ([v isKindOfClass:[NSString class]] && isRefresh == refresh && [[k lowercaseString] rangeOfString:@"token"].location != NSNotFound && [v length] > 20) return v;
		}
		for (NSString *k in json) {
			NSString *found = JPFindJWT([json objectForKey:k], refresh);
			if (found) return found;
		}
	} else if ([json isKindOfClass:[NSArray class]]) {
		for (id v in json) {
			NSString *found = JPFindJWT(v, refresh);
			if (found) return found;
		}
	}
	return nil;
}

static NSData *JPBase64URLDecode(NSString *s) {
	static const char *alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
	int map[256];
	for (int i = 0; i < 256; i++) map[i] = -1;
	for (int i = 0; i < 64; i++) map[(unsigned char)alphabet[i]] = i;
	map['+'] = 62;
	map['/'] = 63;
	NSMutableData *out = [NSMutableData data];
	unsigned buf = 0;
	int bits = 0;
	const char *c = [s UTF8String];
	for (; c && *c; c++) {
		int v = map[(unsigned char)*c];
		if (v < 0) continue;
		buf = (buf << 6) | (unsigned)v;
		bits += 6;
		if (bits >= 8) {
			bits -= 8;
			unsigned char byte = (unsigned char)((buf >> bits) & 0xFF);
			[out appendBytes:&byte length:1];
		}
	}
	return out;
}

#pragma mark - Keychain

static NSMutableDictionary *JPKeychainQuery(NSString *account) {
	return [NSMutableDictionary dictionaryWithObjectsAndKeys:
		(__bridge id)kSecClassGenericPassword, (__bridge id)kSecClass,
		kService, (__bridge id)kSecAttrService,
		account, (__bridge id)kSecAttrAccount, nil];
}

// Fallback when the Keychain refuses (fake-signed builds without entitlements):
// a file in Library/ that only this app can read.
static NSString *JPFallbackPath(NSString *account) {
	NSString *lib = [NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES) objectAtIndex:0];
	return [lib stringByAppendingPathComponent:[NSString stringWithFormat:@".jp-%@", account]];
}

static NSString *JPKeychainGetOnly(NSString *account);

static NSString *JPKeychainGet(NSString *account) {
	NSString *v = JPKeychainGetOnly(account);
	if (v.length) return v;
	NSString *f = [NSString stringWithContentsOfFile:JPFallbackPath(account) encoding:NSUTF8StringEncoding error:NULL];
	return f.length ? f : nil;
}

static NSString *JPKeychainGetOnly(NSString *account) {
	NSMutableDictionary *q = JPKeychainQuery(account);
	[q setObject:(__bridge id)kCFBooleanTrue forKey:(__bridge id)kSecReturnData];
	[q setObject:(__bridge id)kSecMatchLimitOne forKey:(__bridge id)kSecMatchLimit];
	CFTypeRef result = NULL;
	if (SecItemCopyMatching((__bridge CFDictionaryRef)q, &result) != errSecSuccess || !result) return nil;
	NSData *d = (__bridge_transfer NSData *)result;
	return [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
}

static void JPKeychainSet(NSString *account, NSString *value) {
	NSMutableDictionary *q = JPKeychainQuery(account);
	SecItemDelete((__bridge CFDictionaryRef)q);
	NSString *path = JPFallbackPath(account);
	if (!value.length) {
		[[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
		return;
	}
	[q setObject:[value dataUsingEncoding:NSUTF8StringEncoding] forKey:(__bridge id)kSecValueData];
	[q setObject:(__bridge id)kSecAttrAccessibleAfterFirstUnlock forKey:(__bridge id)kSecAttrAccessible];
	OSStatus st = SecItemAdd((__bridge CFDictionaryRef)q, NULL);
	// Always keep the file copy too: some jailbreak setups accept SecItemAdd but
	// lose the item after the app is killed.
	[value writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
	(void)st;
}

#pragma mark - Response

@implementation JPResponse

- (NSInteger)code:(NSString *)key {
	id v = [self.json isKindOfClass:[NSDictionary class]] ? [self.json objectForKey:key] : nil;
	return [v respondsToSelector:@selector(integerValue)] ? [v integerValue] : NSIntegerMin;
}

- (BOOL)ok {
	if (self.http < 200 || self.http >= 300 || ![self.json isKindOfClass:[NSDictionary class]]) return NO;
	for (NSString *k in [NSArray arrayWithObjects:@"status", @"result_code", @"code", nil]) {
		NSInteger c = [self code:k];
		if (c != NSIntegerMin) return c == 0 || c == 200;
	}
	id success = [self.json objectForKey:@"success"];
	if ([success respondsToSelector:@selector(boolValue)]) return [success boolValue];
	return YES;
}

- (NSString *)message {
	NSString *m = JPStr(self.json, @"result_msg") ?: JPStr(self.json, @"message") ?: JPStr(self.json, @"msg");
	if (m) return m;
	if (self.error) {
		NSInteger c = self.error.code;
		BOOL tls = [self.error.domain isEqualToString:NSURLErrorDomain] && (c == NSURLErrorSecureConnectionFailed || c == NSURLErrorServerCertificateUntrusted ||
			c == NSURLErrorServerCertificateHasUnknownRoot || c == NSURLErrorServerCertificateHasBadDate || c == NSURLErrorServerCertificateNotYetValid);
		if (tls) return NSLocalizedString(@"Secure connection failed. iOS 9-10 need the ISRG Root X1 certificate installed; iOS 6-8 can't use the server's encryption yet.", nil);
		return self.error.localizedDescription;
	}
	if (self.http) return [NSString stringWithFormat:@"HTTP %d", (int)self.http];
	return @"?";
}

- (id)data {
	id d = [self.json isKindOfClass:[NSDictionary class]] ? [self.json objectForKey:@"data"] : nil;
	return d == [NSNull null] ? nil : d;
}

@end

#pragma mark - API

@implementation JPAPI {
	NSString *_token;
	NSString *_deviceID;
	NSString *_pendingPhone;
	NSOperationQueue *_queue;
	NSMutableArray *_journal;
}

+ (instancetype)shared {
	static JPAPI *s;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ s = [[JPAPI alloc] init]; });
	return s;
}

- (instancetype)init {
	if ((self = [super init])) {
		_journal = [NSMutableArray array];
		_queue = [[NSOperationQueue alloc] init];
		_queue.maxConcurrentOperationCount = 4;
		_token = JPKeychainGet(@"token");
		_deviceID = JPKeychainGet(@"device");
		if (!_deviceID) {
			CFUUIDRef u = CFUUIDCreate(NULL);
			_deviceID = (__bridge_transfer NSString *)CFUUIDCreateString(NULL, u);
			CFRelease(u);
			JPKeychainSet(@"device", _deviceID);
		}
		_lang = [[NSUserDefaults standardUserDefaults] stringForKey:@"jp.lang"] ?: @"ru";
	}
	return self;
}

- (void)setLang:(NSString *)lang {
	_lang = [lang copy];
	[[NSUserDefaults standardUserDefaults] setObject:lang forKey:@"jp.lang"];
}

- (BOOL)loggedIn {
	return _token.length > 0;
}

// The debug box must never show the token: JWTs are masked.
static NSString *JPMasked(NSString *raw) {
	if (raw.length > 6000) raw = [[raw substringToIndex:6000] stringByAppendingString:@"\n…"];
	NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"eyJ[A-Za-z0-9_\\-]+\\.[A-Za-z0-9_\\-]+\\.[A-Za-z0-9_\\-]+" options:0 error:NULL];
	return [re stringByReplacingMatchesInString:raw options:0 range:NSMakeRange(0, raw.length) withTemplate:@"eyJ…(token hidden)"];
}

- (void)post:(NSString *)path body:(NSDictionary *)body completion:(void (^)(JPResponse *))completion {
	NSURL *url = [NSURL URLWithString:[kBase stringByAppendingString:path]];
	NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:30];
	req.HTTPMethod = @"POST";
	NSDictionary *headers = [NSDictionary dictionaryWithObjectsAndKeys:
		@"application/json;charset=UTF-8", @"Content-Type", @"*/*", @"Accept", @"apple", @"appinfo", @"ios", @"appsys",
		@"4.0.51", @"appversion", @"1047", @"appbuildnumber", @"Microapp", @"App-Name", @"mobile-ios", @"Request-Type",
		@"KZ", @"X-Country", _lang ?: @"ru", @"lang", nil];
	for (NSString *h in headers) [req setValue:[headers objectForKey:h] forHTTPHeaderField:h];
	if (_token.length) [req setValue:[@"Bearer " stringByAppendingString:_token] forHTTPHeaderField:@"Authorization"];
	req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body ?: [NSDictionary dictionary] options:0 error:NULL];
	BOOL hadToken = _token.length > 0;
	__weak JPAPI *weakSelf = self;
	[NSURLConnection sendAsynchronousRequest:req queue:_queue completionHandler:^(NSURLResponse *resp, NSData *data, NSError *error) {
		JPResponse *r = [[JPResponse alloc] init];
		r.http = [resp isKindOfClass:[NSHTTPURLResponse class]] ? [(NSHTTPURLResponse *)resp statusCode] : 0;
		r.error = error;
		if (data.length) {
			r.json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
			r.raw = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
		}
		NSString *shown = [NSString stringWithFormat:@"POST /%@\nHTTP %d\n%@", path, (int)r.http, JPMasked(r.raw ?: (error.localizedDescription ?: @""))];
		NSInteger st = [r.json isKindOfClass:[NSDictionary class]] ? [[r.json objectForKey:@"status"] integerValue] : 0;
		// Only the parcel list and the token check decide that the session is over:
		// other endpoints may answer 401 for reasons of their own.
		BOOL core = [path rangeOfString:@"page-by-status"].location != NSNotFound || [path hasSuffix:@"auth/config"];
		BOOL expired = hadToken && core && (r.http == 401 || st == -2);
		dispatch_async(dispatch_get_main_queue(), ^{
			JPAPI *s = weakSelf;
			if (s) {
				s->_lastRaw = shown;
				[s->_journal addObject:shown];
				while (s->_journal.count > 30) [s->_journal removeObjectAtIndex:0];
			}
			if (expired && s.loggedIn) {
				[s logout];
				[[NSNotificationCenter defaultCenter] postNotificationName:JPAuthExpiredNotification object:nil];
			}
			if (completion) completion(r);
		});
	}];
}

- (NSString *)journal {
	return [[[_journal reverseObjectEnumerator] allObjects] componentsJoinedByString:@"\n\n----------\n\n"];
}

- (void)tryRequests:(NSArray *)attempts accept:(BOOL (^)(JPResponse *))accept completion:(void (^)(JPResponse *))completion {
	if (attempts.count == 0) {
		if (completion) completion(nil);
		return;
	}
	NSArray *first = [attempts objectAtIndex:0];
	NSArray *rest = [attempts subarrayWithRange:NSMakeRange(1, attempts.count - 1)];
	__weak JPAPI *weakSelf = self;
	[self post:[first objectAtIndex:0] body:first.count > 1 ? [first objectAtIndex:1] : nil completion:^(JPResponse *r) {
		BOOL good = r.ok && (!accept || accept(r));
		if (good || rest.count == 0) {
			if (completion) completion(r);
			return;
		}
		[weakSelf tryRequests:rest accept:accept completion:completion];
	}];
}

#pragma mark Login

- (void)requestCodeForCountry:(NSString *)countryCode number:(NSString *)number completion:(void (^)(JPResponse *))completion {
	NSCharacterSet *nonDigits = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
	NSString *cc = [[countryCode componentsSeparatedByCharactersInSet:nonDigits] componentsJoinedByString:@""];
	NSString *num = [[number componentsSeparatedByCharactersInSet:nonDigits] componentsJoinedByString:@""];
	if (cc.length && [num hasPrefix:cc] && num.length > 10) num = [num substringFromIndex:cc.length];
	if ([cc isEqualToString:@"7"] && [num hasPrefix:@"8"] && num.length == 11) num = [num substringFromIndex:1];
	// Which spelling the server accepts isn't documented: remembered once found.
	NSString *preferred = [[NSUserDefaults standardUserDefaults] stringForKey:@"jp.phoneFormat"];
	NSMutableArray *formats = [NSMutableArray arrayWithObjects:@"cc", @"+cc", @"local", @"8", nil];
	if (preferred && [formats containsObject:preferred]) {
		[formats removeObject:preferred];
		[formats insertObject:preferred atIndex:0];
	}
	[self tryCode:formats cc:cc num:num completion:completion];
}

- (NSString *)phone:(NSString *)format cc:(NSString *)cc num:(NSString *)num {
	if ([format isEqualToString:@"+cc"]) return [NSString stringWithFormat:@"+%@%@", cc, num];
	if ([format isEqualToString:@"local"]) return num;
	if ([format isEqualToString:@"8"]) return [@"8" stringByAppendingString:num];
	return [cc stringByAppendingString:num];
}

- (void)tryCode:(NSMutableArray *)formats cc:(NSString *)cc num:(NSString *)num completion:(void (^)(JPResponse *))completion {
	NSString *format = [formats objectAtIndex:0];
	NSString *phone = [self phone:format cc:cc num:num];
	NSDictionary *body = [NSDictionary dictionaryWithObjectsAndKeys:phone, @"phone", @"whatsapp", @"type", nil];
	__weak JPAPI *weakSelf = self;
	[self post:@"service/client/auth/get_sms" body:body completion:^(JPResponse *r) {
		JPAPI *s = weakSelf;
		BOOL badFormat = !r.ok && [[r.message lowercaseString] rangeOfString:@"format"].location != NSNotFound;
		if (badFormat && formats.count > 1) {
			[formats removeObjectAtIndex:0];
			[s tryCode:formats cc:cc num:num completion:completion];
			return;
		}
		if (r.ok) {
			s->_pendingPhone = phone;
			[[NSUserDefaults standardUserDefaults] setObject:format forKey:@"jp.phoneFormat"];
		}
		completion(r);
	}];
}

- (void)loginWithCode:(NSString *)code completion:(void (^)(JPResponse *))completion {
	NSDictionary *body = [NSDictionary dictionaryWithObjectsAndKeys:_pendingPhone ?: @"", @"phone", code ?: @"", @"verify_code",
		_deviceID, @"deviceId", _deviceID, @"device_id", nil];
	__weak JPAPI *weakSelf = self;
	[self post:@"service/client/auth/loginbysms" body:body completion:^(JPResponse *r) {
		JPAPI *s = weakSelf;
		if (r.ok) {
			NSString *token = JPFindJWT(r.json, NO);
			if (token) {
				[s useToken:token];
				JPKeychainSet(@"refresh", JPFindJWT(r.json, YES));
			}
		}
		completion(r);
	}];
}

- (void)useToken:(NSString *)token {
	token = [token stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
	if ([token hasPrefix:@"Bearer "]) token = [token substringFromIndex:7];
	_token = token;
	JPKeychainSet(@"token", token);
}

- (void)logout {
	_token = nil;
	JPKeychainSet(@"token", nil);
	JPKeychainSet(@"refresh", nil);
}

- (NSDate *)tokenExpiry {
	NSArray *parts = [_token componentsSeparatedByString:@"."];
	if (parts.count < 2) return nil;
	NSDictionary *payload = [NSJSONSerialization JSONObjectWithData:JPBase64URLDecode([parts objectAtIndex:1]) options:0 error:NULL];
	double exp = JPNum(payload, @"exp");
	return exp > 0 ? [NSDate dateWithTimeIntervalSince1970:exp] : nil;
}

#pragma mark Parcels

- (void)parcelsWithStatus:(NSString *)status start:(NSInteger)start length:(NSInteger)length completion:(void (^)(JPResponse *))completion {
	NSDictionary *sort = [NSDictionary dictionaryWithObjectsAndKeys:@"createTime", @"name", @"DESC", @"orderBy", nil];
	NSDictionary *body = [NSDictionary dictionaryWithObjectsAndKeys:status, @"status", [NSNumber numberWithInteger:length], @"length",
		[NSNumber numberWithInteger:start], @"start", [NSDictionary dictionary], @"filter", [NSArray arrayWithObject:sort], @"sortList", nil];
	[self post:@"service/client/v1/order/page-by-status" body:body completion:completion];
}

@end
