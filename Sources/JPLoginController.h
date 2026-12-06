#import "JPUI.h"

// Phone number -> code via WhatsApp/SMS -> token (Keychain). Shows the raw
// server reply under the buttons (step 1 of the spec: field names are checked
// against the real server's answers).
@interface JPLoginController : JPScreen <UITextFieldDelegate, UIAlertViewDelegate>
@property (nonatomic, copy) void (^onLogin)(void);
@end
