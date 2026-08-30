#import "VartaAlertSnapshot.h"
#import "VartaLocalization.h"

@implementation VartaAlertSnapshot

- (instancetype)initWithState:(VartaAlertState)state
                     eventDate:(NSDate *)eventDate
                      eventKey:(NSString *)eventKey
                    alertTypes:(NSArray<NSString *> *)alertTypes
               sourceRegionIDs:(NSArray<NSString *> *)sourceRegionIDs
              sourceLastUpdate:(NSString *)sourceLastUpdate {
    self = [super init];
    if (self) {
        _state = state;
        _eventDate = eventDate != nil ? eventDate : [NSDate date];
        _eventKey = eventKey != nil ? [eventKey copy] : @"";
        _alertTypes = alertTypes != nil ? [alertTypes copy] : @[];
        _sourceRegionIDs = sourceRegionIDs != nil ? [sourceRegionIDs copy] : @[];
        _sourceLastUpdate = sourceLastUpdate != nil ? [sourceLastUpdate copy] : @"";
    }
    return self;
}

+ (instancetype)baselineWithState:(VartaAlertState)state
                         eventDate:(NSDate *)eventDate
                          eventKey:(NSString *)eventKey {
    return [[self alloc] initWithState:state eventDate:eventDate eventKey:eventKey alertTypes:@[] sourceRegionIDs:@[] sourceLastUpdate:@""];
}

@end

BOOL VartaStateIsKnown(VartaAlertState state) {
    return state == VartaAlertStateClear || state == VartaAlertStateActive || state == VartaAlertStatePartial;
}

BOOL VartaStateIsAlert(VartaAlertState state) {
    return state == VartaAlertStateActive || state == VartaAlertStatePartial;
}

NSString *VartaAlertStateName(VartaAlertState state) {
    switch (state) {
        case VartaAlertStateClear: return VartaString(@"noAlert");
        case VartaAlertStateActive: return VartaString(@"alert");
        case VartaAlertStatePartial: return VartaString(@"partialAlert");
        default: return VartaString(@"unknown");
    }
}
