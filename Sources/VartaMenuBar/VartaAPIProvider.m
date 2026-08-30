#import "VartaAPIProvider.h"
#import "VartaTransliteration.h"

static NSString * const VartaAPIBaseURL = @"https://siren.pp.ua/api/v3";
static NSTimeInterval const VartaRequestTimeout = 15;

@interface VartaAPIProvider ()
@property(nonatomic, strong) NSURLSession *session;
@property(nonatomic, strong) NSMutableDictionary<NSString *, VartaRegion *> *regionsByID;
@property(nonatomic, strong) NSURL *regionsCacheURL;
@end

@implementation VartaAPIProvider

- (instancetype)init {
    self = [super init];
    if (self) {
        NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        configuration.timeoutIntervalForRequest = VartaRequestTimeout;
        configuration.timeoutIntervalForResource = VartaRequestTimeout + 5;
        configuration.HTTPAdditionalHeaders = @{
            @"Accept": @"application/json",
            @"Accept-Encoding": @"gzip, deflate",
            @"User-Agent": @"VartaMenuBar/1.0 (macOS)"
        };
        _session = [NSURLSession sessionWithConfiguration:configuration];

        _regionsByID = [NSMutableDictionary dictionary];
        NSURL *cacheDirectory = [[[NSFileManager defaultManager] URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"Varta Menu Bar" isDirectory:YES];
        [[NSFileManager defaultManager] createDirectoryAtURL:cacheDirectory withIntermediateDirectories:YES attributes:nil error:nil];
        _regionsCacheURL = [cacheDirectory URLByAppendingPathComponent:@"regions.json"];
    }
    return self;
}

- (void)loadRegions:(VartaRegionsCompletion)completion {
    [self requestPath:@"regions" completion:^(id json, NSError *error) {
        if (error != nil) {
            NSData *cachedData = [NSData dataWithContentsOfURL:self.regionsCacheURL];
            id cachedJSON = cachedData != nil ? [NSJSONSerialization JSONObjectWithData:cachedData options:0 error:nil] : nil;
            if (cachedJSON != nil) {
                [self parseRegionsJSON:cachedJSON completion:completion];
            } else {
                completion(nil, error);
            }
            return;
        }
        NSData *cacheData = [NSJSONSerialization dataWithJSONObject:json options:0 error:nil];
        [cacheData writeToURL:self.regionsCacheURL options:NSDataWritingAtomic error:nil];
        [self parseRegionsJSON:json completion:completion];
    }];
}

- (void)parseRegionsJSON:(id)json completion:(VartaRegionsCompletion)completion {
        NSDictionary *container = [json isKindOfClass:NSDictionary.class] ? json : nil;
        NSArray *states = [container[@"states"] isKindOfClass:NSArray.class] ? container[@"states"] : nil;
        if (states == nil) {
            completion(nil, [self errorWithDescription:@"The regions response had an unexpected format."]);
            return;
        }

        NSMutableArray<VartaRegion *> *regions = [NSMutableArray array];
        [self.regionsByID removeAllObjects];
        for (NSDictionary *state in states) {
            [self appendRegionDictionary:state parent:nil parentUkrainianPath:@"" parentEnglishPath:@"" depth:0 toArray:regions];
        }
        if (regions.count == 0) {
            completion(nil, [self errorWithDescription:@"The regions response was empty."]);
        } else {
            completion(regions, nil);
        }
}

- (void)loadSnapshotForRegion:(VartaRegion *)region completion:(VartaSnapshotCompletion)completion {
    NSString *path = [NSString stringWithFormat:@"alerts/%@", region.regionID];
    [self requestPath:path completion:^(id json, NSError *error) {
        if (error != nil) {
            completion(nil, error);
            return;
        }
        if (![json isKindOfClass:NSArray.class] || [(NSArray *)json count] == 0) {
            completion(nil, [self errorWithDescription:@"The alert response had an unexpected format."]);
            return;
        }

        NSDictionary *regionResponse = [(NSArray *)json firstObject];
        if (![regionResponse isKindOfClass:NSDictionary.class]) {
            completion(nil, [self errorWithDescription:@"The alert response had an unexpected region."]);
            return;
        }

        NSArray *alerts = [regionResponse[@"activeAlerts"] isKindOfClass:NSArray.class] ? regionResponse[@"activeAlerts"] : @[];
        NSMutableArray<NSString *> *types = [NSMutableArray array];
        NSMutableArray<NSString *> *sourceIDs = [NSMutableArray array];
        NSMutableArray<NSString *> *eventParts = [NSMutableArray array];
        NSDate *latestDate = nil;
        BOOL containsSelectedRegion = NO;
        BOOL containsChildRegion = NO;
        BOOL containsAncestorRegion = NO;

        for (NSDictionary *alert in alerts) {
            if (![alert isKindOfClass:NSDictionary.class]) continue;
            NSString *sourceID = [self stringValue:alert[@"regionId"]];
            NSString *type = [self stringValue:alert[@"type"]].uppercaseString;
            NSString *lastUpdate = [self stringValue:alert[@"lastUpdate"]];
            if (sourceID.length > 0) [sourceIDs addObject:sourceID];
            if (type.length > 0 && ![types containsObject:type]) [types addObject:type];
            if (sourceID.length > 0 || type.length > 0 || lastUpdate.length > 0) {
                [eventParts addObject:[NSString stringWithFormat:@"%@/%@/%@", sourceID, type, lastUpdate]];
            }
            NSDate *date = [self dateFromISO8601:lastUpdate];
            if (date != nil && (latestDate == nil || [date compare:latestDate] == NSOrderedDescending)) latestDate = date;
            if ([sourceID isEqualToString:region.regionID]) {
                containsSelectedRegion = YES;
            } else if ([self regionID:sourceID isDescendantOf:region.regionID]) {
                containsChildRegion = YES;
            } else if ([self regionID:sourceID isAncestorOf:region.regionID]) {
                containsAncestorRegion = YES;
            }
        }

        NSString *responseLastUpdate = [self stringValue:regionResponse[@"lastUpdate"]];
        NSDate *responseDate = [self dateFromISO8601:responseLastUpdate];
        if (responseDate != nil && (latestDate == nil || [responseDate compare:latestDate] == NSOrderedDescending)) latestDate = responseDate;
        if (latestDate == nil) latestDate = [NSDate date];

        VartaAlertState state = VartaAlertStateClear;
        if (alerts.count > 0) {
            if (containsSelectedRegion || containsAncestorRegion) {
                state = VartaAlertStateActive;
            } else if (containsChildRegion) {
                state = VartaAlertStatePartial;
            } else {
                state = VartaAlertStateActive;
            }
        }

        NSArray *sortedParts = [eventParts sortedArrayUsingSelector:@selector(compare:)];
        NSString *eventKey = [NSString stringWithFormat:@"%@|%ld|%@", region.regionID, (long)state, [sortedParts componentsJoinedByString:@";"]];
        VartaAlertSnapshot *snapshot = [[VartaAlertSnapshot alloc] initWithState:state
                                                                         eventDate:latestDate
                                                                          eventKey:eventKey
                                                                        alertTypes:types
                                                                   sourceRegionIDs:sourceIDs
                                                                  sourceLastUpdate:responseLastUpdate];
        completion(snapshot, nil);
    }];
}

- (void)requestPath:(NSString *)path completion:(void (^)(id json, NSError *error))completion {
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"%@/%@", VartaAPIBaseURL, path]];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"GET";
    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *httpResponse = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
        if (error != nil) {
            completion(nil, error);
            return;
        }
        if (httpResponse == nil || httpResponse.statusCode < 200 || httpResponse.statusCode >= 300) {
            NSString *description = [NSString stringWithFormat:@"The alert service returned HTTP %ld.", (long)httpResponse.statusCode];
            completion(nil, [self errorWithDescription:description]);
            return;
        }
        NSError *jsonError = nil;
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonError];
        completion(json, jsonError);
    }];
    [task resume];
}

- (void)appendRegionDictionary:(NSDictionary *)dictionary
                         parent:(NSString *)parentID
           parentUkrainianPath:(NSString *)parentUkrainianPath
              parentEnglishPath:(NSString *)parentEnglishPath
                          depth:(NSInteger)depth
                         toArray:(NSMutableArray<VartaRegion *> *)regions {
    if (![dictionary isKindOfClass:NSDictionary.class]) return;
    NSString *regionID = [self stringValue:dictionary[@"regionId"]];
    NSString *ukrainianName = [self stringValue:dictionary[@"regionName"]];
    NSString *englishName = [self stringValue:dictionary[@"regionEngName"]];
    if (englishName.length == 0) {
        englishName = VartaLatinized(ukrainianName);
    }
    NSString *ukrainianPath = parentUkrainianPath.length > 0 ? [NSString stringWithFormat:@"%@ / %@", parentUkrainianPath, ukrainianName] : ukrainianName;
    NSString *englishPath = parentEnglishPath.length > 0 ? [NSString stringWithFormat:@"%@ / %@", parentEnglishPath, englishName] : englishName;
    VartaRegionType type = [self regionTypeFromString:[self stringValue:dictionary[@"regionType"]]];
    if (regionID.length > 0 && ukrainianName.length > 0) {
        VartaRegion *region = [[VartaRegion alloc] initWithID:regionID ukrainianName:ukrainianName englishName:englishName ukrainianPath:ukrainianPath englishPath:englishPath parentID:parentID type:type depth:depth];
        [regions addObject:region];
        self.regionsByID[regionID] = region;
    }
    NSArray *children = [dictionary[@"regionChildIds"] isKindOfClass:NSArray.class] ? dictionary[@"regionChildIds"] : @[];
    for (NSDictionary *child in children) {
        [self appendRegionDictionary:child parent:regionID parentUkrainianPath:ukrainianPath parentEnglishPath:englishPath depth:depth + 1 toArray:regions];
    }
}

- (BOOL)regionID:(NSString *)candidateID isDescendantOf:(NSString *)ancestorID {
    if (candidateID.length == 0 || ancestorID.length == 0) return NO;
    VartaRegion *candidate = self.regionsByID[candidateID];
    NSMutableSet<NSString *> *visited = [NSMutableSet set];
    while (candidate.parentID.length > 0 && ![visited containsObject:candidate.regionID]) {
        if ([candidate.parentID isEqualToString:ancestorID]) return YES;
        [visited addObject:candidate.regionID];
        candidate = self.regionsByID[candidate.parentID];
        if (candidate == nil) break;
    }
    return NO;
}

- (BOOL)regionID:(NSString *)candidateID isAncestorOf:(NSString *)descendantID {
    return [self regionID:descendantID isDescendantOf:candidateID];
}

- (VartaRegionType)regionTypeFromString:(NSString *)value {
    if ([value caseInsensitiveCompare:@"State"] == NSOrderedSame) return VartaRegionTypeState;
    if ([value caseInsensitiveCompare:@"District"] == NSOrderedSame) return VartaRegionTypeDistrict;
    if ([value caseInsensitiveCompare:@"Community"] == NSOrderedSame) return VartaRegionTypeCommunity;
    return VartaRegionTypeUnknown;
}

- (NSString *)stringValue:(id)value {
    if ([value isKindOfClass:NSString.class]) return value;
    if ([value respondsToSelector:@selector(stringValue)]) return [value stringValue];
    return @"";
}

- (NSDate *)dateFromISO8601:(NSString *)value {
    if (value.length == 0) return nil;
    NSISO8601DateFormatter *formatter = [[NSISO8601DateFormatter alloc] init];
    formatter.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
    NSDate *date = [formatter dateFromString:value];
    if (date != nil) return date;
    formatter.formatOptions = NSISO8601DateFormatWithInternetDateTime;
    return [formatter dateFromString:value];
}

- (NSError *)errorWithDescription:(NSString *)description {
    return [NSError errorWithDomain:@"VartaAPIError" code:1 userInfo:@{NSLocalizedDescriptionKey: description}];
}

@end
