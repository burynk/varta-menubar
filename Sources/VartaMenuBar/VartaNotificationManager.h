#import <Foundation/Foundation.h>
#import <UserNotifications/UserNotifications.h>
#import "VartaAlertSnapshot.h"
#import "VartaRegion.h"

@interface VartaNotificationManager : NSObject <UNUserNotificationCenterDelegate>
@property(nonatomic, assign, readonly) BOOL permissionKnown;
@property(nonatomic, assign, readonly) BOOL notificationsEnabled;
@property(nonatomic, assign) BOOL soundEnabled;
- (void)requestPermission;
- (void)openNotificationSettings;
- (void)notifyAlertStartedForRegion:(VartaRegion *)region snapshot:(VartaAlertSnapshot *)snapshot;
- (void)notifyAlertEndedForRegion:(VartaRegion *)region endedAt:(NSDate *)endedAt startedAt:(NSDate *)startedAt;
@end
