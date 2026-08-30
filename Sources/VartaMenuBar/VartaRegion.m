#import "VartaRegion.h"
#import "VartaLocalization.h"
#import "VartaTransliteration.h"

@implementation VartaRegion

- (instancetype)initWithID:(NSString *)regionID
             ukrainianName:(NSString *)ukrainianName
                englishName:(NSString *)englishName
             ukrainianPath:(NSString *)ukrainianPath
                englishPath:(NSString *)englishPath
                   parentID:(NSString *)parentID
                       type:(VartaRegionType)type
                      depth:(NSInteger)depth {
    self = [super init];
    if (self) {
        _regionID = [regionID copy];
        _ukrainianName = ukrainianName != nil ? [ukrainianName copy] : @"";
        _englishName = englishName.length > 0 ? [englishName copy] : (VartaLatinized(_ukrainianName) ?: _ukrainianName);
        _ukrainianPath = ukrainianPath != nil ? [ukrainianPath copy] : _ukrainianName;
        _englishPath = englishPath.length > 0 ? [englishPath copy] : (VartaLatinized(_ukrainianPath) ?: _englishName);
        _parentID = [parentID copy];
        _type = type;
        _depth = depth;
    }
    return self;
}

- (NSString *)displayName {
    return VartaUseEnglish() ? self.englishPath : self.ukrainianPath;
}

- (NSString *)shortDisplayName {
    return VartaUseEnglish() ? self.englishName : self.ukrainianName;
}

- (NSString *)typeName {
    switch (self.type) {
        case VartaRegionTypeState: {
            NSString *name = self.ukrainianName;
            if ([name hasPrefix:@"м. "] || [name hasPrefix:@"м."]) {
                return VartaUseEnglish() ? @"City" : @"Місто";
            }
            if ([name containsString:@"Республіка"]) {
                return VartaUseEnglish() ? @"Republic" : @"Республіка";
            }
            return VartaUseEnglish() ? @"Oblast" : @"Область";
        }
        case VartaRegionTypeDistrict: return VartaUseEnglish() ? @"District" : @"Район";
        case VartaRegionTypeCommunity: return VartaUseEnglish() ? @"Community" : @"Громада";
        default: return VartaUseEnglish() ? @"Region" : @"Регіон";
    }
}

@end
