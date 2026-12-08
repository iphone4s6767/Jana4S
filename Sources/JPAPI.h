#import <Foundation/Foundation.h>

// Jańa Post API client (https://api2.janapost.kz, see JP_Track_API.md).
// Every call is a POST with a JSON body and the official app's headers.
// The phone number, code and token go only to api2.janapost.kz and are never logged.

extern NSString *const JPAuthExpiredNotification;   // token rejected -> back to login

@interface JPResponse : NSObject
@property (nonatomic, assign) NSInteger http;        // HTTP status (0 = no connection)
@property (nonatomic, strong) id json;               // parsed body (nil if not JSON)
@property (nonatomic, copy) NSString *raw;           // body as text (shown in the debug box)
@property (nonatomic, strong) NSError *error;        // transport error
@property (nonatomic, readonly) BOOL ok;             // status/result_code == 0 and HTTP 2xx
@property (nonatomic, readonly) NSString *message;   // server message or a readable error
@property (nonatomic, readonly) id data;             // json["data"]
@end

@interface JPAPI : NSObject
+ (instancetype)shared;

@property (nonatomic, readonly) BOOL loggedIn;
@property (nonatomic, copy) NSString *lang;          // kk zh ru en uz ky tg mn
@property (nonatomic, copy, readonly) NSString *lastRaw;   // last response text (debug box)

- (void)post:(NSString *)path body:(NSDictionary *)body completion:(void (^)(JPResponse *r))completion;

// Undocumented endpoints: tries [path, body] pairs in order until one answers OK
// (and `accept`, if given, likes the reply). Completion gets the last reply.
- (void)tryRequests:(NSArray *)attempts accept:(BOOL (^)(JPResponse *r))accept completion:(void (^)(JPResponse *r))completion;

// Last ~30 replies (token masked) for Settings -> Server log.
- (NSString *)journal;

// Login by code. The phone is "+<country code>" + national number; the right
// format for the server is found automatically and remembered.
- (void)requestCodeForCountry:(NSString *)countryCode number:(NSString *)number completion:(void (^)(JPResponse *r))completion;
- (void)loginWithCode:(NSString *)code completion:(void (^)(JPResponse *r))completion;
- (void)useToken:(NSString *)token;                  // manual token (fallback)
- (void)logout;
- (NSDate *)tokenExpiry;

// Parcels.
- (void)parcelsWithStatus:(NSString *)status start:(NSInteger)start length:(NSInteger)length completion:(void (^)(JPResponse *r))completion;
@end

// JSON helpers tolerant to the server's mixed types.
NSString *JPStr(id dict, NSString *key);
double JPNum(id dict, NSString *key);
id JPFind(id json, NSArray *keys);        // first value found for any of the keys, searching nested
