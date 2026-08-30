#import <AppKit/AppKit.h>
#import "VartaRegion.h"

typedef void (^VartaRegionSelection)(VartaRegion *region);

@interface VartaRegionPickerController : NSWindowController
- (instancetype)initWithRegions:(NSArray<VartaRegion *> *)regions selection:(VartaRegionSelection)selection;
@end
