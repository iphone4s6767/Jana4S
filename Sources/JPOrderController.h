#import "JPUI.h"

// Order tab: Receive / Send switch, the status list with live counters,
// Received card and "Find lost item".
@interface JPOrderController : JPScreen
- (void)refresh;
@end

// Parcels of one status (page-by-status, 30 per page, pull to refresh).
@interface JPParcelListController : JPScreen <UITableViewDataSource, UITableViewDelegate>
- (instancetype)initWithStatus:(NSString *)status;
@end

// Every field of one parcel; long press on the track number copies it.
@interface JPParcelController : JPScreen
- (instancetype)initWithParcel:(NSDictionary *)parcel;
@end

// Shared formatting.
NSString *JPStatusTitle(NSString *status);
NSString *JPStatusIcon(NSString *status);
NSArray *JPReceiveStatuses(void);    // the 7 in-progress codes (Received is separate)
NSString *JPFormatDate(double ms, BOOL withYear);
NSString *JPMoney(NSString *amount, int digits);

// Parcel notes ("slippers"): local + order/add-note.
NSString *JPNoteFor(NSDictionary *parcel);
void JPEditNote(NSDictionary *parcel, void (^done)(void));
