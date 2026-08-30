#import <Foundation/Foundation.h>
#import "VartaRegion.h"
#import "VartaAlertSnapshot.h"

typedef void (^VartaRegionsCompletion)(NSArray<VartaRegion *> *regions, NSError *error);
typedef void (^VartaSnapshotCompletion)(VartaAlertSnapshot *snapshot, NSError *error);

@interface VartaAPIProvider : NSObject
- (void)loadRegions:(VartaRegionsCompletion)completion;
- (void)loadSnapshotForRegion:(VartaRegion *)region completion:(VartaSnapshotCompletion)completion;
@end
