#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, VartaRegionType) {
    VartaRegionTypeState,
    VartaRegionTypeDistrict,
    VartaRegionTypeCommunity,
    VartaRegionTypeUnknown
};

@interface VartaRegion : NSObject
@property(nonatomic, copy, readonly) NSString *regionID;
@property(nonatomic, copy, readonly) NSString *ukrainianName;
@property(nonatomic, copy, readonly) NSString *englishName;
@property(nonatomic, copy, readonly) NSString *ukrainianPath;
@property(nonatomic, copy, readonly) NSString *englishPath;
@property(nonatomic, copy, readonly) NSString *parentID;
@property(nonatomic, assign, readonly) VartaRegionType type;
@property(nonatomic, assign, readonly) NSInteger depth;

- (instancetype)initWithID:(NSString *)regionID
                   ukrainianName:(NSString *)ukrainianName
                      englishName:(NSString *)englishName
                   ukrainianPath:(NSString *)ukrainianPath
                      englishPath:(NSString *)englishPath
                         parentID:(NSString *)parentID
                             type:(VartaRegionType)type
                            depth:(NSInteger)depth;

- (NSString *)displayName;
- (NSString *)shortDisplayName;
- (NSString *)typeName;
@end
