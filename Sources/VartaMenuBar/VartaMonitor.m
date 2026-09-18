#import "VartaMonitor.h"

static NSTimeInterval const VartaPollInterval = 30;

@interface VartaMonitor ()
@property(nonatomic, strong, readwrite) VartaRegion *region;
@property(nonatomic, strong, readwrite) VartaAlertSnapshot *snapshot;
@property(nonatomic, strong, readwrite) NSDate *lastSuccessfulCheck;
@property(nonatomic, assign, readwrite) BOOL checking;
@property(nonatomic, strong) VartaAPIProvider *provider;
@property(nonatomic, strong) VartaStateStore *store;
@property(nonatomic, strong) VartaNotificationManager *notifications;
@property(nonatomic, strong) NSTimer *timer;
@property(nonatomic, assign) NSUInteger requestToken;
@property(nonatomic, strong) NSDate *alertStartedAt;
@property(nonatomic, assign) BOOL hasBaseline;
@end

@implementation VartaMonitor

- (instancetype)initWithProvider:(VartaAPIProvider *)provider
                            store:(VartaStateStore *)store
                    notifications:(VartaNotificationManager *)notifications {
    self = [super init];
    if (self) {
        _provider = provider;
        _store = store;
        _notifications = notifications;
    }
    return self;
}

- (void)startForRegion:(VartaRegion *)region resetBaseline:(BOOL)resetBaseline {
    [self stop];
    self.region = region;
    self.snapshot = nil;
    self.lastSuccessfulCheck = nil;
    self.hasBaseline = NO;
    self.alertStartedAt = nil;
    if (!resetBaseline) [self restoreStateForRegion:region];
    [self refresh];
    self.timer = [NSTimer timerWithTimeInterval:VartaPollInterval target:self selector:@selector(refresh) userInfo:nil repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:self.timer forMode:NSRunLoopCommonModes];
}

- (void)stop {
    [self.timer invalidate];
    self.timer = nil;
    self.requestToken += 1;
    self.checking = NO;
}

- (void)refresh {
    if (self.checking || self.region == nil) return;
    self.checking = YES;
    NSUInteger token = ++self.requestToken;
    VartaRegion *requestRegion = self.region;
    [self.provider loadSnapshotForRegion:requestRegion completion:^(VartaAlertSnapshot *snapshot, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (token != self.requestToken || requestRegion != self.region) return;
            self.checking = NO;
            if (snapshot == nil || error != nil) {
                if (self.updateHandler != nil) self.updateHandler(nil, error, NO);
                return;
            }
            BOOL baseline = !self.hasBaseline;
            VartaAlertState previousState = self.snapshot.state;
            VartaAlertState currentState = snapshot.state;
            if (baseline) {
                self.hasBaseline = YES;
                self.alertStartedAt = VartaStateIsAlert(currentState) ? snapshot.eventDate : nil;
            } else if (VartaStateIsKnown(previousState) && VartaStateIsKnown(currentState)) {
                BOOL wasAlert = VartaStateIsAlert(previousState);
                BOOL isAlert = VartaStateIsAlert(currentState);
                if (!wasAlert && isAlert) {
                    self.alertStartedAt = snapshot.eventDate;
                    [self.notifications notifyAlertStartedForRegion:self.region snapshot:snapshot];
                } else if (wasAlert && !isAlert) {
                    [self.notifications notifyAlertEndedForRegion:self.region endedAt:snapshot.eventDate startedAt:self.alertStartedAt];
                    self.alertStartedAt = nil;
                }
            }
            self.snapshot = snapshot;
            self.lastSuccessfulCheck = [NSDate date];
            [self saveState];
            if (self.updateHandler != nil) self.updateHandler(snapshot, nil, baseline);
        });
    }];
}

- (void)restoreStateForRegion:(VartaRegion *)region {
    NSDictionary *state = [self.store storedMonitorState];
    if (![state[@"regionID"] isEqualToString:region.regionID] || ![state[@"hasBaseline"] boolValue]) return;
    NSNumber *stateNumber = state[@"state"];
    NSNumber *eventTimestamp = state[@"eventDate"];
    NSString *eventKey = [state[@"eventKey"] isKindOfClass:NSString.class] ? state[@"eventKey"] : @"";
    if (![stateNumber isKindOfClass:NSNumber.class] || ![eventTimestamp isKindOfClass:NSNumber.class]) return;
    NSDate *eventDate = [NSDate dateWithTimeIntervalSince1970:eventTimestamp.doubleValue];
    self.snapshot = [VartaAlertSnapshot baselineWithState:(VartaAlertState)stateNumber.integerValue eventDate:eventDate eventKey:eventKey];
    self.hasBaseline = YES;
    NSNumber *startedTimestamp = state[@"alertStartedAt"];
    if ([startedTimestamp isKindOfClass:NSNumber.class]) self.alertStartedAt = [NSDate dateWithTimeIntervalSince1970:startedTimestamp.doubleValue];
}

- (void)saveState {
    if (self.region == nil || self.snapshot == nil) return;
    NSMutableDictionary *state = [@{
        @"regionID": self.region.regionID,
        @"hasBaseline": @(self.hasBaseline),
        @"state": @(self.snapshot.state),
        @"eventDate": @([self.snapshot.eventDate timeIntervalSince1970]),
        @"eventKey": self.snapshot.eventKey != nil ? self.snapshot.eventKey : @"",
        @"lastSuccessfulCheck": @([self.lastSuccessfulCheck timeIntervalSince1970])
    } mutableCopy];
    if (self.alertStartedAt != nil) state[@"alertStartedAt"] = @([self.alertStartedAt timeIntervalSince1970]);
    [self.store saveMonitorState:state];
}

@end
