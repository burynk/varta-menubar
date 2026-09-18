#import <AppKit/AppKit.h>
#import <ServiceManagement/ServiceManagement.h>
#import <objc/runtime.h>
#import "VartaAppDelegate.h"
#import "VartaAPIProvider.h"
#import "VartaLocalization.h"

@interface VartaAppDelegate (Testing)
- (void)refreshNow;
- (void)startMonitoringRegion:(VartaRegion *)region resetBaseline:(BOOL)reset;
- (void)showRegionPicker;
- (void)setStatusTitle:(NSString *)title symbol:(NSString *)symbol;
- (void)applySnapshot:(VartaAlertSnapshot *)snapshot error:(NSError *)error;
- (void)toggleAutostart;
@end

@interface FakeProvider : NSObject
@property(nonatomic) NSUInteger calls;
@property(nonatomic, copy) VartaRegionsCompletion completion;
@end
@implementation FakeProvider
- (void)loadRegions:(VartaRegionsCompletion)completion {
    self.calls++;
    self.completion = completion;
}
@end

@interface FakeStore : NSObject
@property(nonatomic, copy) NSString *selectedRegionID;
@end
@implementation FakeStore @end

@interface FakeMonitor : NSObject
@property(nonatomic) NSUInteger calls;
@end
@implementation FakeMonitor
- (void)refresh { self.calls++; }
@end

// Avoid opening windows or persisting a selection while exercising app wiring.
@interface TestDelegate : VartaAppDelegate
@property(nonatomic) NSUInteger pickerCalls;
@property(nonatomic) NSUInteger starts;
@end
@implementation TestDelegate
- (void)setStatusTitle:(NSString *)title symbol:(NSString *)symbol {
    (void)title;
    (void)symbol;
}
- (void)showRegionPicker { self.pickerCalls++; }
- (void)startMonitoringRegion:(VartaRegion *)region resetBaseline:(BOOL)reset {
    (void)reset;
    self.starts++;
    [self setValue:region forKey:@"selectedRegion"];
}
@end

@interface FakeService : NSObject
@property(nonatomic) SMAppServiceStatus status;
@property(nonatomic) NSUInteger registrations;
@property(nonatomic) NSUInteger unregistrations;
@end
@implementation FakeService
- (BOOL)registerAndReturnError:(NSError **)error {
    (void)error;
    self.registrations++;
    self.status = SMAppServiceStatusRequiresApproval;
    return YES;
}
- (BOOL)unregisterAndReturnError:(NSError **)error {
    (void)error;
    self.unregistrations++;
    self.status = SMAppServiceStatusNotRegistered;
    return YES;
}
@end

static FakeService *fakeService;
static NSUInteger settingsOpens;

static id MainService(id receiver, SEL selector) {
    (void)receiver;
    (void)selector;
    return fakeService;
}

static void OpenSettings(id receiver, SEL selector) {
    (void)receiver;
    (void)selector;
    settingsOpens++;
}

static void Check(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr, "FAIL: %s\n", message.UTF8String);
        exit(1);
    }
    printf("PASS: %s\n", message.UTF8String);
}

static void Drain(void) {
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:0.03];
    while (until.timeIntervalSinceNow > 0) {
        [NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:until];
    }
}

static TestDelegate *MakeDelegate(FakeProvider **provider) {
    TestDelegate *delegate = [TestDelegate new];
    *provider = [FakeProvider new];
    [delegate setValue:*provider forKey:@"provider"];
    [delegate setValue:[FakeStore new] forKey:@"store"];
    [delegate setValue:[FakeMonitor new] forKey:@"monitor"];
    for (NSString *key in @[@"refreshMenuItem", @"detailMenuItem", @"typesMenuItem", @"checkedMenuItem",
                           @"notificationsMenuItem", @"soundMenuItem", @"autostartMenuItem"]) {
        [delegate setValue:[[NSMenuItem alloc] initWithTitle:@"" action:nil keyEquivalent:@""] forKey:key];
    }
    return delegate;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        FakeProvider *provider;
        TestDelegate *delegate = MakeDelegate(&provider);
        NSMenuItem *refresh = [delegate valueForKey:@"refreshMenuItem"];

        [delegate refreshNow];
        [delegate refreshNow];
        Check(provider.calls == 1 && [refresh.title isEqual:VartaString(@"refreshing")],
              @"manual startup refresh loads regions and coalesces duplicate requests");

        provider.completion(nil, [NSError errorWithDomain:@"Test" code:1 userInfo:nil]);
        Drain();
        NSTimer *retry = [delegate valueForKey:@"regionsRetryTimer"];
        Check(refresh.enabled && [refresh.title isEqual:VartaString(@"refreshNow")] && retry.valid,
              @"startup failure resets Refresh Now and schedules retry");
        Check(CFRunLoopContainsTimer(CFRunLoopGetMain(), (__bridge CFRunLoopTimerRef)retry,
                                    (__bridge CFStringRef)NSEventTrackingRunLoopMode),
              @"region retry remains eligible during menu tracking");

        [retry fire];
        Check(provider.calls == 2 && !retry.valid, @"automatic retry starts a new region request");
        VartaRegion *region = [[VartaRegion alloc] initWithID:@"1"
                                             ukrainianName:@"Київ"
                                                englishName:@"Kyiv"
                                             ukrainianPath:nil
                                                englishPath:nil
                                                   parentID:nil
                                                       type:VartaRegionTypeState
                                                      depth:0];
        [(FakeStore *)[delegate valueForKey:@"store"] setSelectedRegionID:@"1"];
        provider.completion(@[region], nil);
        Drain();
        Check(delegate.starts == 1 && [delegate valueForKey:@"regionsRetryTimer"] == nil,
              @"successful retry restores saved region and cancels retry");

        [delegate refreshNow];
        Check(((FakeMonitor *)[delegate valueForKey:@"monitor"]).calls == 1,
              @"refresh for selected region polls monitor");
        [delegate setValue:nil forKey:@"selectedRegion"];
        [delegate refreshNow];
        Check(delegate.pickerCalls == 1 && refresh.enabled,
              @"refresh without selection reopens picker without getting stuck");

        NSMenuItem *types = [delegate valueForKey:@"typesMenuItem"];
        types.hidden = NO;
        [delegate applySnapshot:nil error:[NSError errorWithDomain:@"Test" code:1 userInfo:nil]];
        Check(types.hidden, @"failed snapshot hides stale alert types");

        // Replace ServiceManagement entry points so tests cannot change login items.
        fakeService = [FakeService new];
        fakeService.status = SMAppServiceStatusRequiresApproval;
        Method mainMethod = class_getClassMethod(SMAppService.class, @selector(mainAppService));
        Method settingsMethod = class_getClassMethod(SMAppService.class, @selector(openSystemSettingsLoginItems));
        IMP savedMain = method_setImplementation(mainMethod, (IMP)MainService);
        IMP savedSettings = method_setImplementation(settingsMethod, (IMP)OpenSettings);

        [delegate toggleAutostart];
        Check(settingsOpens == 1 && fakeService.registrations == 0,
              @"pending login approval opens Settings without re-registering");
        fakeService.status = SMAppServiceStatusNotRegistered;
        [delegate toggleAutostart];
        Check(settingsOpens == 2 && fakeService.registrations == 1,
              @"new registration requiring approval opens Settings");
        fakeService.status = SMAppServiceStatusEnabled;
        [delegate toggleAutostart];
        Check(fakeService.unregistrations == 1, @"enabled launch-at-login unregisters");

        method_setImplementation(mainMethod, savedMain);
        method_setImplementation(settingsMethod, savedSettings);
        return 0;
    }
}
