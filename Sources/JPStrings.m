#import "JPStrings.h"
#import "JPAPI.h"

NSString *const JPLanguageDidChangeNotification = @"JPLanguageDidChange";

// Texts live in Resources/lang_<code>.json (all 8 languages have every key).
static NSDictionary *JPTable(NSString *lang) {
	static NSMutableDictionary *tables;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ tables = [NSMutableDictionary dictionary]; });
	NSDictionary *t = [tables objectForKey:lang];
	if (!t) {
		NSString *path = [[NSBundle mainBundle] pathForResource:[@"lang_" stringByAppendingString:lang] ofType:@"json"];
		NSData *d = path ? [NSData dataWithContentsOfFile:path] : nil;
		t = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:NULL] : nil;
		if (![t isKindOfClass:[NSDictionary class]]) t = [NSDictionary dictionary];
		[tables setObject:t forKey:lang];
	}
	return t;
}

NSString *JPT(NSString *key) {
	NSString *v = [JPTable([JPLanguage current]) objectForKey:key];
	return v ?: ([JPTable(@"en") objectForKey:key] ?: key);
}

@implementation JPLanguage

+ (NSArray *)codes {
	return [NSArray arrayWithObjects:@"kk", @"zh", @"ru", @"en", @"uz", @"ky", @"tg", @"mn", nil];
}

+ (NSString *)nameFor:(NSString *)code {
	NSDictionary *m = [NSDictionary dictionaryWithObjectsAndKeys:@"Қазақша", @"kk", @"中文", @"zh", @"Русский", @"ru", @"English", @"en",
		@"O'zbek", @"uz", @"Кыргызча", @"ky", @"Тоҷикӣ", @"tg", @"Монгол хэл", @"mn", nil];
	return [m objectForKey:code] ?: code;
}

+ (NSString *)flagFor:(NSString *)code {
	NSDictionary *m = [NSDictionary dictionaryWithObjectsAndKeys:@"🇰🇿", @"kk", @"🇨🇳", @"zh", @"🇷🇺", @"ru", @"🇺🇸", @"en",
		@"🇺🇿", @"uz", @"🇰🇬", @"ky", @"🇹🇯", @"tg", @"🇲🇳", @"mn", nil];
	return [m objectForKey:code] ?: @"🏳";
}

+ (NSString *)current {
	return [JPAPI shared].lang ?: @"ru";
}

+ (void)setCurrent:(NSString *)code {
	[JPAPI shared].lang = code;
	[[NSNotificationCenter defaultCenter] postNotificationName:JPLanguageDidChangeNotification object:nil];
}

@end
