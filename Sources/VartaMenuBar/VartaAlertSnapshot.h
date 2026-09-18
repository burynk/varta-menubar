#import <Foundation/Foundation.h>
#import "VartaRegion.h"

typedef NS_ENUM(NSInteger, VartaAlertState) {
    VartaAlertStateUnknown = -1,
    VartaAlertStateClear = 0,
    VartaAlertStateRed = 1,
    VartaAlertStateYellow = 2,
    VartaAlertStatePartial = 3
};

@interface VartaAlertSnapshot : NSObject
@property(nonatomic, assign, readonly) VartaAlertState state;
@property(nonatomic, strong, readonly) NSDate *eventDate;
@property(nonatomic, copy, readonly) NSString *eventKey;
@property(nonatomic, copy, readonly) NSArray<NSString *> *alertTypes;
@property(nonatomic, copy, readonly) NSArray<NSString *> *sourceRegionIDs;
@property(nonatomic, copy, readonly) NSString *sourceLastUpdate;

- (instancetype)initWithState:(VartaAlertState)state
                     eventDate:(NSDate *)eventDate
                      eventKey:(NSString *)eventKey
                    alertTypes:(NSArray<NSString *> *)alertTypes
               sourceRegionIDs:(NSArray<NSString *> *)sourceRegionIDs
              sourceLastUpdate:(NSString *)sourceLastUpdate;

+ (instancetype)baselineWithState:(VartaAlertState)state
                         eventDate:(NSDate *)eventDate
                          eventKey:(NSString *)eventKey;
@end

FOUNDATION_EXPORT BOOL VartaStateIsKnown(VartaAlertState state);
FOUNDATION_EXPORT BOOL VartaStateIsAlert(VartaAlertState state);
FOUNDATION_EXPORT NSString *VartaAlertStateName(VartaAlertState state);
