#import <Foundation/Foundation.h>
#import "VartaAlertSnapshot.h"

@interface VartaStateStore : NSObject
@property(nonatomic, copy) NSString *selectedRegionID;
- (NSDictionary *)storedMonitorState;
- (void)saveMonitorState:(NSDictionary *)state;
- (void)clearMonitorState;
@end
