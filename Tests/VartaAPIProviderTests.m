#import <Foundation/Foundation.h>
#import "VartaAPIProvider.h"

@interface VartaAPIProvider (Testing)
- (void)requestPath:(NSString *)path completion:(void (^)(id json, NSError *error))completion;
- (void)parseRegionsJSON:(id)json completion:(VartaRegionsCompletion)completion;
@end

// Only fixture requests are used. Provider initialization does not write its cache.
@interface FixtureAPIProvider : VartaAPIProvider
@property(nonatomic, copy) NSDictionary<NSString *, id> *responses;
@property(nonatomic, copy) NSSet<NSString *> *failingPaths;
@property(nonatomic, copy) NSDictionary<NSString *, VartaRegion *> *fixtureRegions;
@end

@implementation FixtureAPIProvider
- (void)requestPath:(NSString *)path completion:(void (^)(id json, NSError *error))completion {
    id response = self.responses[path];
    NSError *error = [self.failingPaths containsObject:path]
        ? [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorTimedOut userInfo:nil] : nil;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{ completion(response, error); });
}
@end

static NSString * const Earlier = @"2026-09-10T01:00:00Z";
static NSString * const Updated = @"2026-09-10T02:00:00Z";
static NSString * const Later = @"2026-09-10T03:00:00Z";
static NSUInteger checks = 0;

static NSDictionary *Alert(NSString *sourceID, NSString *level, NSString *update) {
    return @{@"regionId": sourceID, @"type": @"AIR", @"lastUpdate": update,
             @"activeAlertLevels": @[@{@"alertLevel": level, @"createdAt": Earlier}]};
}

static NSDictionary *Response(NSString *regionID, NSArray *alerts) {
    return @{@"regionId": regionID, @"lastUpdate": Updated, @"activeAlerts": alerts};
}

static FixtureAPIProvider *Provider(void) {
    FixtureAPIProvider *provider = [[FixtureAPIProvider alloc] init];
    NSDictionary *hierarchy = @{@"states": @[
        @{@"regionId": @"14", @"regionName": @"Київська область", @"regionType": @"State", @"regionChildIds": @[
            @{@"regionId": @"74", @"regionName": @"Вишгородський район", @"regionType": @"District", @"regionChildIds": @[
                @{@"regionId": @"744", @"regionName": @"Вишгородська громада", @"regionType": @"Community"},
                @{@"regionId": @"745", @"regionName": @"Димерська громада", @"regionType": @"Community"}]}]},
        @{@"regionId": @"9", @"regionName": @"Дніпропетровська область", @"regionType": @"State", @"regionChildIds": @[
            @{@"regionId": @"45", @"regionName": @"Павлоградський район", @"regionType": @"District"}]}]};
    [provider parseRegionsJSON:hierarchy completion:^(NSArray<VartaRegion *> *regions, NSError *error) {
        NSCAssert(error == nil && regions.count == 6, @"Fixture hierarchy must load.");
        NSMutableDictionary *byID = [NSMutableDictionary dictionary];
        for (VartaRegion *region in regions) byID[region.regionID] = region;
        provider.fixtureRegions = byID;
    }];
    return provider;
}

static VartaAlertSnapshot *Load(FixtureAPIProvider *provider, NSString *regionID, id selected, id global, BOOL expectError) {
    NSString *path = [@"alerts/" stringByAppendingString:regionID];
    provider.responses = @{path: selected, @"alerts": global};
    dispatch_semaphore_t completed = dispatch_semaphore_create(0);
    __block VartaAlertSnapshot *result = nil;
    __block NSError *resultError = nil;
    [provider loadSnapshotForRegion:provider.fixtureRegions[regionID] completion:^(VartaAlertSnapshot *snapshot, NSError *error) {
        result = snapshot;
        resultError = error;
        dispatch_semaphore_signal(completed);
    }];
    NSCAssert(dispatch_semaphore_wait(completed, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) == 0, @"Snapshot timed out.");
    NSCAssert(expectError ? (result == nil && resultError != nil) : (result != nil && resultError == nil),
              @"Unexpected result for selected=%@ global=%@: %@", selected, global, resultError);
    checks += 1;
    return result;
}

static NSDate *Date(NSString *value) {
    return [[[NSISO8601DateFormatter alloc] init] dateFromString:value];
}

static void CheckStatesAndDates(FixtureAPIProvider *provider) {
    NSDictionary *child = Alert(@"74", @"Yellow", Updated);
    NSArray *selectedClear = @[Response(@"14", @[])];
    VartaAlertSnapshot *snapshot = Load(provider, @"14", selectedClear, @[Response(@"74", @[child])], NO);
    NSCAssert(snapshot.state == VartaAlertStatePartial, @"A child-only alert must be partial, not clear.");
    NSCAssert([snapshot.sourceRegionIDs isEqual:@[@"74"]], @"Only the relevant source should be present.");
    NSCAssert([snapshot.eventDate isEqualToDate:Date(Earlier)], @"Active onset must use level creation, not latest update.");

    NSDictionary *parent = Alert(@"74", @"Red", Updated);
    snapshot = Load(provider, @"744", @[Response(@"744", @[parent])], @[], NO);
    NSCAssert(snapshot.state == VartaAlertStateRed, @"A selected response's inherited parent alert must survive an empty global feed.");
    snapshot = Load(provider, @"744", @[Response(@"744", @[])], @[Response(@"74", @[parent])], NO);
    NSCAssert(snapshot.state == VartaAlertStateRed, @"A global ancestor alert must cover the selected community.");
    snapshot = Load(provider, @"14", @[Response(@"14", @[Alert(@"14", @"Yellow", Updated)])],
                    @[Response(@"74", @[parent])], NO);
    NSCAssert(snapshot.state == VartaAlertStateYellow, @"A red child must not promote a region-wide yellow alert to region-wide red.");

    NSDate *before = [NSDate date];
    snapshot = Load(provider, @"14", selectedClear, @[Response(@"45", @[Alert(@"45", @"Red", Later)])], NO);
    NSDate *after = [NSDate date];
    NSCAssert(snapshot.state == VartaAlertStateClear && snapshot.sourceRegionIDs.count == 0, @"Unrelated alerts must be excluded.");
    NSCAssert([snapshot.eventDate compare:before] != NSOrderedAscending && [snapshot.eventDate compare:after] != NSOrderedDescending,
              @"All-clear time must be observation time, not an old parent or unrelated update.");
    before = [NSDate date];
    snapshot = Load(provider, @"744", @[Response(@"744", @[])], @[], NO);
    NSCAssert(snapshot.state == VartaAlertStateClear && [snapshot.eventDate compare:before] != NSOrderedAscending,
              @"An empty global feed is valid; inherited leaf endings also use observation time.");

    NSMutableDictionary *unrelated = [Response(@"45", @[Alert(@"45", @"Red", Later)]) mutableCopy];
    unrelated[@"lastUpdate"] = @"2027-01-01T00:00:00Z";
    snapshot = Load(provider, @"14", selectedClear, @[unrelated, Response(@"74", @[child])], NO);
    NSCAssert([snapshot.eventDate isEqualToDate:Date(Earlier)], @"Unrelated timestamps must not alter an active onset.");

    NSMutableDictionary *withoutCreation = [child mutableCopy];
    withoutCreation[@"activeAlertLevels"] = @[@{@"alertLevel": @"Yellow"}];
    snapshot = Load(provider, @"14", selectedClear, @[Response(@"74", @[withoutCreation])], NO);
    NSCAssert([snapshot.eventDate isEqualToDate:Date(Updated)], @"Older payloads without level creation must fall back to the alert update.");
}

static void CheckDeduplication(FixtureAPIProvider *provider) {
    NSDictionary *red = Alert(@"14", @"Red", Updated);
    NSDictionary *newerYellow = Alert(@"14", @"Yellow", Later);
    VartaAlertSnapshot *snapshot = Load(provider, @"14", @[Response(@"14", @[red])], @[Response(@"14", @[newerYellow])], NO);
    NSCAssert(snapshot.state == VartaAlertStateYellow && snapshot.sourceRegionIDs.count == 1, @"The latest copy of a source/type must win.");
    snapshot = Load(provider, @"14", @[Response(@"14", @[red])], @[Response(@"14", @[Alert(@"14", @"Yellow", Updated)])], NO);
    NSCAssert(snapshot.state == VartaAlertStateRed, @"Equally recent conflicting levels must retain red.");

    NSDictionary *child = Alert(@"74", @"Yellow", Updated);
    NSArray *feed = @[Response(@"74", @[child]), Response(@"744", @[child]), Response(@"745", @[child])];
    snapshot = Load(provider, @"14", @[Response(@"14", @[])], feed, NO);
    NSString *key = snapshot.eventKey;
    NSCAssert([snapshot.sourceRegionIDs isEqual:@[@"74"]] && [snapshot.alertTypes isEqual:@[@"AIR"]], @"Inherited copies must not multiply source IDs or types.");
    snapshot = Load(provider, @"14", @[Response(@"14", @[])], @[Response(@"74", @[child])], NO);
    NSCAssert([snapshot.eventKey isEqual:key], @"Repeated inherited copies must not change event identity.");
    snapshot = Load(provider, @"14", @[Response(@"14", @[])], feed.reverseObjectEnumerator.allObjects, NO);
    NSCAssert([snapshot.eventKey isEqual:key], @"Global ordering must not change event identity.");
}

static void CheckInvalidPayloads(FixtureAPIProvider *provider) {
    NSArray *validSelected = @[Response(@"14", @[])];
    NSArray *invalidSelected = @[
        @{}, @[], @[@{}],
        @[@{@"regionId": @"14", @"lastUpdate": Updated}],
        @[@{@"regionId": @"14", @"lastUpdate": Updated, @"activeAlerts": NSNull.null}],
        @[Response(@"9", @[])],
        @[Response(@"14", @[]), Response(@"14", @[])],
        @[@{@"regionId": @"14", @"lastUpdate": @"invalid", @"activeAlerts": @[]}],
        @[Response(@"14", @[Alert(@"45", @"Red", Updated)])]
    ];
    for (id selected in invalidSelected) Load(provider, @"14", selected, @[], YES);

    NSArray *invalidGlobal = @[
        @{}, @[NSNull.null], @[@{}],
        @[@{@"regionId": @"74", @"lastUpdate": Updated, @"activeAlerts": NSNull.null}],
        @[Response(@"74", @[NSNull.null])],
        @[Response(@"74", @[@{}])],
        @[Response(@"74", @[Alert(@"999", @"Red", Updated)])],
        @[Response(@"74", @[Alert(@"74", @"Red", @"bad-date")])],
        @[Response(@"74", @[Alert(@"74", @"unknown-level", Updated)])]
    ];
    for (id global in invalidGlobal) Load(provider, @"14", validSelected, global, YES);
    NSMutableDictionary *invalidAlert = [Alert(@"74", @"Red", Updated) mutableCopy];
    invalidAlert[@"activeAlertLevels"] = NSNull.null;
    Load(provider, @"14", validSelected, @[Response(@"74", @[invalidAlert])], YES);
    invalidAlert[@"activeAlertLevels"] = @[NSNull.null];
    Load(provider, @"14", validSelected, @[Response(@"74", @[invalidAlert])], YES);
    invalidAlert[@"activeAlertLevels"] = @[@{@"alertLevel": @"Red", @"createdAt": @"bad-date"}];
    Load(provider, @"14", validSelected, @[Response(@"74", @[invalidAlert])], YES);

    provider.failingPaths = [NSSet setWithObject:@"alerts"];
    Load(provider, @"14", @[Response(@"14", @[Alert(@"14", @"Red", Updated)])], @[], YES);
    provider.failingPaths = [NSSet setWithObject:@"alerts/14"];
    Load(provider, @"14", validSelected, @[Response(@"74", @[Alert(@"74", @"Red", Updated)])], YES);
    provider.failingPaths = nil;
}

int main(void) {
    @autoreleasepool {
        FixtureAPIProvider *provider = Provider();
        CheckStatesAndDates(provider);
        CheckDeduplication(provider);
        CheckInvalidPayloads(provider);
        printf("PASS: %lu API fixture cases (no network, preferences, or cache writes).\n", (unsigned long)checks);
    }
    return 0;
}
