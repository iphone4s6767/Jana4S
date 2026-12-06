#import <Foundation/Foundation.h>

// In-app texts. Interface languages: English and Russian are complete; the other
// six (kk zh uz ky tg mn) are selectable — server content then comes in that
// language (header `lang`), and app labels fall back to English until translated.
extern NSString *const JPLanguageDidChangeNotification;

NSString *JPT(NSString *key);

@interface JPLanguage : NSObject
+ (NSArray *)codes;                       // kk zh ru en uz ky tg mn (order of the picker)
+ (NSString *)nameFor:(NSString *)code;   // "Қазақша", "中文", ...
+ (NSString *)flagFor:(NSString *)code;   // emoji flag
+ (NSString *)current;
+ (void)setCurrent:(NSString *)code;
@end
