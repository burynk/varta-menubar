#import <Foundation/Foundation.h>
#import "VartaAPIProvider.h"
#import "VartaStateStore.h"
#import "VartaNotificationManager.h"

typedef void (^VartaMonitorUpdate)(VartaAlertSnapshot *snapshot, NSError *error, BOOL isBaseline);

@interface VartaMonitor : NSObject
@property(nonatomic, strong, readonly) VartaRegion *region;
@property(nonatomic, strong, readonly) VartaAlertSnapshot *snapshot;
@property(nonatomic, strong, readonly) NSDate *lastSuccessfulCheck;
@property(nonatomic, assign, readonly) BOOL checking;
@property(nonatomic, copy) VartaMonitorUpdate updateHandler;

- (instancetype)initWithProvider:(VartaAPIProvider *)provider
                            store:(VartaStateStore *)store
                      notifications:(VartaNotificationManager *)notifications;
- (void)startForRegion:(VartaRegion *)region resetBaseline:(BOOL)resetBaseline;
- (void)refresh;
- (void)stop;
@end
