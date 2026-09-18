#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#import "VartaMonitor.h"

// Replace the system notification center and defaults only inside this executable.
// No real authorization prompt, notification, network request, or state file is used.
@interface TestNotificationSettings : NSObject
@property(nonatomic, assign) UNAuthorizationStatus authorizationStatus;
@end

@implementation TestNotificationSettings
@end

@interface TestNotificationCenter : NSObject
@property(nonatomic, weak) id delegate;
@property(nonatomic, assign) UNAuthorizationStatus status;
@property(nonatomic, assign) NSUInteger deliveryCount;
@property(nonatomic, assign) BOOL holdSettings;
@property(nonatomic, strong) NSMutableArray *heldSettingsCompletions;
@end

@implementation TestNotificationCenter

- (instancetype)init {
    self = [super init];
    if (self) _heldSettingsCompletions = [NSMutableArray array];
    return self;
}

- (void)getNotificationSettingsWithCompletionHandler:(void (^)(UNNotificationSettings *))completion {
    TestNotificationSettings *settings = [TestNotificationSettings new];
    settings.authorizationStatus = self.status;
    void (^reply)(void) = ^{ completion((UNNotificationSettings *)settings); };
    if (self.holdSettings) {
        [self.heldSettingsCompletions addObject:[reply copy]];
    } else {
        reply();
    }
}

- (void)requestAuthorizationWithOptions:(UNAuthorizationOptions)options
                    completionHandler:(void (^)(BOOL, NSError *))completion {
    (void)options;
    self.status = UNAuthorizationStatusAuthorized;
    completion(YES, nil);
}

- (void)addNotificationRequest:(UNNotificationRequest *)request
        withCompletionHandler:(void (^)(NSError *))completion {
    (void)request;
    self.deliveryCount += 1;
    if (completion != nil) completion(nil);
}

@end

@interface TestUserDefaults : NSObject
@end

@implementation TestUserDefaults
- (id)objectForKey:(NSString *)key { (void)key; return nil; }
- (BOOL)boolForKey:(NSString *)key { (void)key; return NO; }
@end

static TestNotificationCenter *testCenter;
static TestUserDefaults *testDefaults;

@interface UNUserNotificationCenter (VartaMonitorTests)
+ (id)vartaTestNotificationCenter;
@end

@implementation UNUserNotificationCenter (VartaMonitorTests)
+ (id)vartaTestNotificationCenter { return testCenter; }
@end

@interface NSUserDefaults (VartaMonitorTests)
+ (id)vartaTestUserDefaults;
@end

@implementation NSUserDefaults (VartaMonitorTests)
+ (id)vartaTestUserDefaults { return testDefaults; }
@end

@interface TestSnapshotProvider : NSObject
@property(nonatomic, copy) VartaSnapshotCompletion pending;
@property(nonatomic, assign) NSUInteger requestCount;
@end

@implementation TestSnapshotProvider

- (void)loadSnapshotForRegion:(VartaRegion *)region completion:(VartaSnapshotCompletion)completion {
    (void)region;
    self.requestCount += 1;
    self.pending = completion;
}

@end

@interface TestStateStore : NSObject
@property(nonatomic, copy) NSDictionary *state;
@end

@implementation TestStateStore
- (NSDictionary *)storedMonitorState { return self.state; }
- (void)saveMonitorState:(NSDictionary *)state { self.state = state; }
@end

static NSUInteger assertionCount;

static void Check(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"FAIL: %@", message);
        exit(EXIT_FAILURE);
    }
    assertionCount += 1;
    NSLog(@"PASS: %@", message);
}

static void RunLoopUntil(NSString *mode, BOOL (^finished)(void)) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:1];
    while (!finished() && deadline.timeIntervalSinceNow > 0) {
        [[NSRunLoop mainRunLoop] runMode:mode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.005]];
    }
}

static void DrainMainQueue(void) {
    // Monitor completions can enqueue a second completion for notification settings.
    for (NSUInteger turn = 0; turn < 2; turn++) {
        __block BOOL finished = NO;
        dispatch_async(dispatch_get_main_queue(), ^{ finished = YES; });
        RunLoopUntil(NSDefaultRunLoopMode, ^BOOL { return finished; });
        if (!finished) {
            NSLog(@"FAIL: timed out draining the main queue");
            exit(EXIT_FAILURE);
        }
    }
}

static VartaAlertSnapshot *Snapshot(VartaAlertState state, NSTimeInterval timestamp) {
    return [[VartaAlertSnapshot alloc] initWithState:state
                                         eventDate:[NSDate dateWithTimeIntervalSince1970:timestamp]
                                          eventKey:[NSString stringWithFormat:@"%ld-%f", (long)state, timestamp]
                                        alertTypes:@[@"AIR"]
                                   sourceRegionIDs:@[@"1"]
                                  sourceLastUpdate:@""];
}

static VartaRegion *Region(NSString *regionID) {
    return [[VartaRegion alloc] initWithID:regionID
                           ukrainianName:@"Київ"
                             englishName:@"Kyiv"
                           ukrainianPath:@"Київ"
                             englishPath:@"Kyiv"
                                parentID:nil
                                    type:VartaRegionTypeState
                                   depth:0];
}

static void CompletePoll(TestSnapshotProvider *provider, VartaAlertState state, NSTimeInterval timestamp) {
    provider.pending(Snapshot(state, timestamp), nil);
    DrainMainQueue();
}

static void TestPollingModes(VartaMonitor *monitor, TestSnapshotProvider *provider) {
    // Advance this timer instead of waiting for the production 30-second interval.
    NSTimer *timer = [monitor valueForKey:@"timer"];
    BOOL defaultMode = CFRunLoopContainsTimer(CFRunLoopGetMain(), (__bridge CFRunLoopTimerRef)timer,
                                             (__bridge CFStringRef)NSDefaultRunLoopMode);
    BOOL eventMode = CFRunLoopContainsTimer(CFRunLoopGetMain(), (__bridge CFRunLoopTimerRef)timer,
                                           (__bridge CFStringRef)NSEventTrackingRunLoopMode);
    Check(defaultMode && eventMode, @"polling timer is registered during menu tracking");

    NSUInteger requestsBefore = provider.requestCount;
    timer.fireDate = [NSDate date];
    RunLoopUntil(NSEventTrackingRunLoopMode, ^BOOL { return provider.requestCount > requestsBefore; });
    Check(provider.requestCount == requestsBefore + 1, @"poll fires while status menu run-loop mode is active");
    CompletePoll(provider, VartaAlertStateClear, 600);

    requestsBefore = provider.requestCount;
    timer.fireDate = [NSDate date];
    RunLoopUntil(NSModalPanelRunLoopMode, ^BOOL { return provider.requestCount > requestsBefore; });
    Check(provider.requestCount == requestsBefore + 1, @"poll fires while modal panel run-loop mode is active");
    CompletePoll(provider, VartaAlertStateClear, 600);
}

static void TestMonitorTransitions(void) {
    testCenter.status = UNAuthorizationStatusAuthorized;
    VartaNotificationManager *notifications = [VartaNotificationManager new];
    DrainMainQueue();
    TestSnapshotProvider *provider = [TestSnapshotProvider new];
    TestStateStore *store = [TestStateStore new];
    VartaMonitor *monitor = [[VartaMonitor alloc] initWithProvider:(VartaAPIProvider *)provider
                                                          store:(VartaStateStore *)store
                                                  notifications:notifications];
    VartaRegion *firstRegion = Region(@"1");

    [monitor startForRegion:firstRegion resetBaseline:YES];
    CompletePoll(provider, VartaAlertStateRed, 100);
    Check(testCenter.deliveryCount == 0, @"first active snapshot is silent");

    [monitor refresh];
    CompletePoll(provider, VartaAlertStateClear, 200);
    Check(testCenter.deliveryCount == 1, @"baseline alert to clear sends one end notification");

    [monitor refresh];
    CompletePoll(provider, VartaAlertStateClear, 200);
    Check(testCenter.deliveryCount == 1, @"unchanged clear state is deduplicated");

    [monitor refresh];
    provider.pending(nil, [NSError errorWithDomain:@"VartaMonitorTests" code:1 userInfo:nil]);
    DrainMainQueue();
    [monitor refresh];
    CompletePoll(provider, VartaAlertStateRed, 300);
    Check(testCenter.deliveryCount == 2, @"failed poll preserves transition history");

    [monitor refresh];
    VartaSnapshotCompletion obsolete = provider.pending;
    [monitor startForRegion:Region(@"2") resetBaseline:YES];
    obsolete(Snapshot(VartaAlertStateClear, 400), nil);
    DrainMainQueue();
    Check(testCenter.deliveryCount == 2 && monitor.snapshot == nil && monitor.checking,
          @"region change ignores obsolete completion");
    CompletePoll(provider, VartaAlertStateClear, 400);
    Check(testCenter.deliveryCount == 2, @"region change establishes new silent baseline");

    [monitor stop];
    [monitor startForRegion:firstRegion resetBaseline:NO];
    CompletePoll(provider, VartaAlertStateRed, 500);
    Check(testCenter.deliveryCount == 2, @"mismatched persisted region does not reuse baseline");

    [monitor stop];
    [monitor startForRegion:firstRegion resetBaseline:NO];
    CompletePoll(provider, VartaAlertStateClear, 600);
    Check(testCenter.deliveryCount == 3, @"matching persisted baseline resumes transition detection");

    TestPollingModes(monitor, provider);
    [monitor stop];
}

static void TestExternalPermissionChanges(void) {
    testCenter.status = UNAuthorizationStatusDenied;
    VartaNotificationManager *manager = [VartaNotificationManager new];
    DrainMainQueue();
    Check(!manager.notificationsEnabled, @"initial denied authorization is observed");

    VartaRegion *region = Region(@"1");
    NSUInteger deliveriesBefore = testCenter.deliveryCount;
    testCenter.status = UNAuthorizationStatusAuthorized;
    [manager notifyAlertStartedForRegion:region snapshot:Snapshot(VartaAlertStateRed, 700)];
    DrainMainQueue();
    Check(testCenter.deliveryCount == deliveriesBefore + 1 && manager.notificationsEnabled,
          @"permission granted externally permits delivery without restart");

    testCenter.status = UNAuthorizationStatusDenied;
    [manager notifyAlertStartedForRegion:region snapshot:Snapshot(VartaAlertStateRed, 800)];
    DrainMainQueue();
    Check(testCenter.deliveryCount == deliveriesBefore + 1 && !manager.notificationsEnabled,
          @"permission revoked externally suppresses delivery");

    testCenter.status = UNAuthorizationStatusProvisional;
    [manager notifyAlertStartedForRegion:region snapshot:Snapshot(VartaAlertStateRed, 900)];
    DrainMainQueue();
    Check(testCenter.deliveryCount == deliveriesBefore + 2 && manager.notificationsEnabled,
          @"provisional permission permits delivery");

    __block BOOL refreshedOnMain = NO;
    [manager refreshPermissionWithCompletion:^{ refreshedOnMain = NSThread.isMainThread; }];
    DrainMainQueue();
    Check(refreshedOnMain, @"public status refresh completes on main thread");
}

static void TestPermissionQueryOrdering(void) {
    testCenter.holdSettings = YES;
    testCenter.status = UNAuthorizationStatusNotDetermined;
    VartaNotificationManager *manager = [VartaNotificationManager new];
    [manager requestPermission];
    DrainMainQueue();
    Check(testCenter.heldSettingsCompletions.count == 2,
          @"initial and post-authorization settings requests captured");

    void (^older)(void) = testCenter.heldSettingsCompletions[0];
    void (^newer)(void) = testCenter.heldSettingsCompletions[1];
    newer();
    DrainMainQueue();
    Check(manager.permissionKnown && manager.notificationsEnabled,
          @"fresh authorization query updates cached status");
    older();
    DrainMainQueue();
    Check(manager.permissionKnown && manager.notificationsEnabled,
          @"late initialization callback cannot overwrite granted permission");

    [testCenter.heldSettingsCompletions removeAllObjects];
    testCenter.status = UNAuthorizationStatusDenied;
    __block BOOL menuObservedDenial = NO;
    [manager refreshPermissionWithCompletion:^{ menuObservedDenial = !manager.notificationsEnabled; }];
    testCenter.status = UNAuthorizationStatusAuthorized;
    [manager notifyAlertStartedForRegion:Region(@"1") snapshot:Snapshot(VartaAlertStateRed, 1000)];

    void (^menuRefresh)(void) = testCenter.heldSettingsCompletions[0];
    void (^deliveryRefresh)(void) = testCenter.heldSettingsCompletions[1];
    menuRefresh();
    DrainMainQueue();
    Check(menuObservedDenial, @"menu refresh applies completed status while a delivery query is pending");

    NSUInteger deliveriesBefore = testCenter.deliveryCount;
    deliveryRefresh();
    DrainMainQueue();
    Check(manager.notificationsEnabled && testCenter.deliveryCount == deliveriesBefore + 1,
          @"later delivery query applies new permission and delivers");
    [testCenter.heldSettingsCompletions removeAllObjects];
    testCenter.holdSettings = NO;
}

int main(void) {
    @autoreleasepool {
        // Reproduce AppKit's common modes without opening an application or window.
        CFRunLoopAddCommonMode(CFRunLoopGetMain(), (__bridge CFStringRef)NSEventTrackingRunLoopMode);
        CFRunLoopAddCommonMode(CFRunLoopGetMain(), (__bridge CFStringRef)NSModalPanelRunLoopMode);
        testCenter = [TestNotificationCenter new];
        testDefaults = [TestUserDefaults new];
        Method centerMethod = class_getClassMethod(UNUserNotificationCenter.class, @selector(currentNotificationCenter));
        Method testCenterMethod = class_getClassMethod(UNUserNotificationCenter.class, @selector(vartaTestNotificationCenter));
        Method defaultsMethod = class_getClassMethod(NSUserDefaults.class, @selector(standardUserDefaults));
        Method testDefaultsMethod = class_getClassMethod(NSUserDefaults.class, @selector(vartaTestUserDefaults));
        method_exchangeImplementations(centerMethod, testCenterMethod);
        method_exchangeImplementations(defaultsMethod, testDefaultsMethod);

        TestMonitorTransitions();
        TestExternalPermissionChanges();
        TestPermissionQueryOrdering();

        method_exchangeImplementations(defaultsMethod, testDefaultsMethod);
        method_exchangeImplementations(centerMethod, testCenterMethod);
        NSLog(@"Varta monitor tests: %lu assertions passed", (unsigned long)assertionCount);
    }
    return EXIT_SUCCESS;
}
