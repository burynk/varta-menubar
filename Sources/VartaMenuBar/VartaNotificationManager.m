#import "VartaNotificationManager.h"
#import <AppKit/AppKit.h>
#import "VartaLocalization.h"

@interface VartaNotificationManager ()
@property(nonatomic, assign, readwrite) BOOL permissionKnown;
@property(nonatomic, assign, readwrite) BOOL notificationsEnabled;
@end

@implementation VartaNotificationManager

- (instancetype)init {
    self = [super init];
    if (self) {
        _soundEnabled = [NSUserDefaults.standardUserDefaults objectForKey:@"notificationSoundEnabled"] ? [NSUserDefaults.standardUserDefaults boolForKey:@"notificationSoundEnabled"] : NO;
        UNUserNotificationCenter *center = UNUserNotificationCenter.currentNotificationCenter;
        center.delegate = self;
        [center getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *settings) {
            dispatch_async(dispatch_get_main_queue(), ^{
                self.permissionKnown = settings.authorizationStatus != UNAuthorizationStatusNotDetermined;
                self.notificationsEnabled = settings.authorizationStatus == UNAuthorizationStatusAuthorized || settings.authorizationStatus == UNAuthorizationStatusProvisional;
            });
        }];
    }
    return self;
}

- (void)requestPermission {
    [UNUserNotificationCenter.currentNotificationCenter requestAuthorizationWithOptions:(UNAuthorizationOptionAlert | UNAuthorizationOptionSound | UNAuthorizationOptionBadge) completionHandler:^(BOOL granted, NSError *error) {
        (void)error;
        dispatch_async(dispatch_get_main_queue(), ^{
            self.permissionKnown = YES;
            self.notificationsEnabled = granted;
        });
    }];
}

- (void)openNotificationSettings {
    NSURL *url = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.Notifications-Settings.extension"];
    [[NSWorkspace sharedWorkspace] openURL:url];
}

- (void)notifyAlertStartedForRegion:(VartaRegion *)region snapshot:(VartaAlertSnapshot *)snapshot {
    NSString *regionName = region.shortDisplayName;
    NSString *time = [self formattedTime:snapshot.eventDate];
    NSString *type = snapshot.alertTypes.count > 0 ? [snapshot.alertTypes componentsJoinedByString:@", "] : @"AIR";
    NSString *title = [NSString stringWithFormat:@"%@ — %@", VartaString(@"alertStarted"), regionName];
    NSString *body = [NSString stringWithFormat:VartaString(@"alertReportedAt"), time];
    [self deliverTitle:title subtitle:type body:body identifier:[NSString stringWithFormat:@"start-%@-%@", region.regionID, snapshot.eventKey]];
}

- (void)notifyAlertEndedForRegion:(VartaRegion *)region endedAt:(NSDate *)endedAt startedAt:(NSDate *)startedAt {
    NSString *regionName = region.shortDisplayName;
    NSString *time = [self formattedTime:endedAt];
    NSTimeInterval duration = startedAt != nil ? [endedAt timeIntervalSinceDate:startedAt] : 0;
    NSString *title = [NSString stringWithFormat:@"%@ — %@", VartaString(@"alertEnded"), regionName];
    NSString *body = [NSString stringWithFormat:VartaString(@"alertEndedAt"), time, [self formattedDuration:duration]];
    [self deliverTitle:title subtitle:VartaString(@"noAlert") body:body identifier:[NSString stringWithFormat:@"end-%@-%@", region.regionID, @(endedAt.timeIntervalSince1970)]];
}

- (void)deliverTitle:(NSString *)title subtitle:(NSString *)subtitle body:(NSString *)body identifier:(NSString *)identifier {
    if (!self.notificationsEnabled) return;
    UNMutableNotificationContent *content = [[UNMutableNotificationContent alloc] init];
    content.title = title;
    content.subtitle = subtitle;
    content.body = body;
    content.sound = self.soundEnabled ? UNNotificationSound.defaultSound : nil;
    content.threadIdentifier = @"VartaAlert";
    UNNotificationRequest *request = [UNNotificationRequest requestWithIdentifier:identifier content:content trigger:nil];
    [UNUserNotificationCenter.currentNotificationCenter addNotificationRequest:request withCompletionHandler:nil];
}

- (NSString *)formattedTime:(NSDate *)date {
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.dateStyle = NSDateFormatterShortStyle;
    formatter.timeStyle = NSDateFormatterShortStyle;
    formatter.timeZone = [NSTimeZone timeZoneWithName:@"Europe/Kyiv"];
    return [formatter stringFromDate:date];
}

- (NSString *)formattedDuration:(NSTimeInterval)duration {
    NSInteger seconds = (NSInteger)duration;
    if (seconds < 0) seconds = 0;
    NSInteger hours = seconds / 3600;
    NSInteger minutes = (seconds % 3600) / 60;
    NSInteger remainder = seconds % 60;
    if (hours > 0) return [NSString stringWithFormat:@"%ldh %ldm", (long)hours, (long)minutes];
    if (minutes > 0) return [NSString stringWithFormat:@"%ldm %lds", (long)minutes, (long)remainder];
    return [NSString stringWithFormat:@"%lds", (long)remainder];
}

- (void)userNotificationCenter:(UNUserNotificationCenter *)center willPresentNotification:(UNNotification *)notification withCompletionHandler:(void (^)(UNNotificationPresentationOptions options))completionHandler {
    UNNotificationPresentationOptions options = UNNotificationPresentationOptionBanner | UNNotificationPresentationOptionList;
    if (self.soundEnabled) options |= UNNotificationPresentationOptionSound;
    completionHandler(options);
}

@end
